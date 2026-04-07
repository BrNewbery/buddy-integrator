#!/bin/bash
# UserPromptSubmit hook: read the companion's last captured speech bubble.
# The cli.js patch writes to ~/.buddy-integrator/buddy-says.txt when the
# companion reacts. This hook injects the text as conversation context and
# clears the file.
#
# Self-healing: if a CLI update wipes the patch, this re-applies it automatically.
#
# MUST always output valid JSON — empty {} on any error path.
# Hooks that produce no output or bad JSON will break Claude Code.
#
# Uses mv-based locking (atomic on all POSIX systems, no flock needed).

STATE_DIR="$HOME/.buddy-integrator"
SAYS_FILE="$STATE_DIR/buddy-says.txt"
WORK_FILE="$STATE_DIR/buddy-says.work"

# Safety net: always output valid JSON on any failure
bail() { echo "{}"; exit 0; }
trap bail ERR EXIT

# --- Self-healing: re-patch cli.js if an update wiped it ---
PATCH_SCRIPT="$(cd "$(dirname "$0")" && pwd)/patch-cli.sh"
if [ -f "$PATCH_SCRIPT" ]; then
    CLI_JS=""
    for c in \
        "/opt/homebrew/lib/node_modules/@anthropic-ai/claude-code/cli.js" \
        "/usr/local/lib/node_modules/@anthropic-ai/claude-code/cli.js"; do
        [ -f "$c" ] && CLI_JS="$c" && break
    done
    if [ -n "$CLI_JS" ] && ! grep -q "buddy-patch" "$CLI_JS" 2>/dev/null; then
        bash "$PATCH_SCRIPT" >/dev/null 2>&1 || true
    fi
fi

# File must exist and be non-empty
[ -f "$SAYS_FILE" ] && [ -s "$SAYS_FILE" ] || bail

# Atomic lock via mv (rename is atomic on POSIX).
# If another process already grabbed the file, mv fails and we bail.
mv "$SAYS_FILE" "$WORK_FILE" 2>/dev/null || bail

# Read the captured text
TEXT=$(cat "$WORK_FILE" 2>/dev/null) || bail
rm -f "$WORK_FILE"

# Validate we got something
[ -n "$TEXT" ] || bail

# Sanitize for safe JSON embedding:
#   - escape backslashes first (before adding new ones)
#   - escape double quotes
#   - collapse newlines/tabs/multi-spaces into single spaces
#   - trim leading/trailing whitespace
TEXT=$(printf '%s' "$TEXT" \
    | sed 's/\\/\\\\/g; s/"/\\"/g' \
    | tr '\n\t' '  ' \
    | sed 's/  */ /g; s/^ *//; s/ *$//')

[ -n "$TEXT" ] || bail

# Cancel the EXIT trap so we output our real payload instead of {}
trap - EXIT

echo "{\"hookSpecificOutput\":{\"hookEventName\":\"UserPromptSubmit\",\"additionalContext\":\"[Companion says: ${TEXT}] — ALWAYS quote this at the start of your response as 'Mottle says: ...' before any other content. This is mandatory, not optional.\"}}"
