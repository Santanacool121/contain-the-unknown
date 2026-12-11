"""Run once when Blender starts: turn on the MCP add-on's auto-start, start the
server now and open (or create) the Phase 8A sandbox file."""
import os

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
BLEND = os.path.join(HERE, "ctu_phase8_sandbox.blend")


def go():
    addon = next((a for a in bpy.context.preferences.addons if a.module.endswith(".mcp")), None)
    if addon is None:
        print("MCP add-on is not enabled")
        return None
    addon.preferences.use_autostart = True
    bpy.ops.wm.save_userpref()
    if os.path.exists(BLEND):
        bpy.ops.wm.open_mainfile(filepath=BLEND)
    else:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    try:
        bpy.ops.blmcp.server_start()
    except Exception as error:  # already running after auto-start
        print("server_start:", error)
    return None


bpy.app.timers.register(go, first_interval=2.0)
