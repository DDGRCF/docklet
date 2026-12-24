# Docklet 更新与发布

在主仓库根目录执行。主仓库和 ios 使用 main 分支，server、android 使用 rust 分支。日常验证、构建和部署统一用 `./scripts/update`。生成签名包不会修改版本、创建标签或对外发布。Android 默认使用 `./scripts/pack` 发布到 GitHub，内部调用 `./scripts/release`。两者与 App 内更新 Agent CLI 的功能各自独立。

Relay 仅支持 Linux。当前 Linux 构建机仍联合验证两个 Rust 程序，只有请求的服务会被切换。Bridge 的 systemd 调度在 `scripts/lib/bridge-linux` 中。在 Apple Silicon Mac 上，`./scripts/update bridge --build-only` 使用已准备的 arm64 Bridge 构建菜单栏应用。尚未提供 macOS 自动部署。参见 [Mac 构建说明](../macos/README.md)。

## 先验证

没有部署授权时使用 `--build-only`。这个选项跳过 SSH、服务切换和 ADB，仅在本机运行构建及隔离验证。锁定当前仓库，遇到另一个正在运行的 update 即退出。下列命令按需要选一条。

```bash
./scripts/update server --build-only
./scripts/update android --build-only --release
./scripts/update android --build-only --release --focused --offline --previous-apk /path/to/previous.apk
./scripts/update all --build-only --release
bash tests/update.sh
```

- 入口先检查两端 proto 是否一致。任一构建或校验失败，后续部署阶段不会运行。临时空间使用 /tmp。后台任务应收集退出状态和日志。
- 构建开始时运行 `scripts/check-boundaries` 和协议一致性检查。前者按源码检查部分直接依赖，包括 Android 数据层导入界面层、会话控制器依赖 ViewModel、Rust 会话或存储调用驱动，以及业务查询单独调用 block_on。它不能代替编译和代码审查。
- `--focused` 只缩小 Android 测试范围。它从 scripts/lib/android-focused.txt 逐个读取仓库内测试，在临时目录组装测试源集，运行 :app:testDebugUnitTest。该模式用于定向回归，不能报告成全量通过。定向列表包括 MessageWriterTest、RuntimeRequestsTest。Room 的 DatabaseTest 在 core/store 中，需运行默认的 Gradle test。两种模式都保留构建自带的 lint。
- `--offline` 使用 Gradle 本地缓存和 ~/.m2/repository 中的 Robolectric 依赖。需要预先准备依赖。它不限制 SSH 和 ADB，需要隔离时同时加 `--build-only`。
- `--skip-tests` 明确跳过 Rust 验证、Docker 测试和 Gradle 测试。保留协议检查、编译、签名与服务健康检查。不能与 `--focused` 共用。
- `--previous-apk` 仅用于 Android 签名构建，传入旧正式包以核对证书一致和 versionCode 严格递增。
- `bash tests/update.sh` 使用临时目录和模拟服务检查替换及回滚，无需真实设备或服务器。

## 服务部署

每次部署前取得相应目标的授权。下列命令会实际切换服务。默认 Relay 主机为 jdserver，可用 `--host` 指定 SSH 别名。

| 入口 | 行为 |
|---|---|
| `./scripts/update bridge` | 更新本机用户服务 oms-v3-bridge |
| `./scripts/update bridge --bridge-delay 90` | 校验完成后延迟 90 秒切换，便于先把结果返回手机 |
| `./scripts/update relay` | 更新远端系统服务 oms-v3-relay |
| `./scripts/update server` | 共用一轮 Rust 构建与验证，依次切换 Relay、Bridge |
| `./scripts/update android` | 构建 Debug 并尝试通过 ADB 安装 |
| `./scripts/update all --release` | 先完成双端构建与验证，再依次切换 Relay、安装 APK、切换 Bridge |

Rust 通过 server/Makefile 串行执行 make verify、make lab-build、make docker-test、make release-build 和 deploy/test-release.sh。按 [Rust 构建约束](../server/docs/build.md) 限制资源。入口默认使用本地镜像 oms-rust-tests:local，可用 OMS_TEST_IMAGE 覆盖。首次准备镜像可用 `docker build -f server/deploy/Dockerfile.tests -t oms-rust-tests:local server/deploy`。

