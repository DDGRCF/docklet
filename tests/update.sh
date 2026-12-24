#!/usr/bin/env bash
# Hermetic: no systemd, Docker, SSH, ADB or Gradle services are invoked.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d /tmp/oms-update-test.XXXXXXXX)
trap 'rm -r -- "$tmp"' EXIT
export OMS_TEST_IMAGE=oms-rust-tests:local HOME="$tmp" XDG_RUNTIME_DIR="$tmp"
dir="$tmp/.local/lib/oms-v3"
mkdir -p "$dir"
exe="$dir/sidekick-bridge"
staged="$dir/.sidekick-bridge.AbcD1234"
source scripts/lib/switch-service

# Override only the external service checks. Use the actual rename, checksum and rollback code.
healthy() { [[ "$scenario" != unhealthy ]]; }
restart_checked() {
  cat "$exe" >>"$tmp/restarts"
  [[ "$scenario" != broken && ( "$scenario" != rollback || $(cat "$exe") == old ) ]]
}
for scenario in success unchanged rollback broken stale corrupt unhealthy; do
  printf old >"$exe"
  chmod 700 "$exe"
  printf new >"$staged"
  if [[ "$scenario" == unchanged ]]; then
    cp "$exe" "$staged"
    printf backup >"$exe.previous"
  fi
  : >"$tmp/restarts"
  old=$(sha256sum "$exe")
  new=$(sha256sum "$staged")
  case "$scenario" in
    stale) old=$new ;;
    corrupt) printf corrupted >"$staged" ;;
  esac
  # Do not call with "if" or "||": Bash would disable errexit inside the function.
  set +e
  (set -e; switch_service bridge "$staged" "${new%% *}" "${old%% *}")
  status=$?
  set -e
  [[ ! -e "$staged" ]]
  case "$scenario" in
    unchanged)
      [[ $status == 0 && ! -s "$tmp/restarts" && $(cat "$exe.previous") == backup ]] ;;
    success)
      [[ $status == 0 && $(cat "$exe") == new && $(cat "$exe.previous") == old ]]
      [[ $(cat "$tmp/restarts") == new ]] ;;
    rollback|broken)
      [[ $(cat "$exe") == old && $(cat "$tmp/restarts") == newold ]]
      if [[ "$scenario" == rollback ]]; then [[ $status == 1 ]]; else [[ $status == 2 ]]; fi ;;
    *) [[ $status != 0 && $(cat "$exe") == old && ! -s "$tmp/restarts" ]] ;;
  esac
done
for options in 'android --focused --skip-tests' 'relay --bridge-delay 1' 'bridge --build-only --bridge-delay 5' 'android --previous-apk old'; do
  # shellcheck disable=SC2086
  if scripts/update $options > /dev/null 2>&1; then exit 1; else [[ $? == 2 ]]; fi
done

# Test orchestration in a fixture. Reject all unexpected host operations.
mkdir -p "$tmp"/{bin,scripts/lib,android/scripts,server/deploy}
cp scripts/update "$tmp/scripts/"
cp scripts/lib/bridge-linux "$tmp/scripts/lib/"
cat >"$tmp/bin/record" <<'SH'
#!/usr/bin/env bash
set -eu
name=${0##*/}
echo "$name${*:+ $*}" >>"$HOME/actions"
case "$name" in
  make|docker|rig-model|check-boundaries|sync-proto.sh|test-release.sh|icons) ;;
  systemctl|systemd-run) [[ ${MOCK_BRIDGE:-0} == 1 ]] ;;
  android-build)
    if [[ ${FAIL_ANDROID:-0} == 1 ]]; then exit 27; fi
    mkdir -p app/build/outputs/apk/debug
    touch app/build/outputs/apk/debug/app-debug.apk ;;
  *) exit 99 ;;
