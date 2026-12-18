#!/bin/sh
# Keep the WeChat window mapped and maximized inside the container display.
set -u
DISPLAY_NUM="${WECHAT_WEB_DISPLAY:-${DISPLAY:-:99}}"
RES_FILE="${WECHAT_WEB_RESOLUTION_FILE:-$HOME/.local/share/wechat-web/resolution-mode}"
export DISPLAY="$DISPLAY_NUM"

screen_w() { xdpyinfo 2>/dev/null | awk '/dimensions:/{print $2}' | cut -dx -f1; }
screen_h() { xdpyinfo 2>/dev/null | awk '/dimensions:/{print $2}' | cut -dx -f2; }

maximize_full() {
  wid="$1"; hex=$(printf '0x%x' "$wid")
  xprop -id "$wid" -remove WM_NORMAL_HINTS >/dev/null 2>&1 || true
  wmctrl -i -r "$hex" -b remove,maximized_vert,maximized_horz >/dev/null 2>&1 || true
  sleep 0.15
  wmctrl -i -r "$hex" -b add,maximized_vert,maximized_horz >/dev/null 2>&1 || true
}

find_main_window() {
  for cand in $(xdotool search --name '^(微信|WeChat|Wechat|wechat|Weixin|weixin)$' 2>/dev/null); do
    eval "$(xdotool getwindowgeometry --shell "$cand" 2>/dev/null)" || continue
    if [ "${WIDTH:-0}" -gt 500 ]; then
      echo "$cand"
      return
    fi
  done
  return 1
}

while :; do
  wid=$(find_main_window 2>/dev/null) || wid=
  if [ -n "$wid" ]; then
    if xwininfo -id "$wid" 2>/dev/null | grep -q 'IsUnMapped'; then
      wmctrl -i -a "$(printf '0x%x' "$wid")" >/dev/null 2>&1 || true
      xdotool windowmap "$wid" >/dev/null 2>&1 || true
    fi
    eval "$(xdotool getwindowgeometry --shell "$wid" 2>/dev/null)" || true
    sw=$(screen_w); sh=$(screen_h)
    if [ -s "$RES_FILE" ]; then
      mode=$(cat "$RES_FILE" 2>/dev/null | tr -d '[:space:]')
      if printf '%s' "$mode" | grep -Eq '^[0-9]{3,4}x[0-9]{3,4}$'; then
        tw=${mode%x*}; th=${mode#*x}
        if [ "${sw:-0}" != "$tw" ] || [ "${sh:-0}" != "$th" ]; then
          xrandr --fb "${tw}x${th}" >/dev/null 2>&1 || true
          sleep 0.5
        fi
        eval "$(xdotool getwindowgeometry --shell "$wid" 2>/dev/null)" || true
        if [ "${WIDTH:-0}" -gt 500 ]; then
          if [ "${WIDTH:-0}" -lt "$tw" ] || [ "${HEIGHT:-0}" -lt "$th" ]; then
            maximize_full "$wid"
          fi
        fi
        sleep 2; continue
      fi
    fi
    # Auto mode: browser owns framebuffer via /fit; only keep maximized.
    if [ "${WIDTH:-0}" -gt 500 ]; then
      if [ "${WIDTH:-0}" -lt "${sw:-0}" ] || [ "${HEIGHT:-0}" -lt "${sh:-0}" ]; then
        maximize_full "$wid"
      fi
    fi
  fi
  sleep 2
done
