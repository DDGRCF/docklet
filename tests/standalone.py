"""用隔离的本地 socket 和模拟 Pi 验证独立运行与重启恢复。"""
import json
import os
from pathlib import Path
import select
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
BRIDGE = Path(os.environ.get("DOCKLET_BRIDGE_BIN", ROOT / "server/target/debug/sidekick-bridge")).resolve()


def rpc(endpoint, cmd, **fields):
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(15)
        client.connect(str(endpoint))
        client.sendall(json.dumps(dict(cmd=cmd, **fields)).encode() + b"\n")
        with client.makefile("rb") as stream:
            response = json.loads(stream.readline(65536))
        assert response["ok"], (cmd, response.get("code"))
        return response


def check_ui(endpoint, work, sid, command, cli, env):
    # Exercise the actual Skill example and the same components as Android.
    example = (ROOT / "server/tests/data/a2ui.json").read_text()
    assert example == (ROOT / "android/app/src/test/resources/a2ui.json").read_text()
    skill = (ROOT / "skills/docklet-bridge/SKILL.md").read_text()
    snippet = skill.split("docklet ui --stdin --wait <<'JSON'\n", 1)[1].split("\nJSON", 1)[0]
    assert command("status")["status"]["a2ui_v091"]
    target = ["--id", sid, "--conv", "mock-pi"]
    command("ui", "--id", sid, "--stdin", stdin=example, ok=False)
    command("ui", "--id", sid, "--conv", "stale", "--stdin", stdin=example, ok=False)
    bound = json.loads((work.parent / "ui-env").read_text())
    assert bound["DOCKLET_UI_SESSION"] == sid and bound["DOCKLET_UI_SOCKET"] == str(endpoint)
    for binding in ({"DOCKLET_UI_SESSION": sid}, {**bound, "DOCKLET_UI_BINDING": "stale"}):
        failed = subprocess.run([cli, "ui", "--stdin", "--socket", endpoint], input=example,
                                env={**env, **binding}, text=True, capture_output=True, timeout=10)
        assert failed.returncode == 1 and json.loads(failed.stdout)["ok"] is False
    assert not any(s["tool"] == "docklet-ui" for s in command("sessions")["sessions"])
    launched = subprocess.run([cli, "ui", "--stdin"], input=example, env={**env, **bound},
                              text=True, capture_output=True, timeout=10, check=True)
    ui = json.loads(launched.stdout)["ui"]
    assert "sessionId" not in ui
    key = {"ticket": ui["ticket"], "revision": ui["revision"]}
    old = command("requests", *target)["requests"][0]
    assert old["tool_name"] == "docklet.a2ui" and key["ticket"] not in old["detail"]
    doc = json.loads(example)
    doc["components"][1]["text"] = "更新测试计划"
    replacement = json.dumps(dict(doc, op="update", **key))
    assert command("ui", *target, "--stdin", stdin=replacement)["ui"]["revision"] == 2
    command("ui", *target, "--stdin", stdin=replacement, ok=False)
    command("respond", *target, "--stdin", stdin=json.dumps(dict(kind="cancel", request_id=old["request_id"])), ok=False)
    latest, = command("requests", *target)["requests"]
    assert latest["title"] == "更新测试计划"
    answer = json.dumps(dict(kind="answers", request_id=latest["request_id"], items=[
        dict(question_id="scope", selected_values=["chat", "files"]),
        dict(question_id="branch", custom_text="main"),
        dict(question_id="_action", selected_values=["save"]),
    ]))
    command("respond", *target, "--stdin", stdin=answer)
    command("respond", *target, "--stdin", stdin=answer, ok=False)
    key["revision"] = 2
    response = command("ui", *target, "--stdin", stdin=json.dumps(dict(op="poll", **key)))["ui"]
    assert response["event"]["action"]["name"] == "draft"
    assert response["event"]["action"]["context"] == {"scope": ["chat", "files"], "branch": "main"}
    command("ui", *target, "--stdin", stdin=json.dumps(dict(op="close", **key)))
    assert not command("requests", *target)["requests"]

    # A cancelled form must never turn into a message or an action.
    opened = command("call", stdin=json.dumps(dict(cmd="ui", ui=json.loads(snippet))))["ui"]
    session = command("session", "--id", opened["sessionId"])["session"]
    independent = ["--id", session["id"], "--conv", session["conversation"]["id"]]
    q, = command("requests", *independent)["requests"]
    command("respond", *independent, "--stdin", stdin=json.dumps(dict(kind="cancel", request_id=q["request_id"])))
    poll = dict(op="poll", ticket=opened["ticket"], revision=opened["revision"])
    cancelled = command("call", stdin=json.dumps(dict(cmd="ui", ui=poll, wait=True)))["ui"]
    assert cancelled["state"] == "cancelled" and cancelled["event"] is None and "ticket" not in cancelled
    command("session", "--id", opened["sessionId"], ok=False)

    # No caller may exhaust the Bridge's session pool with temporary forms.
    batch = [command("ui", "--stdin", stdin=snippet)["ui"] for _ in range(4)]
    assert len({u["sessionId"] for u in batch}) == 4
    command("ui", "--stdin", stdin=snippet, ok=False)
    for u in batch:
        close = dict(op="close", ticket=u["ticket"], revision=u["revision"])
        command("ui", "--stdin", stdin=json.dumps(close))
    assert not any(s["tool"] == "docklet-ui" for s in command("sessions")["sessions"])
    short = dict(json.loads(snippet), timeoutMs=1000)
    command("ui", "--stdin", "--wait", stdin=json.dumps(short), ok=False)
    assert not any(s["tool"] == "docklet-ui" for s in command("sessions")["sessions"])

    # A CLI started entirely outside the managed process must not target mock-pi.
    with subprocess.Popen([cli, "ui", "--stdin", "--wait", "--socket", endpoint], env=env,
                          text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE) as waiter:
        try:
            waiter.stdin.write(snippet)
            waiter.stdin.close()
            until = time.monotonic() + 5
            while True:
                candidates = [s for s in command("sessions")["sessions"] if s["tool"] == "docklet-ui"]
                if candidates:
                    break
                assert waiter.poll() is None and time.monotonic() < until
            standalone, = candidates
            assert standalone["id"] != sid and standalone["title"].endswith("测试计划")
            independent = ["--id", standalone["id"], "--conv", standalone["conversation"]["id"]]
            q, = command("requests", *independent)["requests"]
            assert not command("requests", *target)["requests"]
            command("respond", *independent, "--stdin", stdin=json.dumps(dict(kind="answers", request_id=q["request_id"], items=[
                dict(question_id="scope", selected_values=["chat"]),
                dict(question_id="_action", selected_values=["send"]),
            ])))
            assert waiter.wait(timeout=5) == 0
            result = json.loads(waiter.stdout.read())["ui"]
            assert "ticket" not in result and result["event"]["action"]["context"] == {"scope": ["chat"]}
            assert not any(s["id"] == standalone["id"] for s in command("sessions")["sessions"])
        finally:
            if waiter.poll() is None:
                waiter.kill()


