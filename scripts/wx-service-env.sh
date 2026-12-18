#!/bin/sh
# Populate HOME / DISPLAY / DBUS_SESSION_BUS_ADDRESS for s6 services that are
# not the base image's "app" service.  The jlesage base image computes DISPLAY
# at runtime and keeps its session bus at /tmp/dbus.base.
if [ -z "${HOME:-}" ] || [ "$HOME" = "/" ]; then
    if [ "$(id -u)" = 0 ]; then
        export HOME=/root
    elif [ -d /config ] && [ -w /config ]; then
        export HOME=/config
    fi
fi
if [ -z "${DISPLAY:-}" ]; then
    DISPLAY="$(pgrep -a Xvnc 2>/dev/null | sed -n 's/.* \(:[0-9][0-9]*\)$/\1/p' | head -n 1)"
    [ -n "$DISPLAY" ] || DISPLAY=":0"
    export DISPLAY
fi
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=/tmp/dbus.base"
fi
if [ -z "${WECHAT_WEB_RESOLUTION_FILE:-}" ]; then
    export WECHAT_WEB_RESOLUTION_FILE="/config/wechat-web-resolution-mode"
fi
# Wait for the X server to accept connections; cinit starts services in
# parallel, so the bridge/watchdog can otherwise race the Xvnc startup.
i=0
while [ "$i" -lt 30 ]; do
    xrandr >/dev/null 2>&1 && break
    sleep 1
    i=$((i+1))
done
