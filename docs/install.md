# 用 AI 安装 Docklet

适用于 Linux x86-64 和 systemd。无需克隆代码、访问私有仓库或安装 Rust。Android 用户在[统一发布页](https://github.com/DDGRCF/docklet/releases/latest)下载同版本的主 APK。推理和投屏分包由应用按需导入。

## 复制给 AI 助手

> 请在当前 Linux 电脑安装 Docklet Bridge。阅读 https://github.com/DDGRCF/docklet/blob/main/docs/install.md ，从 DDGRCF/docklet 的正式 Release 下载 install.sh 并核对摘要。先运行 --check，核对操作系统、依赖、已有服务和安装路径。通过后按同一版本安装并验证服务。保留已有配置，不开放公网端口，不在对话中显示密钥、配对码和会话内容。告诉我版本、服务状态以及还需完成的配对步骤。

如果要部署中继，把上面的 Bridge 换成 Relay。同一台设备安装两项服务可以写“安装 Bridge 和 Relay”。安装 Relay 需要系统管理权限。用户在本机完成 sudo 验证，勿向 AI 发送密码。

## 下载和执行

以工作站普通用户运行。下面的命令固定同一版脚本和程序。按需把 `bridge` 换成 `relay` 或 `all`。可从[发布页](https://github.com/DDGRCF/docklet/releases)选择其他版本。

```bash
set -e
tag=v0.3.83
target=bridge
dir=$(mktemp -d /tmp/docklet-setup.XXXXXXXX)
cd "$dir"
base="https://github.com/DDGRCF/docklet/releases/download/$tag"
curl -q -fsSL "$base/install.sh" -o install.sh
curl -q -fsSL "$base/install.sh.sha256" -o install.sh.sha256
sha256sum -c install.sh.sha256
bash install.sh "$target" --version "$tag" --check
bash install.sh "$target" --version "$tag"
```

已有主仓代码可直接使用 `./install.sh bridge`、`./install.sh relay` 或 `./install.sh all`。不传版本时选最新正式版。脚本需要 Bash、curl、Python 3、coreutils、cmp、ldd 和 systemd。若提示库缺失，请根据错误安装系统对应的运行库。投屏版 Bridge 依赖 GLib、GStreamer、WebRTC，实际投屏还需要 PipeWire、桌面门户和媒体插件。旧发行版可能需要更新 glibc，请勿手工覆盖系统库。

## 安装后的检查

- Bridge 使用用户服务，登录后自启。执行 `systemctl --user is-active oms-v3-bridge`。默认配置在 `~/.config/sidekick-bridge/config.toml`，程序在 `~/.local/lib/oms-v3/sidekick-bridge`。有自定义 XDG_CONFIG_HOME 时使用该配置目录。首次安装工作区列表为空，按需配置 `workspaces`、`relay_url` 和本机 AI 工具。
- Relay 使用系统服务，开机自启。执行 `systemctl is-active oms-v3-relay`。配置在 `/etc/oms-v3/relay.toml`，程序在 `/usr/local/lib/oms-v3/sidekick-relay`。服务使用动态用户，数据保存在 `/var/lib/oms-v3-relay`。需要支持 LoadCredential 的 systemd。
- 默认仅监听本机 127.0.0.1 的 8080 端口，关闭开发登录。手机外网访问还需配置 HTTPS 反向代理、Relay 的 `public_url`、GitHub OAuth 与账号授权，然后设置 Bridge 的中继地址并配对设备。请在本机安全编辑凭据。配置完成后在任务空闲时重启对应服务。
- 本脚本用于首次安装，发现其他版本或异常服务会停止。若启动失败，保留安装文件供排查。两项服务按顺序安装，第二项失败时第一项可能仍在运行。不要删除已有配置、数据库或设备身份。
