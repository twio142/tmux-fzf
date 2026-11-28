#!/usr/bin/env bash

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$CURRENT_DIR/.envs"

# table, key, command and note only: the `bind-key [-r] -T` boilerplate of the default output matches every line
keys=$(tmux list-keys -F "#{p12:key_table}${D} ${YELLOW}#{p17:key_string}${OFF}${D} #{key_command}#{?key_note,${D} ${DIM}#{key_note}${OFF},}")

target=$(printf '%s\n' "$keys" | eval "$TMUX_FZF_BIN $TMUX_FZF_OPTIONS --ansi --delimiter='$D'")

[[ -z "$target" ]] && exit
table="${target%%"$D"*}"
table="${table%% *}"
cmd="${target#*"$D"}"
cmd="${cmd#*"$D" }"
cmd="${cmd%%"$D"*}"
if [[ "$table" == copy-mode* ]]; then
  tmux copy-mode
fi
echo "$cmd" | xargs tmux
