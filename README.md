# Buddy Integrator

Make your Claude Code companion (buddy) a real participant in the conversation.

Claude Code has a companion character — a small creature that sits beside the input box and comments in a speech bubble. By default, those comments are display-only: Claude never sees them. This project fixes that by capturing the companion's text and injecting it as context on your next message. Claude then includes the companion's quote visibly in its response.

> Forked from [ejnewbury/drossal-watcher](https://github.com/ejnewbury/drossal-watcher) — originally built for Linux with screenshot + vision model OCR. This version is a ground-up rewrite for **macOS** using a direct source patch (no screenshots, no OCR, no dependencies).

## How It Works

```
Companion reacts to the conversation
    → cli.js patch writes the full text to ~/.buddy-integrator/buddy-says.txt
    → on your next message, the hook reads the file
    → injects [Companion says: ...] as conversation context
    → Claude includes the quote in its visible response
```

Two files, one patch, zero dependencies beyond Claude Code itself.

The hook is self-healing: if a CLI update wipes the patch, it re-applies automatically on your next prompt.

## Quick Start

```bash
git clone https://github.com/BrNewbery/buddy-integrator.git
cd buddy-integrator
bash setup.sh
```

Then start a new Claude Code session. Your companion's comments will appear as blockquotes in Claude's responses.

## Files

| File | What it does |
|------|-------------|
| `patch-cli.sh` | Patches Claude Code's `cli.js` to write companion text to disk |
| `read-buddy-capture.sh` | `UserPromptSubmit` hook that injects the captured text (self-healing) |
| `setup.sh` | One-command install: applies patch + configures hook |

## Manual Setup

If you prefer to do it yourself:

### 1. Apply the patch

```bash
bash patch-cli.sh
```

This adds a single line to Claude Code's `cli.js` that writes the companion's reaction text to `~/.buddy-integrator/buddy-says.txt` whenever it arrives from the API.

### 2. Add the hook

Add this to your Claude Code `~/.claude/settings.json` under `hooks.UserPromptSubmit`:

```json
{
  "matcher": "",
  "hooks": [
    {
      "type": "command",
      "command": "bash /path/to/buddy-integrator/read-buddy-capture.sh"
    }
  ]
}
```

### 3. Restart Claude Code

The patch and hook take effect on the next session.

## After Claude Code Updates

The hook automatically detects and re-applies the patch if an update wipes it. No manual intervention needed.

If you want to re-patch manually:

```bash
bash patch-cli.sh
```

The hook configuration in `settings.json` survives updates.

## How It Actually Works

Claude Code companions generate their reactions via an API call to Anthropic's servers. The response is stored in memory and rendered in the terminal UI — but it's never written to disk or included in the session log.

`patch-cli.sh` finds the internal function that stores companion reactions and adds a `fs.writeFileSync` call that writes the reaction text to `~/.buddy-integrator/buddy-says.txt`.

`read-buddy-capture.sh` runs on every `UserPromptSubmit` event. It reads the file, clears it (so the same text isn't injected twice), and returns it as `additionalContext` — which Claude sees as part of the conversation and includes visibly in its response. Before doing any of that, it checks whether the cli.js patch is still intact and re-applies it if missing.

The terminal UI truncates long bubble text with ellipses based on window width. This approach gets the **full untruncated text** since it reads directly from the API response, not the screen.

## Requirements

- macOS
- Claude Code CLI (installed via npm)
- A companion/buddy (use `/buddy` in Claude Code if you don't have one)
- `python3` (ships with macOS, used by the patcher for safe string replacement)

## Credits

Original concept and Linux implementation by [@ejnewbury](https://github.com/ejnewbury). This fork replaces the screenshot + vision model OCR approach with a direct source patch.

## License

MIT