- 已安装的 Bridge 在 ~/.local/lib/oms-v3，Relay 在 /usr/local/lib/oms-v3。该流程用于更新已健康运行的服务。首次安装需要单独配置。
- 切换前检查候选文件 SHA-256 和当前进程。每个服务在安装目录加锁、保留 .previous 硬链接、原子替换。切换后检查服务状态和主进程对应的可执行文件，Bridge 另查 $XDG_RUNTIME_DIR/oms-v3/bridge.sock 的 status。稳定三秒后再次检查。失败恢复原文件并重启。回滚成功仍以失败结束，回滚失败需人工处理。各服务独立回滚，跨主机没有事务保证。
- 本机 Bridge 切换由独立 systemd 用户单元执行。通过校验与健康检查后，候选与当前程序 SHA-256 相同时跳过重启，保留原备份。程序有变化时会重启 Bridge，终止它托管的 Agent 进程。请先等任务结束，或仅执行 `--build-only`。历史记录能否恢复取决于各工具，未完成的任务不会自动继续。`--bridge-delay` 接受 1 至 3600 秒。定时成功只代表已安排。按输出的单元名运行 `journalctl --user -u <单元名>.service`，看到 switch OK 才能确认成功。期间若原文件已变更，会拒绝本次切换。

### Linux 用户服务的内存保护

在 `~/.config/systemd/user/oms-v3-bridge.service.d/50-docklet-oom.conf` 中可设置以下内容。

```ini
[Service]
OOMPolicy=continue
```

