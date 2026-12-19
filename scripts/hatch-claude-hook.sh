#!/bin/sh
# Tells Hatch what a Claude Code session is doing.
# Usage (from a Claude Code hook): hatch-claude-hook.sh working|waiting|done
# Writes ~/.hatch/claude.json atomically; Hatch picks it up instantly.

state="$1"
case "$state" in working|waiting|done) ;; *) exit 0 ;; esac

dir="$HOME/.hatch"
mkdir -p "$dir"
project=$(basename "$PWD" | tr -cd 'A-Za-z0-9._ -' | cut -c1-40)
tmp="$dir/.claude.json.$$"
printf '{"event":"%s","project":"%s","ts":%s}\n' "$state" "$project" "$(date +%s)" > "$tmp" && mv -f "$tmp" "$dir/claude.json"
exit 0
