# WeTypeX 适配层 deb

本目录附带经过校验的 WeTypeX 适配层包（仅适配层，不含腾讯原版运行时）：

```text
fcitx5-wetypex_3.0.3.697-3_amd64.deb
sha256 2370801d28f0b210265a4739873d8a7089f2f2e9499051a7cd078caf911bc03c
```

- 许可：适配层为 MIT（包内 `/usr/share/licenses/fcitx5-wetypex/` 含 LICENSE/NOTICE）；
- 腾讯原版运行时不在包内，容器首次启动时通过 `fcitx5-wetypex-setup --download --accept-upstream-license` 下载；
- 更新/替换：从 WeTypeX 上游获取新的 `.deb` 覆盖本文件，或构建时使用
  `WETYPEX_DEB_URL` / `WETYPEX_DEB_SHA256`。

## 安装逻辑

- `Dockerfile` 在 `packages/` 里找到匹配 `TARGETARCH` 的 deb 时安装 WeTypeX；
- 找不到时可用 `--build-arg WETYPEX_DEB_URL=<amd64 deb URL>`（可选配合
  `WETYPEX_DEB_SHA256`）让构建自动下载并校验；
- 都找不到时（例如 arm64 构建）自动回退到 Fcitx5 拼音；
- WeTypeX 官方运行时（腾讯组件）不随镜像分发，容器首次启动会执行
  `fcitx5-wetypex-setup --download --accept-upstream-license` 从官方下载。
