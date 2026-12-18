# docker-wechat（wetypex 分支）

在 Docker 里运行微信 Linux 版，浏览器即开即用：**微信输入法（WeTypeX）中文输入、1:1 物理像素清晰适配、剪贴板文本/图片直通、HTTPS 登录认证**。

基于 [RICwang/docker-wechat](https://github.com/RICwang/docker-wechat)（jlesage baseimage-gui）深度定制，本 README 覆盖上游内容，`wetypex` 分支的完整改动见下方[「本 fork 的改动」](#本-fork-的改动wetypex-分支)。

## 快速开始

```bash
git clone https://github.com/xiaren-zhuxin1/docker-wechat.git
cd docker-wechat
cp .env.example .env        # 编辑填 VNC_PASSWORD / WEB_PASSWORD
mkdir -p config
docker compose up -d --build
# 浏览器打开 https://<主机>:5800/
```

登录 jlesage 页面（`WEB_USER` / `WEB_PASSWORD`）后 VNC 密码自动填入；微信扫码登录一次，数据持久化在 `./config/`，升级镜像无需重新扫码。

## 升级微信客户端

微信 Linux 版没有自升级通道；本仓库构建时自动从[官网](https://linux.weixin.qq.com/)解析**最新** deb。升级 = 重建镜像 + 重建容器：

```bash
docker compose build --pull   # --pull 同时更新基础镜像
docker compose up -d
```

聊天记录、登录态都在 `./config/` 卷里，升级后不用重新扫码。CI 也会每天检查新版本并自动构建镜像（见下文 CI）。

# 平台支持
镜像构建支持 `linux/amd64` 和 `linux/arm64`。构建时会从[微信 Linux 版官网](https://linux.weixin.qq.com/)解析当前架构对应的最新 deb 下载链接。官网同时提供 LoongArch deb，但当前使用的 GUI base image 暂无 LoongArch 平台镜像，因此暂不发布 LoongArch 镜像。

# 环境变量
| 环境变量       | 描述                                  | 默认值 |
|----------------|----------------------------------------------|---------|
|`LANG`| 设置[区域设置](https://en.wikipedia.org/wiki/Locale_(computer_software))，用于定义应用程序的语言（**如果支持**）。区域设置的格式为`语言[_地区][.编码集]`，其中语言是[ISO 639语言代码](https://en.wikipedia.org/wiki/List_of_ISO_639-1_codes)，地区是[ISO 3166国家代码](https://en.wikipedia.org/wiki/ISO_3166-1#Current_codes)，编码集是字符集，如`UTF-8`。例如，使用UTF-8编码的澳大利亚英语表示为`en_AU.UTF-8`。 | `en_US.UTF-8` |
|`TZ`| 容器使用的[时区](http://en.wikipedia.org/wiki/List_of_tz_database_time_zones)。时区也可以通过映射主机和容器之间的`/etc/localtime`来设置。 | `Asia/Shanghai` |
|`KEEP_APP_RUNNING`| 当设置为`1`时，如果应用程序崩溃或终止，将自动重启。 | `0` |
|`APP_NICENESS`| 应用程序运行的优先级。nice值-20是最高优先级，19是最低优先级。默认nice值为0。**注意**：负nice值（提高优先级）需要额外权限。在这种情况下，容器应使用docker选项`--cap-add=SYS_NICE`运行。 | `0` |
|`CONTAINER_DEBUG`| 设置为`1`启用调试日志。 | `0` |
|`DISPLAY_WIDTH`| 应用程序窗口的宽度（像素）。 | `1920` |
|`DISPLAY_HEIGHT`| 应用程序窗口的高度（像素）。 | `1080` |
|`DARK_MODE`| 当设置为`1`时，为应用程序启用深色模式。 | `0` |
|`WEB_AUDIO`| 当设置为`1`时，启用音频支持，意味着应用程序产生的任何音频都通过浏览器播放。注意VNC客户端不支持音频。 | `0` |
|`WEB_AUTHENTICATION`| 当设置为`1`时，通过网络浏览器访问应用程序GUI时需要通过登录页面进行保护。只有提供有效凭据才允许访问。**注意**：此功能需要启用安全连接（`SECURE_CONNECTION`环境变量）。 | `0` |
|`WEB_AUTHENTICATION_USERNAME`| Web认证的可选用户名配置。这是为单个用户配置凭据的快速简便方法。要以更安全的方式配置凭据或添加更多用户，请参见[Web认证](#web-authentication)部分。 | （无值） |
|`WEB_AUTHENTICATION_PASSWORD`| Web认证的可选密码配置。这是为单个用户配置凭据的快速简便方法。要以更安全的方式配置凭据或添加更多用户，请参见[Web认证](#web-authentication)部分。 | （无值） |
|`SECURE_CONNECTION`| 当设置为`1`时，使用加密连接访问应用程序的GUI（通过网络浏览器或VNC客户端）。更多详情请参见[安全](#security)部分。 | `0` |
|`SECURE_CONNECTION_VNC_METHOD`| 执行安全VNC连接的方法。可能的值为`SSL`或`TLS`。更多详情请参见[安全](#security)部分。 | `SSL` |
|`SECURE_CONNECTION_CERTS_CHECK_INTERVAL`| 系统验证Web或VNC证书是否已更改的间隔时间（秒）。当检测到更改时，受影响的服务会自动重启。值为`0`时禁用检查。 | `60` |
|`VNC_PASSWORD`| 连接到应用程序GUI所需的密码。更多详情请参见[VNC密码](#vnc-password)部分。 | （无值） |

# 上游 docker-compose.yml（供参考，本 fork 用仓库里的 compose.yml + .env）
```
services:
  wechat:
    image: ricwang/docker-wechat:latest
    container_name: wechat_container
    volumes:
      - <THE PATH>/.xwechat:/root/.xwechat
      - <THE PATH>/xwechat_files:/root/xwechat_files
      - <THE PATH>/downloads:/root/downloads
      - /dev/snd:/dev/snd
    ports:
      - "5800:5800"
      - "5900:5900"
    hostname: wechat
    environment:
      - LANG=zh_CN.UTF-8
      - USER_ID=0
      - GROUP_ID=0
      - WEB_AUDIO=1
      - TZ=Asia/Shanghai
    privileged: true
```

# 上游 docker run（供参考）
```
docker run -d \
 --name wechat_container_demo \
 --hostname wechat \
 -v <THE PATH>/.xwechat:/root/.xwechat \
 -v <THE PATH>/xwechat_files:/root/xwechat_files \
 -v <THE PATH>/downloads:/root/downloads \
 -v /dev/snd:/dev/snd \
 -p 5800:5800 \
 -p 5900:5900 \
 -e LANG=zh_CN.UTF-8 \
 -e USER_ID=0 \
 -e GROUP_ID=0 \
 -e WEB_AUDIO=1 \
 -e TZ=Asia/Shanghai \
 --privileged \
 ricwang/docker-wechat:latest
```

# 演示：
https://b23.tv/ihPZQaa  
https://youtu.be/1zqcNArcZBA

# Stars 🌟
<picture>
  <source
    media="(prefers-color-scheme: dark)"
    srcset="
      https://api.star-history.com/svg?repos=RICwang/docker-wechat&type=Date&theme=dark
    "
  />
  <img
    alt="Star History Chart"
    src="https://api.star-history.com/svg?repos=RICwang/docker-wechat&type=Date"
  />
</picture>


---

# 本 fork 的改动（wetypex 分支）

在 [RICwang/docker-wechat](https://github.com/RICwang/docker-wechat) 基础上的定制：

## 新增

1. **WeTypeX 中文输入法（amd64）**
   - 构建时安装 `fcitx5-wetypex` deb（仓库 `packages/` 内附 3.0.3.697-3 amd64 适配层，MIT 许可；见 `packages/README.md`）；
   - arm64 构建自动回退到 Fcitx5 拼音；
   - WeTypeX 官方运行时不随镜像分发，容器首次启动经 `fcitx5-wetypex-setup` 从腾讯官方渠道下载，缓存到 `/config` 持久卷；
   - `Ctrl+Space` 切换热键禁用，WeTypeX 内部用 `Shift` 切中/英，避免双候选。

2. **1:1 清晰度适配（`/fit`）**
   - 不替换 jlesage 的 noVNC 页面，而是通过 `scripts/patch-novnc.py` 向 jlesage 的 `index.html` 注入插件，保留原有的 Web 认证、音频、文件管理、控制栏；
   - 注入的脚本按浏览器物理像素（`innerWidth × devicePixelRatio`）动态调用 `/fit` 调整 Xvnc 分辨率；
   - 顶部「分辨率 ▾」菜单可手动切换，自动收起；
   - `scripts/patch-novnc.py` 同时把 noVNC 1.7 的编码列表改成无损优先（ZRLE/Hextile/RRE/Zlib/Raw），禁用 Tight/JPEG/H.264；
   - 新增 `/etc/cont-init.d/11-wetypex-nginx.sh` 把 `/fit` `/resolution` `/im` `/clip*` `/paste*` 反代到容器内 `127.0.0.1:6090`。

3. **剪贴板桥**
   - 浏览器 `Ctrl+V` / `Ctrl+C` 自动同步文本和图片到远程 X CLIPBOARD（`/clip` `/paste`）；
   - `Ctrl+Shift+V` 粘贴纯文本（跳过图片和富文本）；
   - jlesage 自带的主机剪贴板同步（仅文本）与自建桥重叠，`compose.yml` 默认设置 `WEB_HOST_CLIPBOARD_SYNC=0`；如需使用基础镜像原生同步，可删除该环境变量并禁用本 fork 的客户端脚本。

4. **窗口看护**
   - 微信最小化自动恢复；清理 `WM_NORMAL_HINTS` 高度限制后最大化，铺满虚拟屏。

5. **运行配置与安全默认值**
   - `SECURE_CONNECTION=1` + `WEB_AUTHENTICATION=1` 默认开启（jlesage 的登录页认证，不是 HTTP Basic Auth）；
   - VNC 端口不对外发布；凭据经 `.env` 提供（见 `.env.example`）；
   - nginx 默认只允许 loopback、RFC1918 私网和 `fd00::/8` 来源；需要公网访问时显式设置 `WETY_ALLOW_PUBLIC=1`，并自行做好主机防火墙；
   - 登录后页面通过受认证保护的 `/vnc-password` 自动填入 VNC 密码并连接，和在原生方案中由 Caddy 自动带入 `password=` 的体验一致；自动填充失败约 5 秒后会弹 toast 提示手动输入；
   - 连接建立后自动把焦点交回远程画布，登录完即可直接打字；
   - 自签证书可通过 `https://<主机>:5800/ca.crt` 下载导入系统信任库，消除浏览器告警（等同于原生方案的 `/ca.crt`）；
   - 以 `USER_ID=0`、`GROUP_ID=0`、`HOME=/root` 运行，微信数据卷才能写入 `/root/.xwechat` 等位置（上游同样要求 `USER_ID=0`）；
   - 与上游一致设置 `privileged: true`，否则 WeChat/WeTypeX 的 bubblewrap 沙箱无法创建 user namespace，WeTypeX 会回退到拼音。

## 与上游的差异

| 项 | 上游 | 本分支 |
|---|---|---|
| 输入法 | 无集成 | WeTypeX + Fcitx5，含焦点/双候选修复 |
| 分辨率 | 固定 1920×1080 | 浏览器物理像素 1:1 自适应 + 手动菜单 |
| noVNC 页面 | 原版 jlesage 1.7 页面 | 注入 CSS/JS 插件（保留原有控制栏/音频/认证/文件管理），并补无损编码 |
| 剪贴板 | 依赖基础镜像 | 自建 `/clip` `/paste` 桥（文本+图片） |
| 安全默认 | 认证/HTTPS 需手动开 | login 认证 + HTTPS + 私网 ACL + 自动 VNC 密码（容器仍需 privileged 才能跑 WeTypeX） |
| 音频 | `WEB_AUDIO=1` | 同上游（已保留） |

## 使用

```bash
cp .env.example .env   # 填 VNC_PASSWORD / WEB_PASSWORD
mkdir -p config
docker compose up -d --build
# 浏览器打开 https://<主机>:5800/，在 jlesage 登录页输入 WEB_USER / WEB_PASSWORD；登录后会自动填入 VNC 密码并连接（失败时手动输入 .env 里的 VNC_PASSWORD）
```

> `packages/` 内已附 `fcitx5-wetypex_3.0.3.697-3_amd64.deb`（仅适配层，不含腾讯原版运行时）。arm64 或想换版本时，可删除它并改用 `--build-arg WETYPEX_DEB_URL=<deb URL>`，或用 `WETYPEX_DEB_SHA256` 覆盖校验值；没有可用 deb 时构建会自动回退到 Fcitx5 拼音，镜像仍可启动。
> 首次启动时 WeTypeX 运行时会从官方渠道下载（约 386 MB）到 `/config`；默认在后台下载，首次启动先使用 Fcitx5 拼音，下载完成后重启容器即可切到 WeTypeX。网络不可用时会保持拼音回退。首次启动时页面会显示提示；`GET /im` 也会返回 `runtime` 字段标识运行时是否就绪。

浏览器所在电脑请切到系统英文键盘（macOS ABC / Windows US），中文输入交给页面里的 WeTypeX。

## 中文输入（WeTypeX）用法

1. 浏览器所在电脑切到**英文键盘**（Windows US / macOS ABC / Linux keyboard-us）——本机中文输入法会与远程 WeTypeX 冲突出现双候选；
2. 点微信输入框，直接敲拼音，数字键选词；
3. **中/英切换按 `Shift`**（WeTypeX 内部处理）；`Ctrl+Space` 已禁用；候选词每页 9 个。

首次启动时运行时在后台下载，期间是 Fcitx5 拼音；日志出现 `input method profile: wetypex` 即已切换。

## CI 与镜像发布

`.github/workflows/docker-image.yml` 在 GitHub Actions 上运行：

- **触发**：`wetypex` 分支相关文件变更、每天定时检查微信新版本、手动触发；
- **产物**：多架构镜像（amd64 + arm64）发布到 GHCR：`ghcr.io/xiaren-zhuxin1/docker-wechat`（`latest` + 微信版本号 tag）；
- **微信版本跟踪**：解析官网最新 deb 版本，与已发布镜像对比，**版本变化才构建推送**；也可手动 `workflow_dispatch` 强制重建（含基础镜像）；
- **冒烟测试**：每次构建后在 amd64 与 arm64 上各起一个容器，验证 noVNC 注入（`__wxUI`/`wxResBox`）、`/fit` `/resolution` `/clip` 桥、输入法启动日志。

用 GHCR 镜像免本地构建：

```bash
docker pull ghcr.io/xiaren-zhuxin1/docker-wechat:wetypex
# compose.yml 中把 build 段注释掉、image 保持 xiaren-zhuxin1/docker-wechat:wetypex 或改成 GHCR 地址
```

## 已知风险与排查

- **首次启动与运行时下载**：WeTypeX 运行时约 386 MB，容器首次启动会在后台从腾讯官方渠道下载；首次启动先用 Fcitx5 拼音，下载完成后重启容器即可切到 WeTypeX。设置 `WETYPEX_WAIT_DOWNLOAD=1` 可让启动等待下载完成（网络慢时会延迟微信启动）。
- **登录二维码卡在转圈**：极少数情况下微信首次启动时登录会话建立失败，二维码区域一直转圈不渲染。本镜像自带 `wetypex-login-watchdog` 服务：登录窗（280×380）存在超过 3 分钟且未登录时，自动重启微信进程（s6 会立刻拉起新会话），1 小时内最多重启 3 次（`WETY_LOGIN_RESTART_MAX` / `WETY_LOGIN_RESTART_WINDOW` 可调），不影响已登录状态。
- **WeTypeX 沙箱权限**：`docker compose logs` 中出现 `bwrap: Creating new namespace failed: Operation not permitted`（或 `last-runtime-check.log` 里出现）时，说明容器缺少 user namespace 权限；请使用 `privileged: true`（本仓库 compose 默认已设置，上游亦如此）。仅 `seccomp:unconfined` 在部分内核/AppArmor 组合上还不够。日志出现 `[start-im] input method profile: wetypex` 才表示 WeTypeX 已启用；否则会回退到 `pinyin`。
- **剪贴板**：本 fork 默认关闭 jlesage 的原生文本剪贴板同步，改用 `/clip` `/paste` 桥；若桥不可用，可删除 `WEB_HOST_CLIPBOARD_SYNC=0` 并临时移除注入脚本中的 Ctrl+C/Ctrl+V 监听。
- **noVNC 版本**：注入脚本针对 jlesage `baseimage-gui:ubuntu-22.04-v4` 的 noVNC 1.7.0 页面测试；基础镜像升级后应重新检查 `patch-novnc.py` 的输出。

## 许可

- 上游代码遵循其原始 Apache-2.0；
- 本分支新增脚本同样以 Apache-2.0 发布（与上游 LICENSE 一致）；
- WeTypeX 为第三方开源项目（MIT），其腾讯官方运行时遵循上游许可，不入库不分发；
- 微信 Linux 客户端由构建时从官网下载，不在仓库内。