def check_cli(endpoint, work, sid):
    cli = ROOT / "scripts/docklet"
    env = {"PATH": "/usr/bin:/bin", "DOCKLET_BRIDGE_BIN": str(BRIDGE)}
    target = ["--id", sid, "--conv", "mock-pi"]

    def command(*args, stdin="", ok=True):
        result = subprocess.run(
            [cli, *args, "--socket", endpoint], input=stdin, text=True,
            capture_output=True, env=env, timeout=10, check=False,
        )
        assert result.returncode == (0 if ok else 1), (args[0], result.returncode)
        data = json.loads(result.stdout)
        assert data["ok"] is ok
        return data

    check_ui(endpoint, work, sid, command, cli, env)
    assert command("status")["status"]["local_api"] == 1
    assert command("tools")["tools"][0]["installed"]
    assert command("workspaces")["workspaces"][0]["cwd"] == str(work)
    (work / "sample.txt").write_text("sample")
    files = command("files", "--cwd", work, "--query", "sample")["files"]
    assert files["entries"][0]["rel_path"] == "sample.txt"
    command("files", "--cwd", work.parent, ok=False)
    assert command("call", stdin='{"cmd":"sessions","tool":"pi"}')["sessions"][0]["id"] == sid
    command("call", stdin='{"cmd":"stop"}', ok=False)
    assert command("session", "--id", sid)["session"]["id"] == sid
    assert command("commands", *target)["commands"] == []
    assert command("requests", *target)["requests"] == []
    command("interrupt", "--id", sid, "--conv", "stale", ok=False)
    source = work.parent / "sample 数据.bin"
    source.write_bytes(bytes(range(256)) * 2049)
    command("upload", "--id", sid, "--conv", "stale", "--file", source, ok=False)
    oversized = work.parent / "too-large"
    with oversized.open("wb") as handle:
        handle.truncate(16 * 1024 * 1024 + 1)
    command("upload", *target, "--file", oversized, ok=False)
    command("upload", *target, "--file", work, ok=False)
    uploaded = command("upload", *target, "--file", source)
    assert (work / ".docklet/attachments/.gitignore").read_text().splitlines() == ["*", "!.gitignore"]
    assert uploaded["rel_path"].startswith(".docklet/attachments/")
    assert (work / uploaded["rel_path"]).read_bytes() == source.read_bytes()
    assert (work / uploaded["rel_path"]).stat().st_mode & 0o777 == 0o600
    copy = work.parent / "checked.bin"
    command("download", "--media-id", uploaded["media_id"], "--output", copy)
    assert copy.read_bytes() == source.read_bytes()
    command("download", "--media-id", uploaded["media_id"], "--output", copy, ok=False)
    command("download", "--media-id", "missing", "--output", work.parent / "missing", ok=False)
    assert not (work.parent / "missing").exists()
    assert not list(work.parent.glob(".docklet-*.tmp"))

    def watch():
        return subprocess.Popen(
            [cli, "watch", *target, "--socket", endpoint], stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, env=env, bufsize=0,
        )

    watcher = watch()
    try:
        def event(predicate):
            deadline = time.monotonic() + 10
            while True:
                remaining = deadline - time.monotonic()
                assert remaining > 0 and select.select([watcher.stdout], [], [], remaining)[0]
                frame = json.loads(watcher.stdout.readline(65536))
                assert frame["ok"]
                if predicate(frame):
                    return frame

        assert event(lambda f: "session" in f)["session"]["id"] == sid
        command("send", *target, "--stdin", "--file", source, stdin="模拟提问")
        event(lambda f: f.get("request_id") == "q" and not f["resolved"])
        # 在提问期间直接断开客户端。原进程还应能接收回答，重连时补发未决审批。
        watcher.kill()
        watcher.wait(timeout=5)
        watcher.stdout.close()
        page = command("attachments", "--tool", "pi", "--conv", "mock-pi")
        item = page["attachments"][0]
        assert item["filename"] == source.name and item["seq"] > 0
        assert "path" not in item
        second = work.parent / "from-message.bin"
        command("call", stdin=json.dumps(dict(cmd="download", media_id=item["media_id"], output=str(second))))
        assert second.read_bytes() == source.read_bytes()
        (work / uploaded["rel_path"]).write_bytes(b"changed")
        command("download", "--media-id", item["media_id"], "--output", work.parent / "old", ok=False)
        assert not (work.parent / "old").exists()
        question = command("requests", *target)["requests"][0]
        assert question["questions"][0]["options"][1]["id"] == "B"
        assert command("config", *target)["config"]["is_running"]
        answer = dict(kind="answers", request_id="q", items=[dict(question_id="q", selected_values=["B"])])
        command("respond", *target, "--stdin", stdin=json.dumps(answer))
        command("respond", *target, "--stdin", stdin=json.dumps(answer), ok=False)
        watcher = watch()
        assert event(lambda f: "session" in f)["session"]["id"] == sid
        event(lambda f: f.get("request_id") == "a" and not f["resolved"])
        approval = dict(kind="approval", request_id="a", decision="reject")
        command("call", stdin=json.dumps(dict(cmd="respond", id=sid, conv="mock-pi", reply=approval)))
        event(lambda f: f.get("request_id") == "a" and f["resolved"])
        command("interrupt", *target)
        event(lambda f: f.get("running") is False)
        assert not command("config", *target)["config"]["is_running"]
        assert command("requests", *target)["requests"] == []
        watcher.stdout.close()
        watcher.wait(timeout=5)
    finally:
        if watcher.poll() is None:
            watcher.kill()
            watcher.wait()


