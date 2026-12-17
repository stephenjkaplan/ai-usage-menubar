#!/bin/zsh
# Claude Code status line command. Claude Code pipes session JSON to stdin; for Pro/Max
# plans it includes .rate_limits. We save that for the Usage Bar app and print a short line.
input=$(cat)
dir="$HOME/.cache/usagebar"
if echo "$input" | jq -e '.rate_limits' >/dev/null 2>&1; then
  mkdir -p "$dir"
  echo "$input" | jq -c --argjson now "$(date +%s)" '{updated: $now, rate_limits: .rate_limits}' > "$dir/claude.json.tmp" \
    && mv "$dir/claude.json.tmp" "$dir/claude.json"
fi
echo "$input" | jq -r '
  [ (.rate_limits.five_hour.used_percentage // empty | "5h " + (floor|tostring) + "%"),
    (.rate_limits.seven_day.used_percentage // empty | "7d " + (floor|tostring) + "%") ] | join(" · ")'
