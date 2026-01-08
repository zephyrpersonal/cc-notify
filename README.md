# 🔔 cc-notify

[English](README.md) | [简体中文](README.zh-CN.md)

Enhance your **Claude Code** experience with native macOS notifications. Receive instant alerts when Claude requires your attention or completes a long-running task.

## 🌟 Features

- **Event-Driven Notifications**: Automatically triggers on `Notification` and `Stop` hooks from Claude Code.
- **Zero External Dependencies**: Pure JXA (JavaScript for Automation) implementation using `/usr/bin/osascript`. No `node`, `python`, or `jq` required.
- **Interactive Focus**: Optional integration with `terminal-notifier` allows you to click the notification to instantly refocus your terminal (iTerm2, Terminal.app, Warp, VS Code, etc.).
- **Smart Summaries**: Automatically extracts the last user request from the transcript for `Stop` events to provide meaningful context.
- **Safe Installation**: Robust scripts for setup and removal that safely merge configurations into your `~/.claude/settings.json`.

## 📋 Requirements

- **macOS** (Tested on Monterey and later)
- **Claude Code** installed and configured

## 🚀 Installation

### Option 1: One-Line Remote Install (Recommended)

Run the following command in your terminal to install directly from the repository:

```bash
curl -fsSL https://raw.githubusercontent.com/zephyrpersonal/cc-notify/main/remote-install.sh | bash
```

### Option 2: Local Installation

If you prefer to clone the repository manually:

```bash
git clone https://github.com/zephyrpersonal/cc-notify.git
cd cc-notify
./install.sh
```

> **Note**: After installation, restart Claude Code. It may ask you to review and approve the new hooks. You can verify them by running `/hooks` inside Claude Code.

## 🛠 Configuration

The notifier is highly customizable via environment variables. You can set these in your shell profile or directly in the hook command within `~/.claude/settings.json`.

| Variable | Description | Default |
| :--- | :--- | :--- |
| `NOTIFIER_TITLE` | The title displayed in the notification | `Claude Code` |
| `NOTIFIER_SOUND` | The sound played with the notification | `Glass` |
| `NOTIFIER_TIMEOUT` | Auto-dismiss timeout (in seconds) | `10` |
| `NOTIFIER_FOCUS_TERMINAL` | The terminal app to focus on click | *Auto-detected* |
| `NOTIFIER_USE_TERMINAL_NOTIFIER` | Force use of terminal-notifier | `auto` |
| `NOTIFIER_DEBUG` | Enable debug logging to file | `0` |
| `NOTIFIER_SUMMARY_MAX_LINES` | Max lines for the task summary | `3` |
| `NOTIFIER_TRANSCRIPT_TAIL_BYTES` | Bytes to read from transcript for summary | `51200` (50KB) |

### Customizing the Hook Command

To apply specific settings, edit `~/.claude/settings.json`:

```json
"Notification": [
  {
    "matcher": "*",
    "hooks": [
      {
        "type": "command",
        "command": "NOTIFIER_TITLE='My Claude' NOTIFIER_SOUND='Morphy' ~/.cc-notify/notify.sh"
      }
    ]
  }
]
```

## 🔍 How It Works

This project leverages the native **Claude Code Hooks** system. 
- When a `Notification` event occurs (e.g., permission prompts, idle alerts), Claude pipes a JSON payload to `notify.sh`.
- When a `Stop` event occurs, the script parses the event data, locates the project transcript, and extracts the last user prompt to show what just finished.
- The script uses **JXA** to process this data and call the macOS Notification Center API via `osascript`.

## 🖱 Click-to-Focus Enhancement

By default, macOS native notifications (via AppleScript) are not interactive. To enable **click-to-focus** (automatically switching back to your terminal when you click the notification), install `terminal-notifier`:

```bash
brew install terminal-notifier
```

The script will automatically detect it and use it to provide an interactive experience.

## 🗑 Uninstallation

To completely remove the notifier and clean up your Claude Code settings:

```bash
~/.cc-notify/uninstall.sh
```

## ❓ Troubleshooting

- **No notifications appearing?**
  - Ensure "Notifications" are enabled for **terminal-notifier** (or your Terminal app) in macOS System Settings.
  - Check the debug log by setting `NOTIFIER_DEBUG=1` and inspecting `~/.cc-notify/notifier-debug.log`.
- **Hooks not running?**
  - Run `/hooks` in Claude Code to see if they are active. You may need to authorize them.

## 📄 License

MIT License. See the repository for details.
