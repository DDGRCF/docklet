#!/usr/bin/env bash
# Docklet Linux 首次安装。下载阶段只访问公开 Release，不读取 GitHub 凭据。
set -euo pipefail
umask 077
locale=${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}
case ${locale,,} in zh|zh[-_.@]*) lang=zh ;; *) lang=en ;; esac
say() {
  if [[ $lang == zh ]]; then printf '%s\n' "$1"
  else printf '%s\n' "$2"; fi
}
die() { say "安装停止，$1" "Installation stopped. $2" >&2; exit 1; }
usage() {
  say '用法  ./install.sh bridge|relay|all [--version vX.Y.Z] [--check] [--lang zh|en]' \
      'Usage  ./install.sh bridge|relay|all [--version vX.Y.Z] [--check] [--lang zh|en]'
  say '  --check    只验证下载、依赖和服务状态' \
      '  --check    Verify downloads, dependencies and services without installing.'
  say '  --lang     指定安装和配对语言，默认使用系统语言' \
      '  --lang     Select the installer and pairing language. Defaults to the system locale.'
}
bad_args() { usage >&2; exit 2; }
version=latest
target=
check=0
help=0
explicit_lang=0
while (($#)); do
  case $1 in
    bridge|relay|all) [[ -z $target ]] || bad_args; target=$1; shift ;;
    --version) (( $# >= 2 )) || bad_args; version=$2; shift 2 ;;
    --lang|--lang=*)
      (( !explicit_lang )) || bad_args
      if [[ $1 == --lang ]]; then (( $# >= 2 )) || bad_args; value=$2; shift 2
      else value=${1#*=}; shift; fi
      [[ $value == zh || $value == en ]] || bad_args
      lang=$value
      explicit_lang=1 ;;
    --check) check=1; shift ;;
    -h|--help) help=1; shift ;;
    *) bad_args ;;
  esac
done
if (( help )); then usage; exit 0; fi
case $target in
  bridge|relay) kinds=("$target") ;;
  all) kinds=(bridge relay) ;;
  *) bad_args ;;
