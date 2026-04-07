#!/bin/bash
# Patches Claude Code cli.js to write companion (buddy) reactions to disk.
#
# The companion's reaction text arrives from the API and is stored in an
# in-memory array by a small function. This patch adds a fs.writeFileSync
# call so the text also lands on disk for hook injection.
#
# The patch targets the function by its unique structure rather than its
# minified name, so it should survive most CLI updates. If the internal
# structure changes significantly, the patcher will fail safely and tell you.
#
# Normally re-applied automatically by read-buddy-capture.sh when it detects
# the patch is missing. Can also be run manually after CLI updates.

set -euo pipefail

BACKUP_SUFFIX=".pre-buddy-patch"
PATCH_MARKER="buddy-patch"

# --- Locate cli.js ---
CLI_JS=""
for candidate in \
    "/opt/homebrew/lib/node_modules/@anthropic-ai/claude-code/cli.js" \
    "/usr/local/lib/node_modules/@anthropic-ai/claude-code/cli.js"; do
    if [ -f "$candidate" ]; then
        CLI_JS="$candidate"
        break
    fi
done

# Fallback to npm root
if [ -z "$CLI_JS" ]; then
    NPM_ROOT="$(npm root -g 2>/dev/null || true)"
    if [ -n "$NPM_ROOT" ] && [ -f "$NPM_ROOT/@anthropic-ai/claude-code/cli.js" ]; then
        CLI_JS="$NPM_ROOT/@anthropic-ai/claude-code/cli.js"
    fi
fi

if [ -z "$CLI_JS" ]; then
    echo "ERROR: Cannot find cli.js. Is Claude Code installed globally via npm?"
    echo "  npm install -g @anthropic-ai/claude-code"
    exit 1
fi

echo "Found: $CLI_JS"

# --- Check if already patched ---
if grep -q "$PATCH_MARKER" "$CLI_JS" 2>/dev/null; then
    echo "Already patched."
    exit 0
fi

# --- Backup ---
cp "$CLI_JS" "${CLI_JS}${BACKUP_SUFFIX}"
echo "Backed up original."

# --- Apply patch ---
CLI_JS_PATH="$CLI_JS" python3 << 'PYEOF'
import re, sys, os

cli_path = os.environ["CLI_JS_PATH"]
with open(cli_path, "r") as f:
    content = f.read()

# The target function stores companion reactions into an array.
# Shape: function NAME(p){if(ARR.push(p),ARR.length>MAX)ARR.shift()}
# Followed shortly by: companionMuted (within ~300 chars)
pattern = re.compile(
    r'(function\s+(\w+)\((\w)\)\{if\((\w+)\.push\(\3\),\4\.length>(\w+)\)\4\.shift\(\)\})'
)

candidates = []
for m in pattern.finditer(content):
    # companionMuted appears ~100-300 chars after this function
    after = content[m.end():m.end()+500]
    if "companionMuted" in after:
        candidates.append(m)

if not candidates:
    print("ERROR: Could not find the companion reaction storage function.", file=sys.stderr)
    print("The CLI may have changed its internal structure.", file=sys.stderr)
    sys.exit(1)

m = candidates[0]
original = m.group(0)
func_name, param, arr, maxvar = m.group(2), m.group(3), m.group(4), m.group(5)

print(f"Found: {func_name}({param}) -> {arr}[]")

# cli.js is ESM — require() doesn't exist. Find the createRequire alias.
# Pattern: var VARNAME=createRequireAlias(import.meta.url)
cjs_match = re.search(r'var\s+(\w+)\s*=\s*\w+\(import\.meta\.url\)', content)
if cjs_match:
    cjs_require = cjs_match.group(1)
    print(f"Using createRequire alias: {cjs_require}")
else:
    # Fallback for CJS builds
    cjs_require = "require"
    print("No createRequire found, using require (CJS)")

patched = (
    f'function {func_name}({param}){{'
    f'if({arr}.push({param}),{arr}.length>{maxvar}){arr}.shift();'
    f'/* buddy-patch */'
    f'try{{{cjs_require}("fs").writeFileSync('
    f'{cjs_require}("os").homedir()+"/.buddy-integrator/buddy-says.txt",{param})'
    f'}}catch(e){{}}}}'
)

content = content.replace(original, patched, 1)

if "buddy-patch" not in content:
    print("ERROR: Patch replacement failed.", file=sys.stderr)
    sys.exit(1)

with open(cli_path, "w") as f:
    f.write(content)

print("Patched successfully.")
PYEOF

echo ""
echo "Companion reactions will be written to ~/.buddy-integrator/buddy-says.txt"
echo "To undo: cp '${CLI_JS}${BACKUP_SUFFIX}' '$CLI_JS'"
