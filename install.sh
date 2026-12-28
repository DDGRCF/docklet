#!/usr/bin/env bash
# Docklet Linux 首次安装。下载阶段只访问公开 Release，不读取 GitHub 凭据。
set -euo pipefail
umask 077
die() { echo "安装停止：$*" >&2; exit 1; }
usage() { echo '用法：./install.sh bridge|relay|all [--version vX.Y.Z] [--check]'; }
case ${1:-} in
  bridge|relay) kinds=("$1") ;;
  all) kinds=(bridge relay) ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; exit 2 ;;
esac
shift
version=latest
check=0
while (($#)); do
  case $1 in
    --version) version=${2:?请指定版本}; shift 2 ;;
    --check) check=1; shift ;;
    *) usage >&2; exit 2 ;;
  esac
done
[[ $version == latest || $version =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die '版本应为 vX.Y.Z'
[[ $(uname -sm) == 'Linux x86_64' ]] || die '当前支持 Linux x86-64'
for tool in curl python3 cmp sha256sum ldd systemctl install timeout; do
  command -v "$tool" >/dev/null || die "缺少 $tool"
done
tmp=$(mktemp -d /tmp/docklet-install.XXXXXXXX)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
fetch() {
  curl -q -fsSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 12 --max-time 180 -o "$2" "$1"
}
api=https://api.github.com/repos/DDGRCF/docklet/releases
if [[ $version == latest ]]; then fetch "$api/latest" release.json
else fetch "$api/tags/$version" release.json; fi
python3 - "$version" "${kinds[@]}" <<'PY'
import json,re,sys
r=json.load(open("release.json"))
tag=r["tag_name"]
if r["draft"] or not re.fullmatch(r"v\d+\.\d+\.\d+",tag) or sys.argv[1] not in ("latest",tag):
    sys.exit("版本信息不符")
assets={a["name"]:a.get("digest") for a in r["assets"]}
for kind in sys.argv[2:]:
    name=f"docklet-{kind}-linux-x86_64"
    digest=assets.get(name) or ""
    if not re.fullmatch("sha256:[0-9a-f]{64}",digest):
        sys.exit("缺少 GitHub 文件摘要 "+name)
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
  cmp "$file.expected" "$file.sha256" || die "$file 摘要文件不符"
  fetch "$base/$file" "$file"
  sha256sum -c "$file.expected"
  if ! LC_ALL=C ldd "./$file" >libs 2>&1 || grep -q 'not found' libs; then
    grep 'not found' libs >&2 || true
    die "$kind 运行库不兼容，请检查 glibc 和投屏依赖"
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
  if [[ $kind == bridge && $EUID == 0 ]]; then die 'Bridge 请用普通用户安装，勿用 sudo 启动整个脚本'; fi
  state=$("${ctl[@]}" show -p LoadState --value "$unit") || die "无法连接 $kind 的 systemd 管理器"
  if [[ $state != not-found || -e $exe || -L $exe || -e $dest || -L $dest ]]; then
    if [[ -f $exe ]] && cmp -s "$exe" "docklet-$kind-linux-x86_64" && "${ctl[@]}" is-active --quiet "$unit"; then
      echo "$kind 同版本已运行，保留现状"
      continue
    fi
    die "$kind 已存在或未正常运行，保留原安装，请单独检查或升级"
  fi
  if [[ $kind == relay ]]; then
    if (( EUID )); then command -v sudo >/dev/null || die 'Relay 需要 sudo'; fi
    python3 -c 'import socket; socket.socket().bind(("127.0.0.1",8080))' || die '本机端口 8080 不可用'
  fi
  pending+=("$kind")
done
if (( check )); then echo '检查通过，未安装或修改服务'; exit 0; fi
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
    if [[ ! -e $HOME/.local/bin/docklet && ! -L $HOME/.local/bin/docklet ]]; then
      cat >docklet <<'CLIENT'
#!/usr/bin/env bash
set -eu
binary="$HOME/.local/lib/docklet/docklet-bridge"
case ${1:-} in
  setup) exec "$binary" "$@" ;;
  *) exec "$binary" ctl --json "$@" ;;
esac
CLIENT
      install -m700 docklet "$HOME/.local/bin/docklet"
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
  (( healthy )) || die "请检查 $unit 和 $conf，安装文件已保留"
  echo "$kind 安装完成，服务运行中"
done
if [[ " ${pending[*]} " == *' bridge '* ]]; then
  echo '请用手机登录 Docklet。稍后配对可在自己的电脑终端运行 ~/.local/lib/docklet/docklet-bridge setup，勿向他人或 AI 发送二维码。'
  if [[ -t 0 && -t 1 && "${kinds[*]}" == bridge ]]; then
    read -r -p '现在扫码登录并配对？[Y/n] ' answer || answer=n
    case $answer in
      ''|y|Y) "$HOME/.local/lib/docklet/docklet-bridge" setup ;;
    esac
  fi
fi
if [[ " ${kinds[*]} " == *' relay '* ]]; then
  echo 'Relay 首次安装默认仅监听回环地址。自建中继需配置 HTTPS 和账号认证。'
fi
