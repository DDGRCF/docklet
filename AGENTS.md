# Docklet 开发约定

使用中文沟通。临时文件放在 /tmp 下，耗时验证放后台串行运行。不要采集真实对话、凭据或终端内容。

- 主仓库和 ios 使用 main，android 和 server 使用 rust。先在子仓库中提交，再更新主仓库指针。部署、推送和发布需要分别取得授权。
- 每项变更在相关仓库 CHANGELOG.md 顶部的 ## [Unreleased] 下用 ### Features、### Bug Fixes 或 ### Docs 记录一行，不改已发布记录。
- 改同步功能前阅读 docs/remote-sync-design.md、server/docs/design-v3.md、server/AGENTS.md、docs/remote-sync-android.md。服务端只用受限 Make 入口，遵循 server/docs/build.md。
- 编辑协议以 server/proto/sidekick/v1/remote.proto 为准，同步 android 和 ios 的副本。修改 Bridge 媒体行为时同步 skills/ 下对应的 SKILL.md。
- 运行 ./scripts/check 验证仓库集成。使用 ./scripts/update <server|bridge|relay|android|all> --build-only 验证构建。Android --focused 是定向回归，不等于全量测试。
- Android 预演用 ./scripts/pack --dry-run，签名本地构建用 ./scripts/pack --local。受托正式发布用 ./scripts/pack，它会递增版本、推送和发布。禁止跳过版本递增直接打标签。
- 仅在获得对应部署授权后运行不带 --build-only 的 update。延迟切换 Bridge 需要核对 systemd 日志才能确认成功。详见 docs/update-workflow.md。
- 调整标志编辑 assets/docklet.svg，使用 ./scripts/icons --ios 同步两端，勿手工修改生成文件。
