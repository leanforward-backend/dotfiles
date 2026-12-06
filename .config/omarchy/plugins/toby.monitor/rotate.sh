#!/usr/bin/env bash
# Toggle each 27" 4K monitor between portrait and landscape, independently.
#   rotate.sh status         -> [{"name":"DP-2","portrait":true},{"name":"HDMI-A-1","portrait":false}]
#   rotate.sh toggle <name>  -> flips that monitor, then prints the new status
# Both 27" screens are the same model with the same blank serial, so the
# port is the only thing that tells them apart; the list is ordered left to
# right. Each choice is saved to ~/.local/state/omarchy/rotate-<port> (kept out
# of the dotfiles repo), where <port> is HDMI or DP: a USB-C screen shows up as
# DP-1 or DP-2 depending on the port and GPU mode. monitors.lua reads them and
# places every screen; keep rotate_key in step with its rotate_key().
set -uo pipefail

model="27C4KPDW"
portrait_transform=1   # 90°; use 3 if the screens are mounted the other way
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/omarchy"

monitors_json() {
  hyprctl monitors -j 2>/dev/null | jq -c --arg m "$model" '[.[] | select(.model == $m)] | sort_by(.x)'
}

status() {
  local info="${1:-$(monitors_json)}"
  [[ -n $info ]] || info='[]'
  jq -c 'map({name: .name, portrait: ((.transform % 2) == 1)})' <<<"$info"
}

rotate_key() {
  local name="$1" info="$2" dp_count
  if [[ $name == HDMI* ]]; then echo HDMI; return; fi
  dp_count=$(jq '[.[] | select(.name | startswith("HDMI") | not)] | length' <<<"$info")
  if (( dp_count > 1 )); then echo "$name"; else echo DP; fi
}

toggle() {
  local name="${1:-}" info transform new_transform
  info="$(monitors_json)"
  [[ -n $info ]] || info='[]'
  # No name: the leftmost 27", for callers of the old single-monitor interface.
  [[ -n $name ]] || name=$(jq -r '.[0].name // empty' <<<"$info")
  transform=$(jq -r --arg n "$name" 'first(.[] | select(.name == $n) | .transform) // empty' <<<"$info")
  [[ -n $transform ]] || { status "$info"; return 1; }
  if (( transform % 2 == 1 )); then new_transform=0; else new_transform=$portrait_transform; fi

  # monitors.lua reads this file and lays out every screen from it, so a
  # reload rotates the screen and shifts the screens beside it in one go.
  mkdir -p "$state_dir" && printf '%s\n' "$new_transform" >"$state_dir/rotate-$(rotate_key "$name" "$info")"
  hyprctl reload >/dev/null
  sleep 0.3
  status
}

case "${1:-status}" in
  status) status ;;
  toggle) toggle "${2:-}" ;;
  *) echo "Usage: rotate.sh [status|toggle [connector]]" >&2; exit 2 ;;
esac
