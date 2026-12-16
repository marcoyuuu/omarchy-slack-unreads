#!/usr/bin/bash
# Run the compositor callback with a mock window list using the Lua CLI.
set -eu
cd "$(dirname "$0")/.."
hyprctl() {
  [[ $1 == repl ]] || return 1
  lua - "$2" <<'LUA'
local target = {class='Slack', mapped=true, focus_history_id=1}
local windows = {
  {class='slack', mapped=true, focus_history_id=5},
  target,
  {class='slack', mapped=true, focus_history_id=-1},
  {class='other', mapped=true, focus_history_id=0},
  {class='slack', mapped=false, focus_history_id=0}
}
local calls = 0
hl = {
  get_windows=function() return os.getenv('EMPTY') and {} or windows end,
  dsp={focus=function(t) t.kind="focus"; return t end, send_shortcut=function(t) t.kind="shortcut"; return t end},
  dispatch=function(t)
    calls = calls + 1
    assert(t.window == target)
    assert(t.kind == (calls == 1 and "focus" or "shortcut"))
    if calls == 2 then assert(t.mods == 'CTRL+SHIFT' and t.key == os.getenv('KEY')) end
    return {ok = os.getenv("REJECT") ~= t.kind}
  end
}
local result = assert(load(arg[1]))()
assert(calls == (os.getenv('EMPTY') and 0 or os.getenv('REJECT') == 'focus' and 1 or 2))
print(result)
LUA
}
gtk-launch() { [[ $1 == slack ]] && echo launched; }
export -f hyprctl gtk-launch
KEY=t ./open-view threads
KEY=a ./open-unreads
[[ $(EMPTY=1 ./open-view threads) == launched ]]
if ./open-view invalid; then exit 1; fi
for kind in focus shortcut; do
  if KEY=t REJECT=$kind ./open-view threads; then exit 1; fi
done
