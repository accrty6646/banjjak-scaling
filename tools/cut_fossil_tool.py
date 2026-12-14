"""ChatGPT 화석 발굴기 그림(art_source/fossil_tool_source.png, 자홍 배경)을 가로 96px 도구 그림으로 줄임.
실행: python3 -P tools/cut_fossil_tool.py   → assets/scaling/tool_fossil.png, 끝(정) 위치를 출력"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cut_guest import shrink, trim  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
a = np.array(Image.open(os.path.join(ROOT, "art_source", "fossil_tool_source.png")).convert("RGBA"))
r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
a[(r > 150) & (g < 120) & (b > 150) & (np.abs(r - b) < 60)] = 0
a = trim(a)
out = trim(shrink(a, 96.0 / a.shape[1]))
Image.fromarray(out, "RGBA").save(os.path.join(ROOT, "assets", "scaling", "tool_fossil.png"))
ys = np.where(out[:, 0, 3] > 0)[0]
print("size", out.shape[1], out.shape[0], "tip", 0, int(ys.mean()))
