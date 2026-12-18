ARG BASE_IMAGE=ricwang/docker-wechat:base
FROM ${BASE_IMAGE}

ARG TARGETARCH
ARG WECHAT_DOWNLOAD_PAGE="https://linux.weixin.qq.com/"
ARG WETYPEPX_DEB=packages/fcitx5-wetypex_3.0.3.697-3_amd64.deb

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
    DEB="$(ls /tmp/wetypex-packages/fcitx5-wetypex_*_${TARGETARCH}.deb 2>/dev/null || true)"; \
    if [ -n "$DEB" ]; then \
        apt-get update; \
        apt-get install -y --no-install-recommends \
            fcitx5 fcitx5-chinese-addons fcitx5-frontend-gtk3 fcitx5-frontend-qt5 \
            libfcitx5-qt1 dbus-x11 xdotool wmctrl xclip x11-utils x11-xserver-utils \
            procps psmisc bubblewrap; \
        dpkg -i "$DEB" || apt-get -f install -y; \
        rm -rf /var/lib/apt/lists/*; \
    else \
        echo "WeTypeX deb not available for ${TARGETARCH}; installing pinyin fallback" >&2; \
        apt-get update; \
        apt-get install -y --no-install-recommends \
            fcitx5 fcitx5-chinese-addons fcitx5-frontend-gtk3 fcitx5-frontend-qt5 \
            libfcitx5-qt1 dbus-x11 xdotool wmctrl xclip x11-utils x11-xserver-utils \
            procps psmisc; \
        rm -rf /var/lib/apt/lists/*; \
    fi; \
    rm -rf /tmp/wetypex-packages

# ─── 定制 noVNC 页面（1:1 清晰度适配 + 输入法焦点修复 + 剪贴板桥）───────
# jlesage/baseimage-gui ships noVNC under /opt/noVNC; console.html replaces its
# index page and rfb.js.patch pins lossless encodings.
COPY novnc/console.html /opt/noVNC/console.html
COPY novnc/rfb.js.patch /tmp/rfb.js.patch
RUN set -eux; \
    if [ -f /opt/noVNC/core/rfb.js ]; then \
        if patch -d /opt/noVNC -p1 < /tmp/rfb.js.patch; then \
            echo "rfb.js patched"; \
        else \
            echo "rfb.js.patch did not apply; keeping stock encoder list" >&2; \
        fi; \
    else \
        echo "noVNC not at /opt/noVNC; keeping stock page" >&2; \
    fi; \
    rm -f /tmp/rfb.js.patch

# ─── 启动脚本：dbus + fcitx5 + WeTypeX profile + wechat ────────────────
COPY scripts/start-im.sh /usr/local/bin/start-im.sh
COPY scripts/clipboard-api.py /usr/local/bin/clipboard-api.py
COPY scripts/keep-wechat-visible.sh /usr/local/bin/keep-wechat-visible.sh
RUN chmod +x /usr/local/bin/start-im.sh \
              /usr/local/bin/clipboard-api.py \
              /usr/local/bin/keep-wechat-visible.sh

# 注入 IME 环境变量 + 禁用 jlesage 的主机剪贴板同步（与 /clip 桥冲突）
RUN set-cont-env GTK_IM_MODULE fcitx \
    && set-cont-env QT_IM_MODULE fcitx \
    && set-cont-env XMODIFIERS '@im=fcitx' \
    && set-cont-env SDL_IM_MODULE fcitx \
    && set-cont-env GLFW_IM_MODULE fcitx \
    && chmod -x /etc/cont-env.d/GTK_IM_MODULE /etc/cont-env.d/QT_IM_MODULE \
                /etc/cont-env.d/XMODIFIERS /etc/cont-env.d/SDL_IM_MODULE \
                /etc/cont-env.d/GLFW_IM_MODULE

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
