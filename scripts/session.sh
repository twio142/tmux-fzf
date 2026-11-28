#!/usr/bin/env bash

SCPT="${BASH_SOURCE[0]}"
CURRENT_DIR="$(cd "$(dirname "$SCPT")" && pwd)"
source "$CURRENT_DIR/.envs"

# the id is always printed by us, so the default stands in for tmux's own list format
if [[ -z "$TMUX_FZF_SESSION_FORMAT" ]]; then
  export TMUX_FZF_SESSION_FORMAT='#{session_windows} windows (created #{t:session_created})#{?session_grouped, (group #{session_group}),}#{?session_attached, (attached),}'
fi
sessions=$(tmux list-sessions -F "${YELLOW}#S:${OFF}${D} $TMUX_FZF_SESSION_FORMAT #{?#{==:#S,$(tmux display -p '#S')}, ,}")
reload="tmux ls -F \\\"${YELLOW}#S:${OFF}${D} \$TMUX_FZF_SESSION_FORMAT #{?#{==:#S,\\\$(tmux display -p '#{client_session}')}, ,}\\\""

OPTS="--header='${BOLD}⌥N${OFF} new / ${BOLD}^X${OFF} kill / ${BOLD}^R${OFF} rename / ${BOLD}^D${OFF} detach / ${BOLD}⌥D${OFF} detach others' \
--preview-label=' Sessions ' --preview-label-pos bottom \
--delimiter='$D' \
--bind=\"alt-n:execute(if [ -n '{q}' ]; then tmux new -dP -F '#{session_name}' -s '{q}'; else tmux new -dP -F '#{session_name}'; fi | xargs -I _ tmux switchc -t '_')+reload($reload)\" \
--bind=\"ctrl-x:execute(echo {+1} | tr ' ' '$NL' | xargs -I _ tmux kill-session -t '_')+reload($reload)\" \
--bind=\"ctrl-r:print(rename)+accept\" \
--bind=\"ctrl-d:execute(tmux detach)\" \
--bind=\"alt-d:execute(tmux detach -a)+reload($reload)\" \
--bind='return:execute(tmux switchc -t {1})+abort'"

output=$(printf "$sessions" | eval "$TMUX_FZF_BIN $TMUX_FZF_OPTIONS $OPTS $TMUX_FZF_PREVIEW_OPTIONS")

[ -z "$output" ] && exit 0
action=$(echo "$output" | head -n1)
output=$(echo "$output" | sed '1d')
if [[ "$action" == "rename" ]]; then
  echo "$output" | while read -r line; do
    sess="${line%%"$D"*}"
    tmux command-prompt -p 'Rename session:' -I "${sess%:}" "rename-session -t '$sess' -- \"%%\""
  done
fi
