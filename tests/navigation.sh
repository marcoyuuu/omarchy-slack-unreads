#!/usr/bin/bash
set -eu
cd "$(dirname "$0")/.."
export scratch
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
export XDG_RUNTIME_DIR="$scratch" PATH="$scratch:$PATH"
for cmd in hyprctl gtk-launch; do
  printf '%s\n' '#!/usr/bin/bash' "$cmd \"\$@\"" > "$scratch/$cmd"
  chmod +x "$scratch/$cmd"
done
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

# A second selection during cold start must finish last.
gtk-launch() { touch "$scratch/launched"; }
hyprctl() {
  if [[ $1 == clients ]]; then
    if [[ -f $scratch/ready ]]; then
      echo '[{"class":"slack","mapped":true,"address":"0x2","focusHistoryID":0}]'
    else
      echo '[]'
    fi
  else
    echo "$*" >> "$scratch/log"
  fi
}
export -f gtk-launch hyprctl
./open-view threads &
first=$!
for ((i=0;i<100;i++)); do
  [[ -f $scratch/launched ]] && break
  sleep .01
done
[[ -f $scratch/launched ]]
# The worker must own the runtime lock while waiting for the first window.
if flock -n "$scratch/yu.slack-inbox.navigation.lock" true; then exit 1; fi
./open-unreads &
second=$!
touch "$scratch/ready"
wait "$first"
wait "$second"
mapfile -t keys < <(grep send_shortcut "$scratch/log")
[[ ${#keys[@]} == 2 && ${keys[0]} == *'key = "t"'* && ${keys[1]} == *'key = "a"'* ]]

hyprctl() { sleep 8; }
export -f hyprctl
if ./open-view threads; then exit 1; fi
flock -n "$scratch/yu.slack-inbox.navigation.lock" true
