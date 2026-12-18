#!/bin/sh
# Container IME bootstrap: WeTypeX (amd64) with Fcitx5, pinyin fallback on arm64.
# Runs inside the jlesage base image before WeChat starts.
set -eu

# Base image provides DISPLAY/DBUS for the app service, but source the helper
# as a fallback (e.g. manual runs under docker exec).
. /usr/local/bin/wx-service-env.sh 2>/dev/null || true

# jlesage's cinit exports HOME=/ for services; WeChat/Electron need a real home
# so that /root/.xwechat and /root/xwechat_files are used (USER_ID=0 mode).
if [ -z "${HOME:-}" ] || [ "$HOME" = "/" ]; then
    if [ "$(id -u)" = 0 ]; then
        export HOME=/root
    elif [ -d /config ] && [ -w /config ]; then
        export HOME=/config
    fi
fi

WETYPE_DEB_READY=0
if command -v fcitx5-wetypex-setup >/dev/null 2>&1; then
    WETYPE_DEB_READY=1
fi

# Persist WeTypeX runtime + user data on the /config volume across rebuilds.
if [ -d /config ] && [ ! -w /config ]; then
    echo "[start-im] /config not writable; using HOME" >&2
fi
if [ -d /config ] && [ -w /config ]; then
    export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/config/.config}"
    export XDG_DATA_HOME="${XDG_DATA_HOME:-/config/.local/share}"
    export XDG_CACHE_HOME="${XDG_CACHE_HOME:-/config/.cache}"
fi
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/fcitx5"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}/fcitx5"

if [ "$WETYPE_DEB_READY" = 1 ]; then
    # WeTypeX runtime: download once into the persistent /config volume.
    RUNTIME_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/fcitx5-wetypex/runtime"
    if [ ! -f "$RUNTIME_DIR/manifest.txt" ]; then
        if [ "${WETYPEX_WAIT_DOWNLOAD:-0}" = 1 ]; then
            echo "[start-im] preparing WeTypeX runtime (waiting for download)..." >&2
            fcitx5-wetypex-setup --download --accept-upstream-license >/tmp/wetypex-setup.log 2>&1 || \
                echo "[start-im] WeTypeX runtime download failed; falling back to pinyin" >&2
        else
            echo "[start-im] WeTypeX runtime missing; downloading in background; using pinyin for this start" >&2
            (fcitx5-wetypex-setup --download --accept-upstream-license >/tmp/wetypex-setup.log 2>&1) &
        fi
    fi
fi

# Input method profile: wetypex primary when the core is ready, pinyin fallback.
# Do not require the full --check exit code: it also fails when optional UI
# assets are missing, although the input core itself is usable.
RUNTIME_OK=0
if [ "$WETYPE_DEB_READY" = 1 ]; then
    CHECK_JSON="$(fcitx5-wetypex-setup --check 2>/dev/null || true)"
    if [ -n "$CHECK_JSON" ] && printf '%s' "$CHECK_JSON" | python3 -c \
        'import json,sys; d=json.load(sys.stdin); raise SystemExit(0 if d.get("runtime_installed") and d.get("core_ready") else 1)' 2>/dev/null; then
        RUNTIME_OK=1
    fi
fi
if [ "$RUNTIME_OK" = 1 ]; then
    IM_DEFAULT=wetypex
else
    IM_DEFAULT=pinyin
fi

cat > "$CFG/profile" <<PROFILE
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=$IM_DEFAULT

[Groups/0/Items/0]
Name=$IM_DEFAULT
Layout=

[Groups/0/Items/1]
Name=keyboard-us
Layout=

[GroupOrder]
0=Default
PROFILE

# Disable Ctrl+Space switching so the remote IM stays pinned.
cat > "$CFG/config" <<CONFIG
[Hotkey]
EnumerateWithTriggerKeys=True
ModifierOnlyKeyTimeout=144

[Hotkey/TriggerKeys]
0=Control+Alt+Shift+F12

[Behavior]
ActiveByDefault=True
ShareInputState=All
PreeditEnabledByDefault=True
AllowInputMethodForPassword=False
ShowInputMethodInformation=True
ShowFirstInputMethodInformation=True
DefaultPageSize=9
PreloadInputMethod=True
AutoSavePeriod=30
CONFIG

# Use the base image's session D-Bus when available; otherwise start one.
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=/tmp/dbus-wetypex"
    dbus-daemon --session --address="$DBUS_SESSION_BUS_ADDRESS" --fork 2>/dev/null || true
fi
export DBUS_SESSION_BUS_ADDRESS

# Start Fcitx5 once; the app service can be respawned without duplicating it.
if ! pgrep -x fcitx5 >/dev/null 2>&1; then
    fcitx5 -d --enable xim >/tmp/fcitx5.log 2>&1 || true
    sleep 2
fi

if command -v fcitx5-remote >/dev/null 2>&1; then
    fcitx5-remote -s "$IM_DEFAULT" >/dev/null 2>&1 || true
    state="$(fcitx5-remote 2>/dev/null || echo '?')"
    echo "[start-im] input method profile: $IM_DEFAULT (fcitx5-remote state: $state)" >&2
fi

exec "$@"