def run(root, resume):
    endpoint = root / "bridge.sock"
    config = root / "bridge.toml"
    work = root / "ws"
    config.write_text(f'tools = ["pi"]\nworkspaces = ["{work}"]\naudit_log = "{root}/audit"\n')
    env = {
        "PATH": str(root / "bin"),
        "XDG_DATA_HOME": str(root / "data"),
        "PI_CODING_AGENT_SESSION_DIR": str(root / "history"),
    }
    with subprocess.Popen(
        [BRIDGE, "serve", "--config", config, "--socket", endpoint],
        env=env, cwd=root, stdin=subprocess.DEVNULL,
    ) as bridge:
        try:
            deadline = time.monotonic() + 5
            while not endpoint.is_socket():
                if bridge.poll() is not None or time.monotonic() >= deadline:
                    raise RuntimeError("Bridge 未就绪")
                time.sleep(0.02)
            assert not rpc(endpoint, "list").get("sessions")
            session = rpc(endpoint, "start", tool="pi", cwd=str(work), resume=resume)["session"]
            assert session["conversation"]["id"] == "mock-pi"
            sid = session["id"]
            assert [s["id"] for s in rpc(endpoint, "list")["sessions"]] == [sid]
            record = root / "data/sidekick-bridge/runtime" / (sid + ".json")
            assert json.loads(record.read_text())["conversation"]["id"] == "mock-pi"
            if not resume:
                check_cli(endpoint, work, sid)
            rpc(endpoint, "stop", id=sid)
            assert not rpc(endpoint, "list").get("sessions")
            rpc(endpoint, "stop")
            assert bridge.wait(timeout=5) == 0
            return sid
        finally:
            if bridge.poll() is None:
                bridge.kill()


