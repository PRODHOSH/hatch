#!/bin/sh
# Connects Claude Code to Hatch.
#
#   sh install-claude-hook.sh            set it up
#   sh install-claude-hook.sh --remove   take it out again
#
# What it does:
#   1. Writes a tiny script to ~/.hatch/claude-hook.sh. When Claude Code
#      starts working, needs you, or finishes, that script writes one line
#      to ~/.hatch/claude.json (the event, the folder name, the time).
#   2. Adds three hooks to ~/.claude/settings.json that call it. Your other
#      settings are kept, and a backup is saved next to the file first.
# Nothing leaves your Mac. Uses only tools built into macOS.

set -e

hook="$HOME/.hatch/claude-hook.sh"
settings="$HOME/.claude/settings.json"
mode="install"
[ "$1" = "--remove" ] && mode="remove"

if [ "$mode" = "install" ]; then
  mkdir -p "$HOME/.hatch"
  cat > "$hook" <<'EOF'
#!/bin/sh
# Called by Claude Code hooks: claude-hook.sh working|waiting|done
state="$1"
case "$state" in working|waiting|done) ;; *) exit 0 ;; esac
dir="$HOME/.hatch"
mkdir -p "$dir"
project=$(basename "$PWD" | tr -cd 'A-Za-z0-9._ -' | cut -c1-40)
tmp="$dir/.claude.json.$$"
printf '{"event":"%s","project":"%s","ts":%s}\n' "$state" "$project" "$(date +%s)" > "$tmp" && mv -f "$tmp" "$dir/claude.json"
exit 0
EOF
  chmod +x "$hook"
fi

mkdir -p "$HOME/.claude"
[ -s "$settings" ] || echo '{}' > "$settings"
cp "$settings" "$settings.hatch-backup"

osascript -l JavaScript - "$settings" "$hook" "$mode" <<'EOF' >/dev/null
ObjC.import('Foundation');
function run(argv) {
  const [path, hook, mode] = argv;
  const text = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null).js;
  const cfg = JSON.parse(text || '{}');
  cfg.hooks = cfg.hooks || {};
  const events = { UserPromptSubmit: 'working', Notification: 'waiting', Stop: 'done' };
  for (const [name, state] of Object.entries(events)) {
    // Drop any earlier Hatch entry, keep everything else.
    const kept = (cfg.hooks[name] || [])
      .map(g => ({ ...g, hooks: (g.hooks || []).filter(h => !String(h.command || '').includes('claude-hook.sh')) }))
      .filter(g => g.hooks.length > 0);
    if (mode === 'install') kept.push({ hooks: [{ type: 'command', command: `"${hook}" ${state}` }] });
    if (kept.length) cfg.hooks[name] = kept; else delete cfg.hooks[name];
  }
  if (Object.keys(cfg.hooks).length === 0) delete cfg.hooks;
  $(JSON.stringify(cfg, null, 2) + '\n').writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null);
  return 'ok';
}
EOF

if [ "$mode" = "install" ]; then
  echo "Done. Hatch will now show Claude Code sessions. Start a new Claude Code session to try it."
else
  rm -f "$hook"
  echo "Removed. Claude Code no longer tells Hatch anything."
fi
echo "Backup of your old settings: $settings.hatch-backup"
