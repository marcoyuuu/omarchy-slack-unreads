#!/usr/bin/bash
set -eu
cd "$(dirname "$0")/.."
hyprctl() {
  if [[ $1 == clients ]]; then
    echo '[{"class":"slack","mapped":true,"address":"0x1","focusHistoryID":5},
           {"class":"Slack","mapped":true,"address":"0x2","focusHistoryID":1},
           {"class":"slack","mapped":true,"address":"0x3","focusHistoryID":-1},
           {"class":"other","mapped":true,"address":"0x4","focusHistoryID":0}]'
  else
    echo "$*"
  fi
}
export -f hyprctl
for view in threads unreads; do
  if [[ $view == threads ]]; then output=$(./open-view threads); key=t
  else output=$(./open-unreads); key=a; fi
  [[ $output == *'focus({ window = "address:0x2"'* ]]
  [[ $output == *"key = \"$key\", window = \"address:0x2\""* ]]
done
