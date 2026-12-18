#!/bin/sh
# Container IME bootstrap: WeTypeX (amd64) with Fcitx5, pinyin fallback on arm64.
# Runs inside the jlesage base image before WeChat starts.
set -eu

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
    # WeTypeX runtime: download on first start unless already prepared on /config.
    if ! fcitx5-wetypex-setup --check >/dev/null 2>&1; then
        echo "[start-im] preparing WeTypeX runtime (first run downloads from Tencent)..." >&2
        fcitx5-wetypex-setup --download --accept-upstream-license >/dev/null 2>&1 || \
            echo "[start-im] WeTypeX runtime download failed; falling back to pinyin" >&2
    fi
fi

# Input method profile: wetypex primary, keyboard-us fallback.
if command -v fcitx5-wetypex-setup >/dev/null 2>&1 && fcitx5-wetypex-setup --check >/dev/null 2>&1; then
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
DefaultPageSize=7
PreloadInputMethod=True
AutoSavePeriod=30
CONFIG

# Start a session D-Bus and Fcitx5 (XIM + DBus frontends).
DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=/tmp/dbus-wechat}"
if ! dbus-daemon --session --address="$DBUS_SESSION_BUS_ADDRESS" --fork 2>/dev/null; then
    export DBUS_SESSION_BUS_ADDRESS
fi
export DBUS_SESSION_BUS_ADDRESS
fcitx5 -d --enable xim >/tmp/fcitx5.log 2>&1 || true
sleep 2

if command -v fcitx5-remote >/dev/null 2>&1; then
    fcitx5-remote -s "$IM_DEFAULT" >/dev/null 2>&1 || true
    echo "[start-im] input method: $(fcitx5-remote -n 2>/dev/null || echo '?')" >&2
fi

# Clipboard + resolution API on loopback (proxied by the base image nginx).
python3 /usr/local/bin/clipboard-api.py >/tmp/clipboard-api.log 2>&1 &
if command -v wmctrl >/dev/null 2>&1; then
    /usr/local/bin/keep-wechat-visible.sh >/tmp/watchdog.log 2>&1 &
fi

exec "$@"
