#!/usr/bin/env bash
# Toggle the 27" 4K monitor between portrait and landscape.
#   rotate.sh status  -> {"connected":true,"portrait":true,"name":"DP-1"}
#   rotate.sh toggle  -> flips it, then prints the new status
# The monitor is matched by model, not connector, so it follows the cable to
# any port. The chosen orientation is saved to ~/.local/state/omarchy/ (kept
# out of the dotfiles repo); monitors.lua reads it and places every screen.
set -uo pipefail

model="27C4KPDW"
portrait_transform=1   # 90°; use 3 if the screen is mounted the other way
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy"
state_file="$state_dir/rotate-27"

monitor_json() {
  hyprctl monitors -j 2>/dev/null | jq -c --arg m "$model" 'first(.[] | select(.model == $m)) // empty'
}

status() {
  local info="${1:-$(monitor_json)}"
  if [[ -z $info ]]; then
    echo '{"connected":false,"portrait":false,"name":""}'
    return
  fi
  jq -c '{connected: true, portrait: ((.transform % 2) == 1), name: .name}' <<<"$info"
}

toggle() {
  local info transform new_transform
  info="$(monitor_json)"
  [[ -n $info ]] || { status ""; return 1; }
  transform=$(jq -r .transform <<<"$info")
  if (( transform % 2 == 1 )); then new_transform=0; else new_transform=$portrait_transform; fi

  # monitors.lua reads this file and lays out every screen from it, so a
  # reload rotates the 27" and shifts the screens beside it in one go.
  mkdir -p "$state_dir" && printf '%s\n' "$new_transform" >"$state_file"
  hyprctl reload >/dev/null
  sleep 0.3
  status
}

case "${1:-status}" in
  status) status ;;
  toggle) toggle ;;
  *) echo "Usage: rotate.sh [status|toggle]" >&2; exit 2 ;;
esac
