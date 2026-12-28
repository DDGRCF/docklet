#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash -n install.sh
if ./install.sh all --version '../bad' >/dev/null 2>&1; then exit 1; fi
[[ $(uname -sm) == 'Linux x86_64' && $EUID != 0 ]] || exit 0
t=$(mktemp -d /tmp/docklet-install-test.XXXXXXXX)
trap 'rm -rf -- "$t"' EXIT
export HOME="$t/home" XDG_CONFIG_HOME="$t/config" XDG_RUNTIME_DIR="$t/run" PATH="$t:$PATH" FIXTURE="$t"
mkdir -p "$HOME" "$XDG_CONFIG_HOME/sidekick-bridge" "$XDG_RUNTIME_DIR"
echo '# preserve' > "$XDG_CONFIG_HOME/sidekick-bridge/config.toml"
cat >"$t/curl" <<'SH'
#!/usr/bin/env bash
set -eu
while [[ $1 != -o ]]; do shift; done
case $2 in
  release.json)
    hash=$(sha256sum /bin/true)
    printf '{"draft":false,"tag_name":"v1.2.3","assets":[{"name":"sidekick-bridge-linux-x86_64","digest":"sha256:%s"}]}' "${hash%% *}" >"$2" ;;
  *.sha256) sha256sum /bin/true | sed "s|/bin/true|${2%.sha256}|" >"$2" ;;
  *) cp /bin/true "$2"; if [[ -n ${CORRUPT:-} ]]; then echo bad >>"$2"; fi ;;
esac
SH
cat >"$t/systemctl" <<'SH'
#!/usr/bin/env bash
set -eu
[[ $1 == --user ]]
case $2 in
  show) echo not-found ;;
  is-active) test -e "$FIXTURE/active" ;;
  enable) touch "$FIXTURE/active" ;;
  daemon-reload) : ;;
  *) exit 1 ;;
esac
SH
chmod +x "$t/curl" "$t/systemctl"
if CORRUPT=1 ./install.sh bridge >/dev/null 2>&1; then exit 1; fi
./install.sh bridge --check >/dev/null
[[ ! -e $t/active && ! -e $HOME/.local ]]
./install.sh bridge --version v1.2.3 >/dev/null
[[ -f $t/active && -x $HOME/.local/lib/oms-v3/sidekick-bridge ]]
grep -qx '# preserve' "$XDG_CONFIG_HOME/sidekick-bridge/config.toml"
grep -q 'bridge serve' "$XDG_CONFIG_HOME/systemd/user/oms-v3-bridge.service"
./install.sh bridge | grep '同版本已运行' >/dev/null
echo '安装脚本检查通过'