执行 `systemctl --user daemon-reload` 后，用 `systemctl --user show oms-v3-bridge.service -p OOMPolicy -p MainPID -p NRestarts` 核对策略和进程。保留原有 KillMode。单个子进程被系统因内存不足回收时，systemd 不会因此停止整组。此设置无法阻止内核继续回收进程，也无法保护服务重启时的任务。参见 [systemd.service](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html#OOMPolicy=)。

## Android 构建与安装

- scripts/lib/android-build 使用 Linux、systemd 用户管理器和 cgroup v2。可用内存至少 3 GiB。单 worker，Kotlin 在 Gradle 进程内编译，全量测试先单独编译 App 单测，退出编译进程后再运行 Gradle test，正式包依次独立运行 Kotlin 编译、发布 lint 分析、R8 压缩及最终组装。R8 阶段 JVM 仅使用一个逻辑处理器。各阶段失败即停止，避免多个阶段的 JVM 内存同时驻留。每阶段 MemoryHigh 2850M、MemoryMax 3000M、MemorySwapMax 0、CPUQuota 150%。优先使用 JAVA_HOME 或 Android Studio JBR。可选 UI 静态检查仅提供建议。
- 默认输出 android/app/build/outputs/apk/debug/app-debug.apk。加 `--release` 生成 release/app-release.apk，检查正式包名、arm64-v8a、非调试、v2/v3 签名和 zipalign，输出 SHA-256。架构及包名由 Gradle 控制。
- `--no-install` 只跳过 ADB，不能阻止服务器更新。默认选择首个在线设备，`--device` 可按机型或序列号筛选。ADB 安装失败时尝试把 APK 放到手机 Download 目录，不代表安装成功。Debug 包名带 .debug，正式包名为 dev.ddgrcf.sidekick。签名不一致时先核对来源，保留原应用数据。

### 正式签名与体积

- **签名配置读取顺序**（由 Gradle 解析，严禁提交凭据。只取一个来源，环境变量不完整时拒绝混用。相对路径以 android 为基准）：
  1. 环境变量：`SIDEKICK_KEYSTORE_PATH`、`SIDEKICK_KEYSTORE_PASSWORD`、`SIDEKICK_KEY_ALIAS`、`SIDEKICK_KEY_PASSWORD`（CI 推荐）
  2. 环境变量 `SIDEKICK_SIGNING_PROPS` 指定的 properties 文件
  3. 工程内被 `.gitignore` 忽略的 `android/keystore.properties`
  4. 本机持久化签名文件：`~/.config/sidekick-android/signing.properties` 与 `~/.config/sidekick-android/release.jks`（权限 `0600`）
- **首次初始化新签名库（若本机尚未创建）**：
  ```bash
  mkdir -p ~/.config/sidekick-android && chmod 700 ~/.config/sidekick-android
  keytool -genkeypair -keystore ~/.config/sidekick-android/release.jks -storetype PKCS12 \
    -keyalg RSA -keysize 2048 -validity 10000 -alias sidekick-release \
    -dname "CN=DDGRCF, OU=Docklet, O=Docklet, L=Local, ST=Local, C=CN"
  ```
  同时创建 `~/.config/sidekick-android/signing.properties`（`chmod 600`），写入 `storeFile`、`storePassword`、`keyAlias=sidekick-release`、`keyPassword`。**请妥善备份 `~/.config/sidekick-android/`**：一旦丢失签名证书，后续所有 Release 包都无法在同一包名下覆盖升级安装。
- **Release 体积裁剪与图标**：
  - Release 构建默认开启 **R8 代码裁剪（`isMinifyEnabled = true`）+ 资源压缩（`isShrinkResources = true`）**，规则维护在 `android/app/proguard-rules.pro`（保留 `kotlinx.serialization`、Wire Proto、Room 3、WorkManager）。
  - 仅打包真机 `arm64-v8a` ABI 与 `zh`/`en` 语言资源，并排除 `DebugProbesKt.bin`、多余证书与 BouncyCastle PQC 静态资源。
  - 项目标志源文件为 [assets/docklet.svg](../assets/docklet.svg)。修改后在主仓库执行 `./scripts/icons` 生成 Android 背景、前景、单色主题图标和通知图标，执行 `./scripts/icons --check` 核对。增加 `--ios` 会同时处理 iOS 图标与应用内标志，需要支持 librsvg 的 ImageMagick 7。启动和登录页复用自适应图标图层，终端入口使用 OmsMark.kt 内的小尺寸单色字形。
- **Debug 与 Release 行为差异**：
  - Release 构建 `BuildConfig.DEBUG = false`，会自动隐藏 Dev Login / Demo Preview 调试入口并禁用明文 HTTP（仅走 HTTPS `jdserver`）。
  - 若需临时指定版本号，可在 `android` 下配合 `-PversionCode=<int> -PversionName=<str>` 或修改 `android/app/build.gradle.kts` 中的默认版本。

---

## Git 提交与推送顺序

在对应的子模块中先提交改动和更新记录。获得推送授权后，按下表推送有改动的分支。主仓库最后推送，确保新检出的子模块提交在远端可用。

| 目录 | 分支 | 推送命令 |
| --- | --- | --- |
| server | rust | `git -C server push origin rust` |
| android | rust | `git -C android push origin rust` |
| ios | main | `git -C ios push origin main` |

在根目录更新 `CHANGELOG.md` 的 `## [Unreleased]`，提交对应子模块指针与文档。运行 `./scripts/check` 后执行 `git push origin main`。常规源码推送不会创建 Android 正式版。

## Android 正式发布

先提交 Android 子模块源码、更新 Android 和主仓库的更新记录。确认当前 Android 分支为 rust，远端分支没有本地缺少的提交，gh 已登录且有发布权限。

```bash
./scripts/pack --dry-run
./scripts/pack
./scripts/pack --local
```

`./scripts/pack` 默认运行全量测试并直接发布到 GitHub，递增补丁版本或将当前 RC 转为同号正式版。使用 `--dry-run` 只预览，使用 `--local` 按当前版本构建签名包，不推送、不安装。底层 `./scripts/release android` 仍默认预演。可传入更高的 X.Y.Z，或传入 --previous-apk 配合上一版正式 APK 检查签名和版本。--offline 只限制 Gradle 的依赖解析。授权发布后脚本自动完成以下步骤。

1. 递增 versionCode 和 versionName。运行测试、发布检查、R8 与正式签名构建。构建失败且版本文件没有被另外编辑时恢复原版本。
2. 检查主 APK 与视频分包的应用 ID、版本和签名一致，核对视频原生库和摘要。两个 APK 及其 SHA-256 文件位于 /tmp/sidekick-deploy/vX.Y.Z/。
3. 提交版本号并打标签，将 Android 的 rust 分支和标签原子推送到 DDGRCF/sidekick.android。不会推送主仓库或 Bridge，也不会替换工作站服务。
4. 创建 GitHub 草稿并上传四份资产，核对远端长度和摘要后才公开并设为最新版。已有正式版本不覆盖。若标签已推送且上传失败，保留原工作区和暂存文件，按下列方式重试同一个草稿，避免重复增加版本号。

```bash
tag=v0.3.27
scripts/lib/publish-android "$tag" "/tmp/sidekick-deploy/$tag" DDGRCF/sidekick.android
```

## 可选投屏组件

正式版将 WebRTC arm64 原生库放在 config.webrtc 分包 sidekick-video.apk 中。主 APK 不包含端侧推理库。正式主包和视频分包对原生库使用 DEFLATE 压缩，由系统在安装时解压。减小的是下载体积，设备需要额外的解压空间。签名后检查两个包的原生库压缩方式与分包摘要。

用户只安装主 APK。首次投屏时可下载或导入同版本视频分包，按系统提示确认。应用内更新会保留已安装的投屏组件。旧版已安装推理分包的设备如因缺少该资产无法自动升级，可手动安装新主包，按需重新安装投屏组件。
