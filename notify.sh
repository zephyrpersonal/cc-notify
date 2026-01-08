#!/usr/bin/env bash
set -euo pipefail

# cc-notify (no external deps)
# Sends a native macOS notification via osascript.
# Designed to be used with Claude Code `Notification` + `Stop` hooks (reads JSON from stdin).

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This notifier only supports macOS (Darwin)." >&2
  exit 1
fi

TITLE="${CLAUDE_NOTIFIER_TITLE:-Claude Code}"
SOUND="${CLAUDE_NOTIFIER_SOUND:-Glass}"

# If stdin is empty or invalid JSON, we fall back to environment overrides.
DEFAULT_MESSAGE="${CLAUDE_NOTIFIER_MESSAGE:-Claude Code 通知}"
DEFAULT_SUBTITLE="${CLAUDE_NOTIFIER_SUBTITLE:-}"

/usr/bin/osascript -l JavaScript <<'JXA' || true
ObjC.import('Foundation');

function env(name) {
  const e = $.NSProcessInfo.processInfo.environment;
  const v = e.objectForKey(name);
  return v ? ObjC.unwrap(v) : null;
}

function expandTilde(p) {
  if (!p) return p;
  if (p === '~') return $.NSHomeDirectory().js;
  if (p.startsWith('~/')) return $.NSHomeDirectory().js + p.slice(1);
  return p;
}

function readStdin() {
  const fh = $.NSFileHandle.fileHandleWithStandardInput;
  const data = fh.readDataToEndOfFile;
  if (!data) return '';
  const str = $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding);
  return str ? str.js : '';
}

function readFileTail(path, maxBytes) {
  try {
    const p = $(path);
    const fh = $.NSFileHandle.fileHandleForReadingAtPath(p);
    if (!fh) return '';

    const attrs = $.NSFileManager.defaultManager.attributesOfItemAtPathError(p, null);
    const size = attrs && attrs.objectForKey('NSFileSize') ? ObjC.unwrap(attrs.objectForKey('NSFileSize')) : 0;
    const start = size > maxBytes ? (size - maxBytes) : 0;
    try { fh.seekToFileOffset(start); } catch (_) {}
    const data = fh.readDataToEndOfFile;
    try { fh.closeFile(); } catch (_) {}
    if (!data) return '';
    const str = $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding);
    return str ? str.js : '';
  } catch (_) {
    return '';
  }
}

function writeText(path, text) {
  const s = $(text);
  s.writeToFileAtomicallyEncodingError($(path), true, $.NSUTF8StringEncoding, null);
}

function safeString(x) {
  if (x === null || x === undefined) return '';
  if (typeof x === 'string') return x;
  try { return JSON.stringify(x); } catch (_) { return String(x); }
}

function truncate(s, maxLen) {
  s = safeString(s);
  if (s.length <= maxLen) return s;
  return s.slice(0, Math.max(0, maxLen - 1)) + '…';
}

function inferFocusCommand() {
  const override = env('CLAUDE_NOTIFIER_FOCUS_CMD');
  if (override && override.trim().length > 0) return override.trim();

  const termProgram = (env('TERM_PROGRAM') || '').toLowerCase();
  // Common terminals/editors
  if (termProgram.includes('iterm')) return 'open -a iTerm';
  if (termProgram.includes('apple_terminal')) return 'open -a Terminal';
  if (termProgram.includes('warp')) return 'open -a Warp';
  if (termProgram.includes('vscode')) return 'open -a "Visual Studio Code"';
  if (termProgram.includes('cursor')) return 'open -a Cursor';

  // Best-effort fallback
  return 'open -a Terminal';
}

function findTerminalNotifier() {
  const override = env('CLAUDE_NOTIFIER_TERMINAL_NOTIFIER');
  if (override && override.trim().length > 0) return override.trim();

  const candidates = [
    '/opt/homebrew/bin/terminal-notifier',
    '/usr/local/bin/terminal-notifier',
  ];
  const fm = $.NSFileManager.defaultManager;
  for (const c of candidates) {
    if (fm.fileExistsAtPath($(c))) return c;
  }
  // PATH lookup
  try {
    const app = Application.currentApplication();
    app.includeStandardAdditions = true;
    const p = app.doShellScript('command -v terminal-notifier || true').trim();
    if (p.length > 0) return p;
  } catch (_) {}
  return null;
}

