"""Captures each Blob animation as numbered stills from a fixed camera at player height.

  python sandbox/roblox/blackwood/anim_frames.py [Idle Crawl Flee Capture]

Writes sandbox/screenshots/anim/<Name>_NN.jpg at 10 captures a second of animation time.
Crawl and Flee are moved along the ground as they are in play. Leaves the Blob idling at home.
One connection to Studio is kept open for the whole run.
"""
import base64
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(REPO, "sandbox", "screenshots", "anim")
RATE = 10
# name: (seconds captured, studs a second, camera distance)
ANIMS = {"Idle": (4.0, 0.0, 13), "Crawl": (4.8, 1.3, 14), "Flee": (2.0, 7.0, 18), "Capture": (5.0, 0.0, 13)}

with open(os.path.join(HERE, "common.luau"), encoding="utf-8") as handle:
    COMMON = handle.read()

proc = subprocess.Popen(["cmd.exe", "/c", os.path.join(os.environ["LOCALAPPDATA"], "Roblox", "mcp.bat")],
                        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
next_id = 0


def request(method, params=None):
    global next_id
    next_id += 1
    message = {"jsonrpc": "2.0", "id": next_id, "method": method}
    if params is not None:
        message["params"] = params
    proc.stdin.write((json.dumps(message) + "\n").encode("utf-8"))
    proc.stdin.flush()
    while True:
        line = proc.stdout.readline()
        if not line:
            raise SystemExit("Studio MCP server closed the connection")
        try:
            reply = json.loads(line.decode("utf-8"))
        except ValueError:
            continue
        if reply.get("id") == next_id:
            return reply.get("result") or {}


def call(name, arguments):
    return request("tools/call", {"name": name, "arguments": arguments}).get("content", [])


request("initialize", {"protocolVersion": "2024-11-05", "capabilities": {},
                       "clientInfo": {"name": "ctu-dev-client", "version": "1"}})
proc.stdin.write(b'{"jsonrpc":"2.0","method":"notifications/initialized"}\n')
proc.stdin.flush()
studios = json.loads(call("list_roblox_studios", {})[0]["text"])["studios"]
if not studios:
    raise SystemExit("No Studio with an open place")
studio = studios[0]["id"]


def luau(code):
    items = call("execute_luau", {"studio_id": studio, "code": COMMON + "\n" + code, "datamodel_type": "Edit"})
    return "".join(item.get("text", "") for item in items)


os.makedirs(OUT, exist_ok=True)
for name in sys.argv[1:] or list(ANIMS):
    seconds, speed, back = ANIMS[name]
    count = int(seconds * RATE)
    for frame in range(count):
        text = luau(f"""
local B = _G.ctuBlob
local t = {frame} / {RATE}
local home = B.home
local p = home.Position + home.RightVector * ({speed} * t)
B.lod(0)
B.place(CFrame.new(p.X, height(p.X, p.Z) - 0.15, p.Z) * home.Rotation)
B.poseAt("{name}", t)
local mid = home.Position + home.RightVector * ({speed} * {seconds} * 0.5)
local eye = mid + home.LookVector * {back} + home.RightVector * 2
eye = Vector3.new(eye.X, height(eye.X, eye.Z) + 5, eye.Z)
return string.format("%.2f %.2f %.2f %.2f %.2f %.2f", eye.X, eye.Y, eye.Z, mid.X, mid.Y + 2.2, mid.Z)""")
        try:
            nums = [float(v) for v in text.split()[-6:]]
        except ValueError:
            raise SystemExit(f"{name} frame {frame}: {text[:300]}")
        for item in call("screen_capture", {"studio_id": studio, "capture_id": "ScreenCapture_1",
                                             "camera_position": nums[0:3], "look_at_position": nums[3:6]}):
            if item.get("type") == "image":
                with open(os.path.join(OUT, f"{name}_{frame:02d}.jpg"), "wb") as handle:
                    handle.write(base64.b64decode(item["data"]))
    print(f"{name}: {count} frames", flush=True)
print(luau('_G.ctuBlob.lod(nil) _G.ctuBlob.place(_G.ctuBlob.home) _G.ctuBlob.play("Idle") return "idle at home"'))
proc.stdin.close()