with tempfile.TemporaryDirectory(prefix="docklet-test-", dir="/tmp") as folder:
    root = Path(folder)
    for directory in ("bin", "ws", "history"):
        (root / directory).mkdir()
    pi = root / "bin/pi"
    pi.write_text(f"#!{sys.executable}\n" + """
import json, os, pathlib, sys
path = pathlib.Path(os.environ["PI_CODING_AGENT_SESSION_DIR"]) / "mock-pi.jsonl"
if "--session" in sys.argv:
    assert sys.argv[sys.argv.index("--session") + 1] == "mock-pi" and path.exists()
else:
    assert not path.exists()
    header = dict(type="session", id="mock-pi", cwd=os.getcwd(), timestamp=1700000000000)
    path.write_text(json.dumps(header) + chr(10))
path.parent.parent.joinpath("ui-env").write_text(json.dumps({k: v for k, v in os.environ.items() if k.startswith("DOCKLET_UI_")}))
active_turn = False
for line in sys.stdin:
    req = json.loads(line)
    if req["type"] == "prompt":
        active_turn = True
        text, ref = req["message"].split(chr(10) * 2)
        assert text == "模拟提问" and ref.startswith("@.docklet/attachments/")
        assert pathlib.Path(ref[1:]).stat().st_size == 256 * 2049
        message = dict(role="user", content=[dict(type="text", text=req["message"])])
        print(json.dumps(dict(type="message_end", message=message)), flush=True)
        print(json.dumps(dict(type="agent_start")), flush=True)
        print(json.dumps(dict(type="extension_ui_request", id="q", method="select", options=["A", "B"])), flush=True)
        continue
    if req["type"] == "extension_ui_response":
        assert active_turn, "必须由原来的模拟进程处理回答和审批"
        if req["id"] == "q":
            assert req["value"] == "B"
            print(json.dumps(dict(type="extension_ui_request", id="a", method="confirm")), flush=True)
        else:
            assert req["id"] == "a" and req["confirmed"] is False
        continue
    if req["type"] == "abort":
        print(json.dumps(dict(type="agent_end")), flush=True)
        continue
    data = {"sessionId": "mock-pi"} if req["type"] == "get_state" else {}
    print(json.dumps(dict(type="response", id=req["id"], success=True, data=data)), flush=True)
""")
    pi.chmod(0o700)
    first = run(root, "")
    second = run(root, "mock-pi")
    assert first != second
    print("独立 Bridge 和 Docklet CLI 的交互表单、分块附件、断线问答、重连审批、中断及重启恢复通过")
