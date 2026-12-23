"""用隔离的本地 socket 和模拟 Pi 验证独立运行与重启恢复。"""
import json
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time

BRIDGE = Path(__file__).resolve().parents[1] / "server/target/debug/sidekick-bridge"


def rpc(endpoint, cmd, **fields):
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(15)
        client.connect(str(endpoint))
        client.sendall(json.dumps(dict(cmd=cmd, **fields)).encode() + b"\n")
        with client.makefile("rb") as stream:
            response = json.loads(stream.readline(65536))
        assert response["ok"], (cmd, response.get("code"))
        return response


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
for line in sys.stdin:
    req = json.loads(line)
    data = {"sessionId": "mock-pi"} if req["type"] == "get_state" else {}
    print(json.dumps(dict(type="response", id=req["id"], success=True, data=data)), flush=True)
""")
    pi.chmod(0o700)
    first = run(root, "")
    second = run(root, "mock-pi")
    assert first != second
    print("独立 Bridge 启动、列举、停止和重启恢复通过")
