ARG BASE_IMAGE=ricwang/docker-wechat:base
FROM ${BASE_IMAGE}

ARG TARGETARCH
ARG WECHAT_DOWNLOAD_PAGE="https://linux.weixin.qq.com/"
ARG WETYPEX_DEB_URL=""
ARG WETYPEX_DEB_SHA256="2370801d28f0b210265a4739873d8a7089f2f2e9499051a7cd078caf911bc03c"
COPY scripts/resolve-wechat-download.sh /usr/local/bin/resolve-wechat-download
RUN chmod +x /usr/local/bin/resolve-wechat-download

# 从微信 Linux 官网解析当前架构的 deb 链接并安装；腾讯下载源偶尔会断连，curl 需要显式重试。
RUN set -eux; \
    WECHAT_DEB_URL="$(resolve-wechat-download "${TARGETARCH:-}" "$WECHAT_DOWNLOAD_PAGE")"; \
    curl --fail --location --retry 5 --retry-delay 10 --retry-all-errors --connect-timeout 30 \
    --output /tmp/WeChatLinux.deb "$WECHAT_DEB_URL"; \
    APP_VERSION="$(dpkg-deb -f /tmp/WeChatLinux.deb Version)"; \
    dpkg -i /tmp/WeChatLinux.deb; \
    rm /tmp/WeChatLinux.deb; \
    set-cont-env APP_VERSION "$APP_VERSION"; \
    chmod -x /etc/cont-env.d/APP_VERSION

