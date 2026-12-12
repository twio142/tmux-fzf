#!/usr/bin/env bash

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$CURRENT_DIR/.envs"

action="${1:-buffer}"

edit_buffer() {
  local tmpfile=$(mktemp /tmp/tmux-buf.XXXXXX)
  tmux showb -b "$1" > $tmpfile
  tmux new-pane -O -B none -W -x 75% -y 50% -X 12% -Y 25% nvim -- $tmpfile
  local output=$(cat $tmpfile)
  rm $tmpfile
  printf "$output" | tmux load-buffer -b "$1" -
}

edit_clipboard() {
  local tmpfile=$(mktemp /tmp/tmux-buf.XXXXXX)
  echo "$1" > $tmpfile
  tmux new-pane -O -B none -W -x 75% -y 50% -X 12% -Y 25% nvim -- $tmpfile
  local output=$(cat $tmpfile)
  rm $tmpfile
  printf "$output" | pbcopy
}

# tmux's #{buffer_sample} is C-escaped (`\` shows as `\\`), so build the sample from the raw content
list_buffers() {
  tmux list-buffers -F '#{buffer_name}' | while read -r name; do
    # flatten whitespace, drop control chars, and drop a UTF-8 char split by head -c
    sample=$(tmux showb -b "$name" | head -c 300 | LC_ALL=C tr '\n\t' '  ' | LC_ALL=C tr -d '\000-\037\177' | iconv -c -f UTF-8 -t UTF-8)
    printf '%s  %s\n' "${YELLOW}${name}${OFF}" "$sample"
  done
}

if [[ "$action" == "list" ]]; then
  list_buffers
elif [[ "$action" == "system" ]]; then
  [ -x "$(command -v copyq)" ] || exit 1
  item_numbers=$(copyq count)
  index=0
  contents=""
  while [ "$index" -lt "$item_numbers" ]; do
    _content="$(copyq read ${index} | tr '\n' ' ' | tr '\\n' ' ')"
    contents="${contents}copy${index}: ${_content}\n"
    index=$((index + 1))
  done
  copyq_index=$(printf "$contents" | eval "$TMUX_FZF_BIN $TMUX_FZF_OPTIONS --preview=\"echo {} | sed -e 's/^copy//' -e 's/: .*//' | xargs -I{} copyq read {}\" --preview-window=wrap" | sed -e 's/^copy//' -e 's/: .*//')
  [[ -z "$copyq_index" ]] && exit
  echo "$copyq_index" | xargs -I{} sh -c 'tmux set-buffer -b _temp_tmux_fzf "$(copyq read {})" && tmux paste-buffer -b _temp_tmux_fzf && tmux delete-buffer -b _temp_tmux_fzf'
elif [[ "$action" == "alfred" ]]; then
  DB_PATH="$HOME/Library/Application Support/Alfred/Databases/clipboard.alfdb"
  [[ -x "$(command -v sqlite3)" && -f "$DB_PATH" ]] || exit 1
  TMUX_FZF_OPTIONS="$TMUX_FZF_OPTIONS \
  --preview-label=' Clipboard History ' --preview-label-pos bottom \
  --preview \"echo {}\" --preview-window=wrap \
  --header='${BOLD}^Y${OFF} yank / ${BOLD}^E${OFF} edit' \
  --bind='enter:print(enter)+accept' \
  --bind='ctrl-y:print(ctrl-y)+accept' \
  --bind='ctrl-e:become(echo ctrl-e; printf {2..})+cancel'"
  QUERY="SELECT item FROM clipboard WHERE dataType = 0 ORDER BY ts DESC LIMIT 20"
  data=$(sqlite3 -json "$DB_PATH" "$QUERY")
  output=$(echo "$data" | jq -r 'map(.item) | join("\u0000")' | eval "$TMUX_FZF_BIN $TMUX_FZF_OPTIONS --read0 --accept-nth='{n}'")
  { read -r key; output=$(cat); } <<< "$output"
  case "$key" in
    enter)
      arr=($output)
      echo "$data" | jq -j -r '. as $d | $ARGS.positional | map(tonumber as $i | $d[$i].item) | join(" ")' --args "${arr[@]}" | tmux load-buffer -b _ - \; pasteb -d -b _
      ;;
    ctrl-y)
      arr=($output)
      for i in "${arr[@]}"; do
        echo "$data" | jq -j -r --argjson i $i '.[$i].item' | tmux load-buffer -
      done
      ;;
    ctrl-e) edit_clipboard "$output" ;;
  esac
elif [[ "$action" == "tinycast" ]]; then
  DB_PATH="$HOME/Library/Application Support/com.abueammar.tinycast/clipboard.sqlite3"
  [[ -x "$(command -v sqlite3)" && -f "$DB_PATH" ]] || exit 1
  TMUX_FZF_OPTIONS="$TMUX_FZF_OPTIONS \
  --preview-label=' Clipboard History ' --preview-label-pos bottom \
  --preview \"echo {}\" --preview-window=wrap \
  --header='${BOLD}^Y${OFF} yank / ${BOLD}^E${OFF} edit' \
  --bind='enter:print(enter)+accept' \
  --bind='ctrl-y:print(ctrl-y)+accept' \
  --bind='ctrl-e:become(echo ctrl-e; printf {2..})+cancel'"
  QUERY="SELECT text FROM items WHERE kind = 'text' ORDER BY created_at DESC LIMIT 20"
  data=$(sqlite3 -json "$DB_PATH" "$QUERY")
  output=$(echo "$data" | jq -r 'map(.text) | join("\u0000")' | eval "$TMUX_FZF_BIN $TMUX_FZF_OPTIONS --read0 --accept-nth='{n}'")
  { read -r key; output=$(cat); } <<< "$output"
  case "$key" in
    enter)
      arr=($output)
      echo "$data" | jq -j -r '. as $d | $ARGS.positional | map(tonumber as $i | $d[$i].text) | join(" ")' --args "${arr[@]}" | tmux load-buffer -b _ - \; pasteb -d -b _
      ;;
    ctrl-y)
      arr=($output)
      for i in "${arr[@]}"; do
        echo "$data" | jq -j -r --argjson i $i '.[$i].text' | tmux load-buffer -
      done
      ;;
    ctrl-e) edit_clipboard "$output" ;;
  esac
elif [[ "$action" == "buffer" ]]; then
  reload="'$CURRENT_DIR/buffer.sh' list"
  TMUX_FZF_OPTIONS="$TMUX_FZF_OPTIONS \
  --preview-label=' Tmux Buffers ' --preview-label-pos bottom \
  --header='${BOLD}^X${OFF} delete / ${BOLD}^C${OFF} copy / ${BOLD}^Y${OFF} yank / ${BOLD}^E${OFF} edit' \
  --bind='enter:execute(echo {+1} | xargs -I_ -n 1 tmux pasteb -b _ \\; send Space)+cancel' \
  --bind=\"ctrl-x:execute(echo {+1} | xargs -n 1 tmux deleteb -b)+reload($reload)\" \
  --bind='ctrl-c:execute(tmux showb -b {1} | pbcopy)' \
  --bind='ctrl-y:execute(tmux showb -b {1} | tmux loadb - \\; deleteb -b {1})+cancel' \
  --bind='ctrl-e:become(printf {1})+cancel'"
  output=$(list_buffers | eval "$TMUX_FZF_BIN $TMUX_FZF_OPTIONS --delimiter='  ' --preview='tmux showb -b {1}' --preview-window=wrap ")
  [[ -z "$output" ]] || edit_buffer "$output"
fi