esac
[[ $version == latest || $version =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die '版本应为 vX.Y.Z' 'Expected a version like vX.Y.Z.'
[[ $(uname -sm) == 'Linux x86_64' ]] || die '当前支持 Linux x86-64' 'Linux x86-64 is required.'
for tool in curl python3 cmp sha256sum ldd systemctl install timeout ln; do
  command -v "$tool" >/dev/null || die "缺少 $tool" "Missing $tool."
done
tmp=$(mktemp -d /tmp/docklet-install.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
fetch() {
  curl -q -fsSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 12 --max-time 180 -o "$2" "$1" ||
    die "下载 $2 失败" "Could not download $2."
}
api=https://api.github.com/repos/DDGRCF/docklet/releases
if [[ $version == latest ]]; then fetch "$api/latest" release.json
else fetch "$api/tags/$version" release.json; fi
python3 - "$lang" "$version" "${kinds[@]}" <<'PY'
import json,re,sys
zh = sys.argv[1] == "zh"
try:
    r=json.load(open("release.json"))
    tag=r["tag_name"]
    assets={a["name"]:a.get("digest") for a in r["assets"]}
    if r["draft"] or not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+",tag) or sys.argv[2] not in ("latest",tag):
        raise ValueError()
except (KeyError, TypeError, ValueError, AttributeError):
    sys.exit("版本信息不符" if zh else "Invalid or mismatched release metadata.")
for kind in sys.argv[3:]:
    name=f"docklet-{kind}-linux-x86_64"
    digest=assets.get(name) or ""
    if not isinstance(digest,str) or not re.fullmatch("sha256:[0-9a-f]{64}",digest):
        sys.exit(("缺少 GitHub 文件摘要 " if zh else "Missing GitHub digest for ")+name)
    with open(name+".expected","w") as f:
        print(digest[7:]+"  "+name,file=f)
with open("version","w") as f:
    print(tag,file=f)
PY
version=$(<version)
base=https://github.com/DDGRCF/docklet/releases/download/$version
echo "Docklet $version"
for kind in "${kinds[@]}"; do
  file=docklet-$kind-linux-x86_64
  fetch "$base/$file.sha256" "$file.sha256"
  cmp -s "$file.expected" "$file.sha256" || die "$file 摘要文件不符" "Digest file mismatch for $file."
  fetch "$base/$file" "$file"
  sha256sum --status -c "$file.expected" || die "$file 校验失败" "Checksum mismatch for $file."
  say "  已校验  $file" "  Verified  $file"
  if ! LC_ALL=C ldd "./$file" >libs 2>&1 || grep -q 'not found' libs; then
    grep 'not found' libs >&2 || true
    die "$kind 运行库不兼容，请检查 glibc 和投屏依赖" "$kind needs compatible glibc and desktop preview libraries."
  fi
done
cat >docklet-bridge.service <<'UNIT'
[Unit]
Description=Docklet Bridge
[Service]
Type=exec
RuntimeDirectory=docklet
RuntimeDirectoryMode=0700
UMask=0077
Environment="PATH=%h/.local/bin:%h/.cargo/bin:/usr/local/bin:/usr/bin:/bin"
ExecStart=%h/.local/lib/docklet/docklet-bridge serve --relay-dir auto --config %E/docklet-bridge/config.toml --socket %t/docklet/bridge.sock
Restart=on-failure
RestartSec=5
[Install]
WantedBy=default.target
UNIT
cat >docklet-relay.service <<'UNIT'
[Unit]
Description=Docklet Relay
After=network.target
[Service]
Type=exec
DynamicUser=yes
StateDirectory=docklet-relay
StateDirectoryMode=0700
WorkingDirectory=/var/lib/docklet-relay
LoadCredential=relay.toml:/etc/docklet/relay.toml
ExecStart=/usr/local/lib/docklet/docklet-relay --config %d/relay.toml
UMask=0077
NoNewPrivileges=yes
PrivateTmp=yes
Restart=on-failure
RestartSec=5
[Install]
WantedBy=multi-user.target
UNIT
printf '%s\n' 'workspaces = []' >bridge.toml
printf '%s\n' 'listen = "127.0.0.1:8080"' 'public_url = "http://127.0.0.1:8080"' 'dev_login = false' >relay.toml
paths() {
  unit=docklet-$1.service
  admin=()
  ctl=(systemctl)
  if [[ $1 == bridge ]]; then
    config=${XDG_CONFIG_HOME:-$HOME/.config}
    exe=$HOME/.local/lib/docklet/docklet-bridge
    conf=$config/docklet-bridge/config.toml
    dest=$config/systemd/user/$unit
    ctl+=(--user)
    mode=700
  else
    exe=/usr/local/lib/docklet/docklet-relay
    conf=/etc/docklet/relay.toml
    dest=/etc/systemd/system/$unit
    mode=755
    if (( EUID )); then admin=(sudo); fi
  fi
}
pending=()
for kind in "${kinds[@]}"; do
  paths "$kind"
  echo "$kind → $exe ($conf)"
  if [[ $kind == bridge && $EUID == 0 ]]; then die 'Bridge 请用普通用户安装，勿用 sudo 启动整个脚本' 'Run the Bridge installer as a regular user. Do not run the whole script with sudo.'; fi
  state=$("${ctl[@]}" show -p LoadState --value "$unit") || die "无法连接 $kind 的 systemd 管理器" "Cannot connect to the systemd manager for $kind."
  if [[ $state != not-found || -e $exe || -L $exe || -e $dest || -L $dest ]]; then
    if [[ -f $exe ]] && cmp -s "$exe" "docklet-$kind-linux-x86_64" && "${ctl[@]}" is-active --quiet "$unit"; then
      say "$kind 同版本已运行，保留现状" "$kind is already running this version. Nothing changed."
      continue
    fi
    die "$kind 已存在或未正常运行，保留原安装，请单独检查或升级" "$kind already exists or is not running. Check or upgrade the existing installation separately."
  fi
  if [[ $kind == relay ]]; then
    if (( EUID )); then command -v sudo >/dev/null || die 'Relay 需要 sudo' 'Relay requires sudo.'; fi
    python3 -c 'import socket; socket.socket().bind(("127.0.0.1",8080))' || die '本机端口 8080 不可用' 'Local port 8080 is unavailable.'
  fi
  pending+=("$kind")
done
if (( check )); then say '检查通过，未安装或修改服务' 'Checks passed. Services unchanged.'; exit 0; fi
if [[ " ${pending[*]} " == *' relay '* ]] && (( EUID )); then sudo -v; fi
for kind in "${pending[@]}"; do
  paths "$kind"
  if [[ $kind == relay ]]; then
    "${admin[@]}" mkdir -p -m755 "${exe%/*}" "${dest%/*}" "${conf%/*}"
  else
    mkdir -p "${exe%/*}" "${dest%/*}" "${conf%/*}"
  fi
  if ! "${admin[@]}" test -e "$conf" && ! "${admin[@]}" test -L "$conf"; then
    "${admin[@]}" install -m600 "$kind.toml" "$conf"
  fi
  "${admin[@]}" install -m"$mode" "docklet-$kind-linux-x86_64" "$exe"
  if [[ $kind == bridge ]]; then
    mkdir -p "$HOME/.local/bin"
    # 不覆盖已有命令、失效链接或目录，创建时也不跟随同名目标。
    cli=$HOME/.local/bin/docklet
    if [[ -e "$cli" || -L "$cli" ]]; then
      say "已保留 $cli，请使用 $exe" "Existing $cli kept. Use $exe."
    else
      ln -sT -- "$exe" "$cli" ||
        die "无法创建 $cli，请检查同名文件" "Cannot create $cli. Check for a naming conflict."
    fi
  fi
  "${admin[@]}" install -m644 "$unit" "$dest"
  "${admin[@]}" "${ctl[@]}" daemon-reload
  "${admin[@]}" "${ctl[@]}" enable --now "$unit"
  healthy=0
  for attempt in {1..15}; do
    if "${ctl[@]}" is-active --quiet "$unit"; then
      if [[ $kind == bridge ]]; then
        if timeout 3 "$exe" status --socket "${XDG_RUNTIME_DIR:?}/docklet/bridge.sock" >/dev/null; then healthy=1; break; fi
      else
        sleep 2
        if "${ctl[@]}" is-active --quiet "$unit"; then healthy=1; break; fi
      fi
    fi
    sleep 1
  done
  (( healthy )) || die "请检查 $unit 和 $conf，安装文件已保留" "Check $unit and $conf. The installed files were kept."
  say "$kind 安装完成，服务运行中" "$kind installed and running."
done
if [[ " ${pending[*]} " == *' bridge '* ]]; then
  say '请在手机登录 Docklet。稍后配对可在本机终端运行以下命令。请勿向他人或 AI 发送二维码。' \
      'Sign in to Docklet on your phone. To pair later, run this command in a local terminal. Keep the QR code private.'
  echo '  ~/.local/lib/docklet/docklet-bridge setup'
  if [[ -t 0 && -t 1 && "${kinds[*]}" == bridge ]]; then
    prompt=$(say '现在扫码登录并配对？' 'Scan the QR code to pair now?')
    read -r -p "$prompt [Y/n] " answer || answer=n
    case $answer in
      ''|y|Y) "$HOME/.local/lib/docklet/docklet-bridge" setup --lang "$lang" ;;
    esac
  fi
fi
if [[ " ${kinds[*]} " == *' relay '* ]]; then
  say 'Relay 首次安装默认仅监听回环地址。自建中继需配置 HTTPS 和账号认证。' \
      'Relay listens on loopback by default. Configure HTTPS and authentication for a self-hosted relay.'
fi
