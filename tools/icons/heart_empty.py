"""Sönmüş can kalbi: assets/icons/heart.png'den gri, soluk sürüm (heart_empty.png). Blender'ın Python'unda:
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b -P tools/icons/heart_empty.py
Kenar çizgisi ve parlama aynı kalır, kırmızı gövde koyu griye döner: kalp biçimi okunur ama "kayıp" olduğu belli olur.
"""
import os

import bpy
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "assets", "icons", "heart.png")
OUT = os.path.join(ROOT, "assets", "icons", "heart_empty.png")

image = bpy.data.images.load(SRC)
w, h = image.size
px = np.array(image.pixels[:], dtype=np.float32).reshape(h, w, 4)
rgb = px[:, :, :3]
gray = rgb @ np.array([0.30, 0.59, 0.11], dtype=np.float32)
# gri ton: kenar koyu kalır, gövde orta gri (mat)
tone = 0.08 + gray * 0.6
px[:, :, 0] = tone
px[:, :, 1] = tone
px[:, :, 2] = tone * 1.06
out = bpy.data.images.new("heart_empty", w, h, alpha=True)
out.pixels = px.ravel()
out.filepath_raw = OUT
out.file_format = "PNG"
out.save()
print("EMPTY", OUT)