function shQuote(s) {
  s = safeString(s);
  // POSIX single-quote escaping: close, escape, reopen
  return "'" + s.replace(/'/g, "'\\''") + "'";
}

function debugEnabled() {
  const v = env('CLAUDE_NOTIFIER_DEBUG');
  return v && v.toString() === '1';
}

function debugLog(line) {
  if (!debugEnabled()) return;
  try {
    const home = $.NSHomeDirectory().js;
    const path = home + '/.cc-notify/notifier-debug.log';
    const ts = (new Date()).toISOString();
    const msg = ts + ' ' + safeString(line) + '\n';
    const fm = $.NSFileManager.defaultManager;
    if (!fm.fileExistsAtPath($(path))) {
      const dir = home + '/.cc-notify';
      try { fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError($(dir), true, null, null); } catch (_) {}
      writeText(path, msg);
      return;
    }
    const fh = $.NSFileHandle.fileHandleForWritingAtPath($(path));
    if (!fh) return;
    try { fh.seekToEndOfFile(); } catch (_) {}
    const data = $(msg).dataUsingEncoding($.NSUTF8StringEncoding);
    fh.writeData(data);
    try { fh.closeFile(); } catch (_) {}
  } catch (_) {}
}

const title = env('CLAUDE_NOTIFIER_TITLE') || 'Claude Code';
const sound = env('CLAUDE_NOTIFIER_SOUND') || 'Glass';
const defaultMessage = env('CLAUDE_NOTIFIER_MESSAGE') || 'Claude Code 通知';
const defaultSubtitle = env('CLAUDE_NOTIFIER_SUBTITLE') || '';
const stopMessageOverride = env('CLAUDE_NOTIFIER_STOP_MESSAGE') || '';

const raw = readStdin().trim();
let message = defaultMessage;
let subtitle = defaultSubtitle;
let focusCmd = inferFocusCommand();

if (raw.length > 0) {
  try {
    const obj = JSON.parse(raw);
    // Common field:
    // - hook_event_name: "Notification" | "Stop" | ...
    //
    // Notification Input:
    // - message: human readable string
    // - notification_type: permission_prompt | idle_prompt | auth_success | elicitation_dialog | ...
    //
    // Stop input contains (at least) stop_hook_active; it may be triggered multiple times when stop hooks
    // block and Claude continues. We avoid spamming by skipping when stop_hook_active === true.
    if (obj && typeof obj === 'object') {
      const eventName = obj.hook_event_name ? safeString(obj.hook_event_name) : '';
      if (eventName === 'Notification') {
        if (obj.message) message = safeString(obj.message);
        if (obj.notification_type) subtitle = safeString(obj.notification_type);
        // Add a little context if available (project dir)
        if (obj.cwd) {
          const cwd = safeString(obj.cwd);
          const base = cwd.split('/').filter(Boolean).pop() || '';
          if (base) subtitle = subtitle ? `${subtitle} · ${base}` : base;
        }
      } else if (eventName === 'Stop') {
        const active = obj.stop_hook_active === true;
        if (active) {
          // Skip intermediate Stop hook invocations (Claude is continuing due to a stop hook).
          $.exit(0);
        }
        subtitle = 'Stop';

        // Prefer explicit override
        if (stopMessageOverride.trim().length > 0) {
          message = stopMessageOverride;
        } else {
          // Try to extract last user request from transcript for "具体任务信息"
          let extracted = '';
          if (obj.transcript_path) {
            const tp = expandTilde(safeString(obj.transcript_path));
            const tail = readFileTail(tp, 50 * 1024);
            if (tail && tail.length > 0) {
              const lines = tail.split(/\r?\n/);
              // Walk backwards; try JSONL first
              for (let i = lines.length - 1; i >= 0; i--) {
                const line = lines[i].trim();
                if (!line) continue;
                // Heuristic: JSON line with role/user fields
                if (line.startsWith('{') && line.endsWith('}')) {
                  try {
                    const rec = JSON.parse(line);
                    const role = (rec.role || rec.type || '').toString().toLowerCase();
                    if (role === 'user' || role === 'human') {
                      if (typeof rec.content === 'string') { extracted = rec.content; break; }
                      if (typeof rec.text === 'string') { extracted = rec.text; break; }
                      if (typeof rec.prompt === 'string') { extracted = rec.prompt; break; }
                      if (typeof rec.user_prompt === 'string') { extracted = rec.user_prompt; break; }
                      // content as array of segments
                      if (Array.isArray(rec.content)) {
                        const parts = rec.content.map(x => (x && x.text) ? x.text : '').filter(Boolean);
                        if (parts.length) { extracted = parts.join(''); break; }
                      }
                    }
                  } catch (_) {}
                }
                // Fallback: plain text markers
                const m = line.match(/^(User|Human)\s*:\s*(.+)$/i);
                if (m && m[2]) { extracted = m[2]; break; }
              }
            }
          }
          extracted = truncate(extracted, 160);
          message = extracted ? `任务结束：${extracted}` : '任务已结束';
        }

        // Context in subtitle
        if (obj.cwd) {
          const cwd = safeString(obj.cwd);
          const base = cwd.split('/').filter(Boolean).pop() || '';
          if (base) subtitle = `${subtitle} · ${base}`;
        }
      } else {
        // Unknown event: best-effort show something meaningful.
        if (obj.message) message = safeString(obj.message);
        if (eventName) subtitle = eventName;
      }
    }
  } catch (_) {
    // ignore invalid JSON
  }
}

// Display a native notification via StandardAdditions (equivalent of AppleScript `display notification`).
// Important: this is NOT a System Events command.
try {
  const app = Application.currentApplication();
  app.includeStandardAdditions = true;
  message = truncate(message, 240);
  subtitle = truncate(subtitle, 80);

  const tn = findTerminalNotifier();
  if (tn) {
    // Clickable notification: execute focus command on click.
    const args = [
      shQuote(tn),
      '-title', shQuote(title),
      '-message', shQuote(message),
    ];
    if (subtitle && subtitle.length > 0) args.push('-subtitle', shQuote(subtitle));
    if (sound && sound.length > 0) args.push('-sound', shQuote(sound));
    if (focusCmd && focusCmd.length > 0) args.push('-execute', shQuote(focusCmd));
    const cmd = args.join(' ');
    try {
      debugLog('terminal-notifier cmd: ' + cmd);
      app.doShellScript(cmd);
    } catch (e2) {
      // If terminal-notifier fails (e.g., permissions disabled), fall back.
      debugLog('terminal-notifier failed: ' + e2);
      const opts = { withTitle: title, soundName: sound };
      if (subtitle && subtitle.length > 0) opts.subtitle = subtitle;
      app.displayNotification(message, opts);
    }
  } else {
    // Fallback: no click action (AppleScript notifications don't support click callbacks).
    const opts = { withTitle: title, soundName: sound };
    if (subtitle && subtitle.length > 0) opts.subtitle = subtitle;
    app.displayNotification(message, opts);
  }
} catch (e) {
  // Never fail the hook for notification issues.
}
JXA

# Never fail hooks because notifications can be blocked/unavailable.
exit 0