# ─── WeTypeX 中文输入法（amd64 only；arm64 走 pinyin 回退）──────────────
COPY packages/ /tmp/wetypex-packages/
RUN set -eux; \
    ARCH="${TARGETARCH:-$(dpkg --print-architecture)}"; \
    DEB="$(ls /tmp/wetypex-packages/fcitx5-wetypex_*_${ARCH}.deb 2>/dev/null || true)"; \
    if [ -z "$DEB" ] && [ "$ARCH" = "amd64" ] && [ -n "${WETYPEX_DEB_URL:-}" ]; then \
        curl --fail --location --retry 5 --retry-delay 5 --connect-timeout 30 \
            --output /tmp/wetypex.deb "$WETYPEX_DEB_URL"; \
        echo "$WETYPEX_DEB_SHA256  /tmp/wetypex.deb" | sha256sum -c -; \
        DEB=/tmp/wetypex.deb; \
    fi; \
    if [ -n "$DEB" ]; then \
        apt-get update; \
        apt-get install -y --no-install-recommends \
            fcitx5 fcitx5-chinese-addons fcitx5-frontend-gtk3 fcitx5-frontend-qt5 \
            libfcitx5-qt1 libimecore0 libimepinyin0 libc++1 libunwind8 libunwind-14 \
            libqt5widgets5 libqt5network5 libqt5dbus5 libqt5svg5 libqt5webenginewidgets5 \
            libjson-c5 libfontconfig1 fontconfig libwayland-client0 opencc wl-clipboard \
            libnotify-bin pipewire-bin ffmpeg pkexec policykit-1 python3-fonttools python3-pil \
            dbus dbus-x11 python3 xdotool wmctrl xclip x11-utils x11-xserver-utils \
            util-linux procps psmisc bubblewrap; \
        dpkg -i "$DEB" || apt-get -f install -y; \
        rm -f /tmp/wetypex.deb; \
        rm -rf /var/lib/apt/lists/*; \
    else \
        echo "WeTypeX deb not available for ${TARGETARCH}; installing pinyin fallback" >&2; \
        apt-get update; \
        apt-get install -y --no-install-recommends \
            fcitx5 fcitx5-chinese-addons fcitx5-frontend-gtk3 fcitx5-frontend-qt5 \
            libfcitx5-qt1 dbus dbus-x11 python3 xdotool wmctrl xclip x11-utils x11-xserver-utils \
            procps psmisc; \
        rm -rf /var/lib/apt/lists/*; \
    fi; \
    rm -rf /tmp/wetypex-packages

# ─── 定制 jlesage noVNC：注入插件 + 无损编码 + 本地 API 路由 ───────────
COPY novnc/wetypex-widgets.html /opt/noVNC/wetypex-widgets.html
COPY scripts/patch-novnc.py /usr/local/bin/patch-novnc.py
COPY scripts/11-wetypex-nginx.sh /etc/cont-init.d/11-wetypex-nginx.sh
RUN set -eux; \
    chmod +x /usr/local/bin/patch-novnc.py /etc/cont-init.d/11-wetypex-nginx.sh; \
    python3 /usr/local/bin/patch-novnc.py /opt/noVNC /opt/noVNC/wetypex-widgets.html; \
    rm -f /opt/noVNC/wetypex-widgets.html; \
    sed -i '/include \/var\/tmp\/nginx\/term\[\.\]conf;/a\	include /var/tmp/nginx/wetypex.conf;' \
        /opt/base/etc/nginx/default_site.conf; \
    sed -i '/include \/var\/tmp\/nginx\/wetypex\.conf;/a\	include /var/tmp/nginx/wetypex-access.conf;' \
        /opt/base/etc/nginx/default_site.conf; \
    grep -q 'window.__wxUI = UI;' /opt/noVNC/index.html; \
    grep -q 'include /var/tmp/nginx/wetypex.conf;' /opt/base/etc/nginx/default_site.conf; \
    sed -i '/include \/var\/tmp\/nginx\/wetypex-access\.conf;/a\	include /var/tmp/nginx/wetypex-cert.conf;' \
        /opt/base/etc/nginx/default_site.conf; \
    grep -q 'include /var/tmp/nginx/wetypex-access.conf;' /opt/base/etc/nginx/default_site.conf; \
    grep -q 'include /var/tmp/nginx/wetypex-cert.conf;' /opt/base/etc/nginx/default_site.conf

# ─── 启动脚本：dbus + fcitx5 + WeTypeX profile + wechat ────────────────
COPY scripts/start-im.sh /usr/local/bin/start-im.sh
COPY scripts/clipboard-api.py /usr/local/bin/clipboard-api.py
COPY scripts/keep-wechat-visible.sh /usr/local/bin/keep-wechat-visible.sh
COPY scripts/wx-service-env.sh /usr/local/bin/wx-service-env.sh
COPY scripts/wetypex-login-watchdog.sh /usr/local/bin/wetypex-login-watchdog.sh
RUN set -eux; \
    chmod +x /usr/local/bin/start-im.sh \
             /usr/local/bin/clipboard-api.py \
             /usr/local/bin/keep-wechat-visible.sh \
             /usr/local/bin/wx-service-env.sh \
             /usr/local/bin/wetypex-login-watchdog.sh; \
    mkdir -p /etc/services.d/wetypex-bridge /etc/services.d/wetypex-watchdog /etc/services.d/wetypex-login-watchdog; \
    printf '%s\n' '#!/bin/sh' \
        '. /usr/local/bin/wx-service-env.sh' \
        'exec /usr/bin/python3 /usr/local/bin/clipboard-api.py' \
        > /etc/services.d/wetypex-bridge/run; \
    printf '%s\n' '#!/bin/sh' \
        '. /usr/local/bin/wx-service-env.sh' \
        'exec /usr/local/bin/keep-wechat-visible.sh' \
        > /etc/services.d/wetypex-watchdog/run; \
    printf '%s\n' '#!/bin/sh' \
        '. /usr/local/bin/wx-service-env.sh' \
        'exec /usr/local/bin/wetypex-login-watchdog.sh' \
        > /etc/services.d/wetypex-login-watchdog/run; \
    chmod +x /etc/services.d/wetypex-bridge/run /etc/services.d/wetypex-watchdog/run \
             /etc/services.d/wetypex-login-watchdog/run; \
    touch /etc/services.d/wetypex-bridge/respawn /etc/services.d/wetypex-watchdog/respawn \
          /etc/services.d/wetypex-login-watchdog/respawn; \
    touch /etc/services.d/wetypex-bridge/xvnc.dep /etc/services.d/wetypex-bridge/dbus.dep; \
    touch /etc/services.d/wetypex-watchdog/xvnc.dep; \
    touch /etc/services.d/wetypex-login-watchdog/xvnc.dep; \
    touch /etc/services.d/app/wetypex-bridge.dep /etc/services.d/app/wetypex-watchdog.dep \
          /etc/services.d/app/wetypex-login-watchdog.dep; \
    touch /etc/services.d/default/wetypex-bridge.dep /etc/services.d/default/wetypex-watchdog.dep \
          /etc/services.d/default/wetypex-login-watchdog.dep

# 注入 IME 环境变量 + 禁用 jlesage 的主机剪贴板同步（与 /clip 桥冲突）
RUN set-cont-env GTK_IM_MODULE fcitx \
    && set-cont-env QT_IM_MODULE fcitx \
    && set-cont-env XMODIFIERS '@im=fcitx' \
    && set-cont-env SDL_IM_MODULE fcitx \
    && set-cont-env GLFW_IM_MODULE fcitx \
    && set-cont-env WECHAT_WEB_RESOLUTION_FILE /config/wechat-web-resolution-mode \
    && chmod -x /etc/cont-env.d/GTK_IM_MODULE /etc/cont-env.d/QT_IM_MODULE \
                /etc/cont-env.d/XMODIFIERS /etc/cont-env.d/SDL_IM_MODULE \
                /etc/cont-env.d/GLFW_IM_MODULE \
                /etc/cont-env.d/WECHAT_WEB_RESOLUTION_FILE

RUN printf '%s\n' '#!/bin/sh' \
        'exec /usr/local/bin/start-im.sh /usr/bin/wechat --ozone-platform=x11' \
        > /startapp.sh && chmod +x /startapp.sh

# 恢复 jlesage 基础镜像原有的符号链接（运行时 s6 init 需要通过这些
# 符号链接管理用户数据库，构建阶段临时替换为真实文件以支持 dpkg）
RUN rm -f /etc/passwd /etc/group /etc/shadow \
    && ln -s /tmp/.passwd /etc/passwd \
    && ln -s /tmp/.group /etc/group \
    && ln -s /tmp/.shadow /etc/shadow

VOLUME /config
VOLUME /root/.xwechat
VOLUME /root/xwechat_files
VOLUME /root/downloads
