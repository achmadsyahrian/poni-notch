#!/bin/bash
# Poni: mencatat status sesi Claude Code untuk notch. Dipanggil dari hooks di ~/.claude/settings.json.
# Hanya menulis file kecil di folder Poni; tidak ada jaringan, tidak memblokir Claude.
[ -n "$PONI_QUICK_ASK" ] && exit 0
dir="$HOME/Library/Application Support/app.poni.Poni/claude"
mkdir -p "$dir" 2>/dev/null || exit 0
input=$(cat)
tmp="$dir/.tmp.$$"
printf '{"state":"%s","at":%s,"input":%s}\n' "$1" "$(date +%s)" "${input:-null}" > "$tmp" \
  && mv "$tmp" "$dir/$(date +%s)-$$-$RANDOM.json"
exit 0
