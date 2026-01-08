#!/usr/bin/env bash
set -euo pipefail

# Installs cc-notify:
# - Copies notify.sh to ~/.cc-notify/notify.sh
# - Adds Notification + Stop hook entries into ~/.claude/settings.json (merges safely)

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This installer only supports macOS (Darwin)." >&2
  exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC_NOTIFY="${REPO_DIR}/notify.sh"

INSTALL_DIR="${HOME}/.cc-notify"
DEST_NOTIFY="${INSTALL_DIR}/notify.sh"

CLAUDE_DIR="${HOME}/.claude"
SETTINGS_JSON="${CLAUDE_DIR}/settings.json"

mkdir -p "${INSTALL_DIR}"
mkdir -p "${CLAUDE_DIR}"

if [[ ! -f "${SRC_NOTIFY}" ]]; then
  echo "Missing ${SRC_NOTIFY}. Are you running install.sh from the repo?" >&2
  exit 1
fi

cp "${SRC_NOTIFY}" "${DEST_NOTIFY}"
chmod +x "${DEST_NOTIFY}"

echo "Installed notifier to: ${DEST_NOTIFY}"

# Use JXA (osascript -l JavaScript) to merge JSON without external deps.
/usr/bin/osascript -l JavaScript <<'JXA'
ObjC.import('Foundation');

function expandTilde(p) {
  const env = $.NSProcessInfo.processInfo.environment;
  const homeVal = env.objectForKey('HOME');
  const home = homeVal ? ObjC.unwrap(homeVal) : $.NSHomeDirectory().js;
  if (p.startsWith('~/')) return home + p.slice(1);
  if (p === '~') return home;
  return p;
}

function fileExists(path) {
  const fm = $.NSFileManager.defaultManager;
  return fm.fileExistsAtPath($(path));
}

function readText(path) {
  const p = $(path);
  const data = $.NSString.stringWithContentsOfFileEncodingError(p, $.NSUTF8StringEncoding, null);
  if (!data) return null;
  return data.js;
}

function writeText(path, text) {
  const p = $(path);
  const str = $(text);
  return str.writeToFileAtomicallyEncodingError(p, true, $.NSUTF8StringEncoding, null);
}

const settingsPath = expandTilde('~/.claude/settings.json');
const notifierPath = expandTilde('~/.cc-notify/notify.sh');

let settingsObj = {};
let raw = null;

if (fileExists(settingsPath)) {
  raw = readText(settingsPath);
  if (raw && raw.trim().length > 0) {
    try {
      settingsObj = JSON.parse(raw);
    } catch (e) {
      // Backup invalid JSON by writing aside; then start fresh.
      const backupPath = settingsPath + '.bak-invalid-json-' + Date.now();
      writeText(backupPath, raw);
      settingsObj = {};
    }
  }
}

// Claude Code docs format:
// { "hooks": { "Notification": [ { "matcher": "*", "hooks": [ { type:"command", command:"..." } ] } ] } }
// { "hooks": { "Stop": [ { "hooks": [ { type:"command", command:"..." } ] } ] } }
// (We also tolerate legacy/experimental top-level event keys by not touching them.)
if (!settingsObj.hooks || typeof settingsObj.hooks !== 'object') settingsObj.hooks = {};

const root = settingsObj.hooks;
if (!root.Notification || !Array.isArray(root.Notification)) root.Notification = [];
if (!root.Stop || !Array.isArray(root.Stop)) root.Stop = [];

const notificationEntry = {
  matcher: '*',
  hooks: [
    { type: 'command', command: notifierPath, timeout: 10 }
  ]
};

function entryMatches(entry) {
  if (!entry || typeof entry !== 'object') return false;
  if (!entry.hooks || !Array.isArray(entry.hooks)) return false;
  for (const h of entry.hooks) {
    if (h && h.type === 'command' && h.command === notifierPath) return true;
  }
  return false;
}

let already = false;
for (const e of root.Notification) {
  if (entryMatches(e)) { already = true; break; }
}

if (!already) {
  root.Notification.push(notificationEntry);
}

// Ensure exactly one Stop hook entry for this notifier.
let stopAlready = false;
for (const e of root.Stop) {
  if (entryMatches(e)) { stopAlready = true; break; }
}

if (!stopAlready) {
  root.Stop.push({
    hooks: [
      { type: 'command', command: notifierPath, timeout: 10 }
    ]
  });
}

// If legacy wrapper existed, keep it; otherwise keep top-level.
// Ensure stable JSON formatting.
const out = JSON.stringify(settingsObj, null, 2) + '\n';
writeText(settingsPath, out);

JXA

echo "Updated Claude Code settings: ${SETTINGS_JSON}"
echo "Done. Next time Claude Code finishes a task, macOS will notify you."
