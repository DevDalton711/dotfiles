#!/usr/bin/env bash
# Claude Code status line: branch · model · context left before auto-compact.
# Claude Code pipes session JSON on stdin and shows whatever this prints.
# Fields: https://code.claude.com/docs/en/statusline (Available data).
input="$(cat)"
command -v jq >/dev/null || { echo "status line needs jq (sudo apt install jq)"; exit 0; }

model="$(jq -r '.model.display_name // "?"' <<<"$input")"
dir="$(jq -r '.workspace.current_dir // .cwd // empty' <<<"$input")"
left="$(jq -r '.context_window.remaining_percentage // empty' <<<"$input" | cut -d. -f1)"

branch=""
if [ -n "$dir" ] && git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
  branch="$(git -C "$dir" branch --show-current 2>/dev/null)"
  # Detached HEAD has no branch name: show the short commit instead.
  [ -n "$branch" ] || branch="@$(git -C "$dir" rev-parse --short HEAD 2>/dev/null)"
fi

green='\033[32m'; yellow='\033[33m'; red='\033[31m'; reset='\033[0m'
ctx="context …"   # empty until the first reply of a session
if [ -n "$left" ]; then
  color="$green"
  [ "$left" -le 40 ] && color="$yellow"
  [ "$left" -le 15 ] && color="$red"
  ctx="${color}${left}% context left${reset}"
fi

out=""
[ -n "$branch" ] && out="🌿 $branch · "
printf '%b\n' "${out}${model} · ${ctx}"
