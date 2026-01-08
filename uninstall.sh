#!/usr/bin/env bash
set -euo pipefail

# Uninstalls cc-notify:
# - Removes ~/.cc-notify
# - Removes the Notification hook entry from ~/.claude/settings.json (best-effort, safe)
# - Also removes legacy Stop hook entry pointing to this notifier (migration)

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This uninstaller only supports macOS (Darwin)." >&2
  exit 1
fi

INSTALL_DIR="${HOME}/.cc-notify"
CLAUDE_DIR="${HOME}/.claude"
SETTINGS_JSON="${CLAUDE_DIR}/settings.json"

if [[ -d "${INSTALL_DIR}" ]]; then
  rm -rf "${INSTALL_DIR}"
  echo "Removed: ${INSTALL_DIR}"
else
  echo "Not installed: ${INSTALL_DIR}"
fi

if [[ ! -f "${SETTINGS_JSON}" ]]; then
  echo "No settings found: ${SETTINGS_JSON}"
  exit 0
fi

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

if (!fileExists(settingsPath)) {
  $.exit(0);
}

const raw = readText(settingsPath);
if (!raw || raw.trim().length === 0) {
  $.exit(0);
}

let settingsObj = null;
try {
  settingsObj = JSON.parse(raw);
} catch (e) {
  // If JSON invalid, don't try to mutate; keep file as-is.
  $.exit(0);
}

if (!settingsObj.hooks || typeof settingsObj.hooks !== 'object') {
  $.exit(0);
}

const root = settingsObj.hooks;

function entryMatches(entry) {
  if (!entry || typeof entry !== 'object') return false;
  if (!entry.hooks || !Array.isArray(entry.hooks)) return false;
  for (const h of entry.hooks) {
    if (h && h.type === 'command' && h.command === notifierPath) return true;
  }
  return false;
}

if (root.Stop && Array.isArray(root.Stop)) {
  root.Stop = root.Stop.filter(e => !entryMatches(e));
}

if (root.Notification && Array.isArray(root.Notification)) {
  root.Notification = root.Notification.filter(e => !entryMatches(e));
}

const out = JSON.stringify(settingsObj, null, 2) + '\n';
writeText(settingsPath, out);
JXA

echo "Updated Claude Code settings: ${SETTINGS_JSON}"
echo "Done."
