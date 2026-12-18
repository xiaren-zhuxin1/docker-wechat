# WeTypeX 适配层 deb

本目录不跟踪 `.deb` 文件。构建镜像前请手动放入适配层包：

```bash
# 从已安装 WeTypeX 的机器获取（与 ~/.cache/fcitx5-wetypex/updates/ 下自动下载的一致）
cp ~/.cache/fcitx5-wetypex/updates/fcitx5-wetypex_*_amd64.deb packages/

# 校验（3.0.3.697-3 amd64）
sha256sum packages/fcitx5-wetypex_3.0.3.697-3_amd64.deb
# 2370801d28f0b210265a4739873d8a7089f2f2e9499051a7cd078caf911bc03c
```

- `Dockerfile` 在 `packages/` 里找到匹配 `TARGETARCH` 的 deb 时安装 WeTypeX；
- 找不到时可用 `--build-arg WETYPEX_DEB_URL=<amd64 deb URL>`（可选配合
  `WETYPEX_DEB_SHA256`）让构建自动下载并校验；
- 都找不到时（例如 arm64 构建）自动回退到 Fcitx5 拼音；
- WeTypeX 官方运行时（腾讯组件）不随镜像分发，容器首次启动会执行
  `fcitx5-wetypex-setup --download --accept-upstream-license` 从官方下载。
