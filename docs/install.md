# 用 AI 安装 Docklet

适用于 Linux x86-64 和 systemd。无需克隆代码、访问私有仓库或安装 Rust。Android 用户在[统一发布页](https://github.com/DDGRCF/docklet/releases/latest)下载同版本的主 APK。推理和投屏分包由应用按需导入。

> 本文按当前源码编写。安装脚本与命令行根据系统语言显示中文或英文，可以指定 `--lang zh` 或 `--lang en`。请核对所下载版本的命令帮助。

## 复制给 AI 助手

> 请在当前 Linux 电脑安装 Docklet Bridge。阅读 https://github.com/DDGRCF/docklet/blob/main/docs/install.md ，从 DDGRCF/docklet 的正式 Release 下载 install.sh 并核对摘要。先运行 --check，核对操作系统、依赖、已有服务和安装路径。通过后按同一版本安装并验证服务。安装时将标准输入设为 /dev/null，留给我在本机终端运行 setup。保留已有配置，不开放公网端口，不在对话中显示密钥、配对码和会话内容。告诉我版本、服务状态以及还需完成的配对步骤。

如果要部署中继，把上面的 Bridge 换成 Relay。同一台设备安装两项服务可以写“安装 Bridge 和 Relay”。安装 Relay 需要系统管理权限。用户在本机完成 sudo 验证，勿向 AI 发送密码。

## 下载和执行

以工作站普通用户运行。下面的命令固定同一版脚本和程序。按需把 `bridge` 换成 `relay` 或 `all`。可从[发布页](https://github.com/DDGRCF/docklet/releases)选择其他版本。

```bash
set -e
tag=$(curl -q -fsSL https://api.github.com/repos/DDGRCF/docklet/releases/latest |
  python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"])')
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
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

## 在手机上完成配对

1. 新版脚本单独安装 Bridge 时会询问是否立即扫码。回车继续，输入 `n` 可稍后配对。仅检查、非交互安装或同时安装两项服务时不会自动展示二维码。
2. 在自己的终端运行 `~/.local/bin/docklet setup`。如果安装时已经显示二维码，直接进入下一步。脚本会保留已有同名命令，遇到冲突请用 `~/.local/lib/docklet/docklet-bridge setup`。
3. 用已登录的 Android 在「扫码添加电脑」扫描。第一次登录电脑前，确认工作站名、核对码和指纹与电脑一致。配对成功后可关闭终端。下次打开 App 直接进入「已配对电脑」。
4. 扫码过期或授权后未连上，重新运行 `setup` 并扫描新码。已登记的电脑会沿用原身份。窗口过小时按提示放大终端或缩小字号。界面会重新排版，扫码时限不变。追加手机使用 `docklet device pair`。

首次登记默认使用正式版手机的中继。也可以在电脑上指定 `docklet setup --relay https://relay.example.org --name 我的电脑`，手机需已登录同一中继。自建中继需要可信 HTTPS 证书、WebSocket 转发和账号认证。首次扫码需要相机权限，8 位核对码只能用于核对。

## 安装后的检查

新版改用 Docklet 服务名和独立的数据目录。安装脚本只检查当前名称，不接管其他服务。已有部署请先核对运行中的服务、端口和数据目录，避免同时启动两套服务。

- Bridge 使用用户服务，登录后自启。执行 `systemctl --user is-active docklet-bridge`。默认配置在 `~/.config/docklet-bridge/config.toml`，程序在 `~/.local/lib/docklet/docklet-bridge`。有自定义 XDG_CONFIG_HOME 时使用该配置目录。首次安装工作区列表为空，按需配置 `workspaces` 和本机 AI 工具。
- Relay 使用系统服务，开机自启。执行 `systemctl is-active docklet-relay`。配置在 `/etc/docklet/relay.toml`，程序在 `/usr/local/lib/docklet/docklet-relay`。服务使用动态用户，数据保存在 `/var/lib/docklet-relay`。需要支持 LoadCredential 的 systemd。
- Relay 默认仅监听 127.0.0.1 的 8080 端口，关闭开发登录。新版 Bridge 用户服务带 `serve --relay-dir auto`，首次配对前只提供本机控制。设备身份和凭据保存在 `${XDG_DATA_HOME:-$HOME/.local/share}/docklet-bridge/link`。切勿分享此目录。
- 本脚本用于首次安装，发现其他版本或异常服务会停止。若启动失败，保留安装文件供排查。两项服务按顺序安装，第二项失败时第一项可能仍在运行。不要删除已有配置、数据库或设备身份。


### 服务没有启动怎么办

| 现象 | 下一步 |
| --- | --- |
| Bridge 显示 `inactive` | 在安装时的用户会话里运行 `systemctl --user start docklet-bridge` |
| Relay 显示 `inactive` | 在中继主机运行 `sudo systemctl start docklet-relay`，检查 8080 端口是否已被占用 |
| 服务显示 `failed` | 在本机查看下方对应日志，检查动态库、配置文件和权限。不要直接分享原始日志 |
| Bridge 在运行，手机看不到电脑 | 用 `docklet doctor` 和 `docklet status` 分别检查服务、中继和已配对设备。确认用户服务以 `serve --relay-dir auto` 启动 |
| 命令提示设备授权已失效 | 等任务结束后停止用户服务，妥善备份并移走上述 `link` 目录，启动服务后重新扫码。保留旧目录，其他手机也需重新配对 |

```bash
journalctl --user -u docklet-bridge -n 30 --no-pager
sudo journalctl -u docklet-relay -n 30 --no-pager
```

修改配置后，等正在运行的任务结束再重启。重启 Bridge 会中断它托管的 Agent。

```bash
systemctl --user restart docklet-bridge
sudo systemctl restart docklet-relay
```
