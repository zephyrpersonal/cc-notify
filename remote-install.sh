#!/usr/bin/env bash
set -euo pipefail

# cc-notify - Remote Installation Script
# Usage: curl -fsSL https://raw.githubusercontent.com/<owner>/<repo>/main/remote-install.sh | bash

REPO_URL="${CC_NOTIFY_REPO:-https://github.com/anthropics/cc-notify}"
INSTALL_DIR="$HOME/.cc-notify"

echo "🔔 Installing cc-notify..."

# Check macOS
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "❌ This installer only supports macOS." >&2
  exit 1
fi

# Clone or update repository
if [[ -d "$INSTALL_DIR/.git" ]]; then
  echo "📦 Updating existing installation..."
  git -C "$INSTALL_DIR" pull --ff-only
else
  echo "📦 Cloning repository..."
  rm -rf "$INSTALL_DIR"
  git clone --depth 1 "$REPO_URL" "$INSTALL_DIR"
fi

# Run the local install script
echo "⚙️  Running install script..."
"$INSTALL_DIR/install.sh"

echo ""
echo "✅ Installation complete!"
echo "   Restart Claude Code and run /hooks to verify."
