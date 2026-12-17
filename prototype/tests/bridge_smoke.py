"""Run explicitly on a Mac with the signed app running. Uses a new TextEdit fixture."""
import concurrent.futures
import json
from pathlib import Path
import subprocess
import tempfile
import time

URL = "http://127.0.0.1:8765/rpc"


def rpc(method, params=None):
    token = (Path.home() / "Library/Application Support/Winglet/bridge.key").read_text()
    request = json.dumps(dict(jsonrpc="2.0", id=1, method=method, params=params or {}))
    # Send credentials on stdin, never as a command-line argument.
    raw = subprocess.check_output(
        ["curl", "-q", "--noproxy", "*", "-fsS", "--max-time", "30",
         "-H", "@-", "--json", request, URL],
        input=f"Authorization: Bearer {token}\n".encode())
    return json.loads(raw)["result"]


def call(tool, **args):
    result = rpc("tools/call", {"name": tool, "arguments": args})
    value = json.loads(result["content"][0]["text"])
    assert result["isError"] == (value.get("ok") is False)
    return value


def main():
    assert rpc("initialize")["protocolVersion"] == "2024-11-05"
    assert len(rpc("tools/list")["tools"]) == 5
    with tempfile.NamedTemporaryFile(prefix="Winglet-", suffix=".txt", delete=False) as f:
        name = Path(f.name).name
    subprocess.run(["open", "-a", "TextEdit", f.name], check=True)
    time.sleep(2)
    assert call("session.start")["ok"]
    try:
        state = call("screen.state")
        print("screen.state", state.get("app"), len(state.get("elements", [])), state.get("permissions"))
        assert state["app"] == "TextEdit" and name in state["window_title"]
        areas = [e for e in state["elements"] if e["role"] == "AXTextArea" and not e["label"]]
        assert len(areas) == 1
        target = areas[0]["id"]

        def read():
            snapshot = call("screen.state")
            assert snapshot["app"] == "TextEdit" and name in snapshot["window_title"]
            area, = [e for e in snapshot["elements"] if e["role"] == "AXTextArea"]
            action["element_id"] = area["id"]
            return area["label"]

        action = dict(kind="type", element_id=target, text="Winglet bridge test")
        blocked = call("ui.act", actions=[action, dict(kind="click", label="Send")])
        assert not blocked["ok"] and blocked["needs_approval"] and read() == ""
        print("atomic rejection", blocked)
        for bad in [dict(kind="click", app="Muse"), dict(action, role="secure"),
                    dict(action, text="sudo"), dict(action, text=".env"),
                    dict(action, text="x"*4097), dict(kind="click", label="Send", approved=1)]:
            assert call("ui.act", actions=[bad])["blocked"]
        assert call("ui.act", actions=[action]*21)["blocked"]
        assert call("overlay.annotate", shape="box", rect=[10,20,30,40])["annotated"]
        assert not call("overlay.annotate", rect=[0,0,0,1001])["ok"]
        assert read() == ""
        result = call("ui.act", actions=[action])
        time.sleep(.2)
        print("ui.act", result)
        assert result["ok"] and read() == action["text"]
        print("AX read-back matched")
        with concurrent.futures.ThreadPoolExecutor() as pool:
            pending = pool.submit(call, "ui.act", actions=[dict(action, text="x"*200)])
            time.sleep(.4)
            print("session.stop", call("session.stop"))
            assert not pending.result()["ok"]
            time.sleep(.1)
            count = len(read())
            time.sleep(.35)
            assert len(action["text"]) < count < len(action["text"]) + 200 and len(read()) == count
            print("mid-action stop stable at", count)
        refused = call("ui.act", actions=[action])
        assert not refused["ok"] and "stopped" in refused["error"]
        print("post-stop", refused)
    finally:
        call("session.stop")


if __name__ == "__main__":
    main()
