"""Minimal client for Roblox Studio's built-in MCP server (stdio).

Usage:
  python tools/studio_mcp.py list
  python tools/studio_mcp.py call <tool> '<json arguments>'
  python tools/studio_mcp.py call <tool> @path/to/arguments.json
  python tools/studio_mcp.py luau <file.luau> [Edit|Client|Server]
  python tools/studio_mcp.py shot <out.png> x y z  lx ly lz

Starts %LOCALAPPDATA%\\Roblox\\mcp.bat, does the MCP handshake, runs one request
and prints the result as JSON. Needs Studio open with "Enable Studio as MCP
server" switched on. Development tool only; never part of the game.
"""
import json
import os
import subprocess
import sys


def main() -> int:
    bat = os.path.join(os.environ["LOCALAPPDATA"], "Roblox", "mcp.bat")
    proc = subprocess.Popen(
        ["cmd.exe", "/c", bat],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
    )

    def send(message):
        proc.stdin.write((json.dumps(message) + "\n").encode("utf-8"))
        proc.stdin.flush()

    def read(want_id):
        while True:
            line = proc.stdout.readline()
            if not line:
                raise SystemExit("Studio MCP server closed the connection")
            try:
                message = json.loads(line.decode("utf-8"))
            except ValueError:
                continue
            if message.get("id") == want_id:
                return message

    send({
        "jsonrpc": "2.0", "id": 1, "method": "initialize",
        "params": {
            "protocolVersion": "2024-11-05",
            "capabilities": {},
            "clientInfo": {"name": "ctu-dev-client", "version": "1"},
        },
    })
    read(1)
    send({"jsonrpc": "2.0", "method": "notifications/initialized"})

    mode = sys.argv[1] if len(sys.argv) > 1 else "list"
    if mode == "list":
        send({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
        tools = read(2)["result"]["tools"]
        if "--full" in sys.argv:
            print(json.dumps(tools, indent=1))
        else:
            for tool in tools:
                print(tool["name"], "-", " ".join(sorted(tool.get("inputSchema", {}).get("properties", {}))))
    elif mode in ("luau", "shot"):
        import time
        studios = []
        for attempt in range(15):  # Studio can take a few seconds to register
            send({"jsonrpc": "2.0", "id": 100 + attempt, "method": "tools/call",
                  "params": {"name": "list_roblox_studios", "arguments": {}}})
            studios = json.loads(read(100 + attempt)["result"]["content"][0]["text"])["studios"]
            if studios:
                break
            time.sleep(2)
        if not studios:
            raise SystemExit("No Studio with an open place")
        studio_id = studios[0]["id"]
        if mode == "luau":
            with open(sys.argv[2], encoding="utf-8") as handle:
                code = handle.read()
            arguments = {"studio_id": studio_id, "code": code,
                         "datamodel_type": sys.argv[3] if len(sys.argv) > 3 else "Edit"}
            name = "execute_luau"
        else:
            nums = [float(v) for v in sys.argv[3:9]]
            arguments = {"studio_id": studio_id, "capture_id": "ScreenCapture_1",
                         "camera_position": nums[0:3], "look_at_position": nums[3:6]}
            name = "screen_capture"
        send({"jsonrpc": "2.0", "id": 3, "method": "tools/call",
              "params": {"name": name, "arguments": arguments}})
        result = read(3).get("result") or {}
        for item in result.get("content", []):
            if item.get("type") == "image" and mode == "shot":
                import base64
                with open(sys.argv[2], "wb") as handle:
                    handle.write(base64.b64decode(item["data"]))
                print("saved", sys.argv[2], item.get("mimeType"))
            elif item.get("type") == "text":
                print(item["text"][:6000])
    else:
        import time
        raw = sys.argv[3] if len(sys.argv) > 3 else "{}"
        if raw.startswith("@"):
            with open(raw[1:], encoding="utf-8") as handle:
                raw = handle.read()
        arguments = json.loads(raw)
        if sys.argv[2] != "list_roblox_studios" and "studio_id" not in arguments:
            for attempt in range(15):  # fill in the open Studio's id
                send({"jsonrpc": "2.0", "id": 100 + attempt, "method": "tools/call",
                      "params": {"name": "list_roblox_studios", "arguments": {}}})
                studios = json.loads(read(100 + attempt)["result"]["content"][0]["text"])["studios"]
                if studios:
                    arguments["studio_id"] = studios[0]["id"]
                    break
                time.sleep(2)
        send({
            "jsonrpc": "2.0", "id": 2, "method": "tools/call",
            "params": {"name": sys.argv[2], "arguments": arguments},
        })
        result = read(2).get("result") or {}
        texts = [item["text"] for item in result.get("content", []) if item.get("type") == "text"]
        print("\n".join(texts)[:60000] if texts else json.dumps(result, indent=1)[:20000])
    proc.stdin.close()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()
    return 0


if __name__ == "__main__":
    sys.exit(main())
