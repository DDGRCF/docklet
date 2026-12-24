#!/usr/bin/env bash
# 以隔离的假 Bridge 核对开发入口、软链接和用户级安装，不能把 stop 透传到顶层。
set -euo pipefail
cd "$(dirname "$0")/.."
unset DOCKLET_BRIDGE_BIN
tmp=$(mktemp -d /tmp/docklet-cli-test.XXXXXXXX)
trap 'rm -r -- "$tmp"' EXIT
mkdir -p "$tmp"/{bin,lib/oms-v3,repo/scripts,repo/server/target/debug}
cp scripts/docklet "$tmp/bin/"
cp scripts/docklet "$tmp/repo/scripts/"
ln -s "$tmp/repo/scripts/docklet" "$tmp/linked"
cat >"$tmp/lib/oms-v3/sidekick-bridge" <<'MOCK'
#!/usr/bin/env bash
set -eu
[[ $# == 5 && $1 == ctl && $2 == --json && $3 == stop && $4 == --id && $5 == "test session" ]]
printf '%s\n' '{"ok":true}'
MOCK
chmod +x "$tmp/lib/oms-v3/sidekick-bridge"
cp "$tmp/lib/oms-v3/sidekick-bridge" "$tmp/repo/server/target/debug/"
for cli in "$tmp/bin/docklet" "$tmp/linked"; do
  [[ "$("$cli" stop --id "test session")" == '{"ok":true}' ]]
done
echo "Docklet CLI checks passed"
