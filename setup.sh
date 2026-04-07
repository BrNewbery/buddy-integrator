#!/bin/bash
# One-command setup for buddy-integrator on macOS.
# Applies the cli.js patch and configures the UserPromptSubmit hook.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SETTINGS_FILE="$HOME/.claude/settings.json"
HOOK_CMD="bash $SCRIPT_DIR/read-buddy-capture.sh"

echo "=== Buddy Integrator Setup ==="
echo ""

# --- Step 1: Apply the patch ---
echo "[1/3] Patching cli.js..."
bash "$SCRIPT_DIR/patch-cli.sh"
echo ""

# --- Step 2: Create state directory ---
echo "[2/3] Creating ~/.buddy-integrator/..."
mkdir -p "$HOME/.buddy-integrator"
echo "Done."
echo ""

# --- Step 3: Configure the hook ---
echo "[3/3] Configuring UserPromptSubmit hook..."

if [ ! -f "$SETTINGS_FILE" ]; then
    echo "Creating settings.json..."
    mkdir -p "$(dirname "$SETTINGS_FILE")"
    cat > "$SETTINGS_FILE" << EOJSON
{
  "hooks": {
    "UserPromptSubmit": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "$HOOK_CMD"
          }
        ]
      }
    ]
  }
}
EOJSON
    echo "Created $SETTINGS_FILE with hook."
elif grep -qF "read-buddy-capture.sh" "$SETTINGS_FILE" 2>/dev/null; then
    echo "Hook already configured in settings.json."
else
    echo ""
    echo "NOTE: Your settings.json already exists. Add this to hooks.UserPromptSubmit:"
    echo ""
    echo "  {"
    echo "    \"matcher\": \"\","
    echo "    \"hooks\": ["
    echo "      {"
    echo "        \"type\": \"command\","
    echo "        \"command\": \"$HOOK_CMD\""
    echo "      }"
    echo "    ]"
    echo "  }"
    echo ""
    echo "Or run: claude /hooks to configure via the CLI."
fi

echo ""
echo "=== Setup complete ==="
echo ""
echo "Start a new Claude Code session to activate."
echo "Your companion's comments will appear in Claude's responses."