esac
SH
chmod +x "$tmp/bin/record"
for name in make docker ssh scp systemctl systemd-run adb; do ln -s record "$tmp/bin/$name"; done
for path in scripts/rig-model scripts/check-boundaries scripts/icons scripts/lib/android-build server/deploy/test-release.sh android/scripts/sync-proto.sh; do
  ln -s "$tmp/bin/record" "$tmp/$path"
done
export PATH="$tmp/bin:$PATH"
"$tmp/scripts/update" all --build-only --focused --offline >/dev/null
cat >"$tmp/expected" <<'END'
check-boundaries
sync-proto.sh --check
rig-model --offline
docker image inspect oms-rust-tests:local
make verify
make lab-build
make docker-test
make release-build
test-release.sh
icons --check
android-build debug focused 1
END
diff -u "$tmp/expected" "$tmp/actions"
: >"$tmp/actions"
if FAIL_ANDROID=1 "$tmp/scripts/update" all --focused --offline >/dev/null; then exit 1; else [[ $? == 27 ]]; fi
diff -u "$tmp/expected" "$tmp/actions"
# 仅在临时目录模拟 Linux 延迟切换，验证不会触发 Relay 操作。
mkdir -p "$tmp/server/target/release"
printf candidate >"$tmp/server/target/release/sidekick-bridge"
model=bge-small-en-v1.5-5c38ec7c
assets="$tmp/server/crates/hindsight/assets"
mkdir -p "$assets/$model"
printf license >"$assets/LICENSE"
printf tokenizer >"$assets/$model/tokenizer.json"
printf weights >"$assets/$model/model.safetensors"
(cd "$assets/$model" && sha256sum tokenizer.json model.safetensors >../bge.sha256)
: >"$tmp/actions"
MOCK_BRIDGE=1 "$tmp/scripts/update" bridge --skip-tests --bridge-delay 5 >"$tmp/switch-output" 2>&1
grep -Fq "会终止当前托管的 Agent" "$tmp/switch-output"
grep -Fxq 'systemctl --user is-active --quiet oms-v3-bridge' "$tmp/actions"
grep -Eq '^systemd-run --user .*--on-active=5s .*switch-service bridge ' "$tmp/actions"
[[ $(cat "$exe") == old ]]
(cd "$dir/$model" && sha256sum -c --quiet "$assets/bge.sha256")
if grep -Eq '^(ssh|scp) ' "$tmp/actions"; then exit 1; fi
# 模型损坏必须在切换前被发现，不得重新下载或改动现有安装。
printf damaged >"$dir/$model/tokenizer.json"
: >"$tmp/actions"
if MOCK_BRIDGE=1 "$tmp/scripts/update" bridge --skip-tests --bridge-delay 5 >"$tmp/rejected" 2>&1; then exit 1; fi
if grep -q '^systemd-run ' "$tmp/actions"; then exit 1; fi
[[ $(cat "$exe") == old ]]
if grep -Eq '^(ssh|scp) ' "$tmp/actions"; then exit 1; fi
# 不支持的主机必须在构建或操作服务之前退出。
printf '#!/bin/sh\necho Darwin\n' > "$tmp/bin/uname"
chmod +x "$tmp/bin/uname"
: >"$tmp/actions"
mkdir "$tmp/macos"
printf '#!/bin/sh\necho mac-build >> "$HOME/actions"\n' > "$tmp/macos/build"
chmod +x "$tmp/macos/build"
"$tmp/scripts/update" bridge --build-only
[[ $(cat "$tmp/actions") == mac-build ]]
: >"$tmp/actions"
if "$tmp/scripts/update" bridge >"$tmp/platform" 2>&1; then exit 1; else [[ $? == 2 ]]; fi
for target in relay server all; do
  if "$tmp/scripts/update" "$target" --build-only >"$tmp/platform" 2>&1; then exit 1; else [[ $? == 2 ]]; fi
  grep -q Relay "$tmp/platform"
done
[[ ! -s "$tmp/actions" ]]
echo "Update checks passed"
