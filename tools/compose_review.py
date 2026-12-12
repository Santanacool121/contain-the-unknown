"""Builds the Phase 8B review images from captures. Run with Blender's Python (no extra packages):

  blender -b --python tools/compose_review.py

Writes into sandbox/screenshots/:
  compare_<name>.jpg     before (left) and after (right) of the same view
  blob_anim_<name>.jpg   four moments of one animation, in reading order
  blob_anim_<name>.mp4   the captured frames as a short video (10 frames a second)
"""
import glob
import os

import bpy
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHOTS = os.path.join(ROOT, "sandbox", "screenshots")


def load(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4)[::-1, :, :3]  # top row first


def resize(a, w, h):
    ys = (np.arange(h) + 0.5) * a.shape[0] / h - 0.5
    xs = (np.arange(w) + 0.5) * a.shape[1] / w - 0.5
    y0 = np.clip(np.floor(ys).astype(int), 0, a.shape[0] - 2)
    x0 = np.clip(np.floor(xs).astype(int), 0, a.shape[1] - 2)
    fy = np.clip(ys - y0, 0, 1)[:, None, None]
    fx = np.clip(xs - x0, 0, 1)[None, :, None]
    top = a[y0][:, x0] * (1 - fx) + a[y0][:, x0 + 1] * fx
    bottom = a[y0 + 1][:, x0] * (1 - fx) + a[y0 + 1][:, x0 + 1] * fx
    return top * (1 - fy) + bottom * fy


def fit(a, w, h):
    """Scale and centre-crop to exactly w x h."""
    scale = max(w / a.shape[1], h / a.shape[0])
    b = resize(a, max(w, round(a.shape[1] * scale)), max(h, round(a.shape[0] * scale)))
    y, x = (b.shape[0] - h) // 2, (b.shape[1] - w) // 2
    return b[y:y + h, x:x + w]


def save(a, path):
    h, w = a.shape[:2]
    img = bpy.data.images.new("out", w, h)
    rgba = np.concatenate([a[::-1], np.ones((h, w, 1), dtype=np.float32)], axis=2)
    img.pixels.foreach_set(np.clip(rgba, 0, 1).astype(np.float32).ravel())
    scene = bpy.context.scene
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "JPEG"
    scene.render.image_settings.quality = 90
    img.save_render(path, scene=scene)
    bpy.data.images.remove(img)


made = []
W, H, GAP = 960, 480, 6
for before in sorted(glob.glob(os.path.join(SHOTS, "before", "*.jpg"))):
    name = os.path.basename(before)
    after = os.path.join(SHOTS, name)
    if not os.path.exists(after):
        continue
    sheet = np.ones((H, W * 2 + GAP, 3), dtype=np.float32)
    sheet[:, :W] = fit(load(before), W, H)
    sheet[:, W + GAP:] = fit(load(after), W, H)
    out = os.path.join(SHOTS, "compare_" + name.replace("bw_", ""))
    save(sheet, out)
    made.append(os.path.basename(out))

for name in ("Idle", "Crawl", "Flee", "Capture"):
    frames = sorted(glob.glob(os.path.join(SHOTS, "anim", name + "_*.jpg")))
    if not frames:
        continue
    picks = [frames[int(i * (len(frames) - 1) / 3)] for i in range(4)]
    sheet = np.ones((H * 2 + GAP, W * 2 + GAP, 3), dtype=np.float32)
    for i, path in enumerate(picks):
        y, x = (i // 2) * (H + GAP), (i % 2) * (W + GAP)
        sheet[y:y + H, x:x + W] = fit(load(path), W, H)
    out = os.path.join(SHOTS, f"blob_anim_{name.lower()}.jpg")
    save(sheet, out)
    made.append(os.path.basename(out))

    scene = bpy.data.scenes.new("video_" + name)
    first = bpy.data.images.load(frames[0])
    w, h = first.size
    bpy.data.images.remove(first)
    scene.render.resolution_x, scene.render.resolution_y = (w // 2) * 2, (h // 2) * 2
    scene.render.fps = 10
    scene.view_settings.view_transform = "Standard"
    editor = scene.sequence_editor_create()
    strips = editor.strips if hasattr(editor, "strips") else editor.sequences
    loops = 3 if name in ("Flee",) else 1
    strip = None
    for loop in range(loops):
        strip = strips.new_image(f"{name}{loop}", frames[0], 1, loop * len(frames) + 1)
        for path in frames[1:]:
            strip.elements.append(os.path.basename(path))
    scene.frame_start, scene.frame_end = 1, loops * len(frames)
    settings = scene.render.image_settings
    if hasattr(settings, "media_type"):  # Blender 5
        settings.media_type = "VIDEO"
    settings.file_format = "FFMPEG"
    scene.render.ffmpeg.format = "MPEG4"
    scene.render.ffmpeg.codec = "H264"
    scene.render.ffmpeg.constant_rate_factor = "MEDIUM"
    scene.render.filepath = os.path.join(SHOTS, f"blob_anim_{name.lower()}.mp4")
    with bpy.context.temp_override(scene=scene):
        bpy.ops.render.render(animation=True)
    made.append(f"blob_anim_{name.lower()}.mp4")
print("COMPOSED", made)
