#!/bin/sh
# Detect a stuck WeChat login: the login window stays 280x380 with no QR code
# rendered (spinner loop). Restart only the WeChat process so s6 respawns it
# with a fresh login session. Only acts while not yet logged in.
set -u
export DISPLAY="${WECHAT_WEB_DISPLAY:-${DISPLAY:-:0}}"
STATE_DIR="/config/.login-watchdog"
STAMP_FILE="$STATE_DIR/last-restart"
MAX_RESTARTS="${WETY_LOGIN_RESTART_MAX:-3}"
WINDOW_SECONDS="${WETY_LOGIN_RESTART_WINDOW:-3600}"

mkdir -p "$STATE_DIR" 2>/dev/null || STATE_DIR="/tmp/login-watchdog"

wechat_pid() {
    pgrep -f 'wechat --ozone-platform=x11' | head -n 1
}

# The login dialog is exactly 280x380; a stuck session keeps it forever.
login_window_present() {
    for cand in $(xdotool search --name '^(微信|WeChat|Wechat)$' 2>/dev/null); do
        eval "$(xdotool getwindowgeometry --shell "$cand" 2>/dev/null)" || continue
        if [ "${WIDTH:-0}" = 280 ] && [ "${HEIGHT:-0}" = 380 ]; then
            return 0
        fi
    done
    return 1
}

logged_in() {
    # Main window wider than the login dialog means the user is logged in.
    for cand in $(xdotool search --name '^(微信|WeChat|Wechat)$' 2>/dev/null); do
        eval "$(xdotool getwindowgeometry --shell "$cand" 2>/dev/null)" || continue
        if [ "${WIDTH:-0}" -gt 500 ]; then
            return 0
        fi
    done
    return 1
}

restart_count_in_window() {
    now=$(date +%s)
    count=0
    for ts in $(cat "$STAMP_FILE" 2>/dev/null); do
        [ $((now - ts)) -le "$WINDOW_SECONDS" ] && count=$((count + 1))
    done
    echo "$count"
}

record_restart() {
    now=$(date +%s)
    {
        cat "$STAMP_FILE" 2>/dev/null
        echo "$now"
    } | while read -r ts; do
        [ $((now - ts)) -le "$WINDOW_SECONDS" ] && echo "$ts"
    done > "$STAMP_FILE.new"
    mv "$STAMP_FILE.new" "$STAMP_FILE"
}

# Grace period: give WeChat 45s after process start before judging.
start_time=$(date +%s)
while :; do
    pid=$(wechat_pid)
    if [ -z "$pid" ]; then
        start_time=$(date +%s)
        sleep 5
        continue
    fi
    if [ "$(($(date +%s) - start_time))" -lt 45 ]; then
        sleep 5
        continue
    fi
    if logged_in; then
        # Logged in: nothing to do. Reset grace clock if the process changes.
        sleep 15
        continue
    fi
    if login_window_present; then
        pid_age=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ')
        if [ -n "$pid_age" ] && [ "$pid_age" -gt 180 ]; then
            if [ "$(restart_count_in_window)" -lt "$MAX_RESTARTS" ]; then
                echo "[login-watchdog] login window stuck ${pid_age}s; restarting wechat pid=$pid" >&2
                kill -TERM "$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null
                record_restart
                start_time=$(date +%s)
                sleep 10
                continue
            fi
            echo "[login-watchdog] restart limit reached ($MAX_RESTARTS in ${WINDOW_SECONDS}s); leaving it alone" >&2
        fi
    fi
    sleep 10
done
