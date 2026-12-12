"""코인 그림 자르기.  실행: python3 tools/build_coin.py

art_source/coin_source.png (72x48, 10x10 칸, 6열 = 디자인 6종, 4행 = 회전 4프레임, 마젠타 배경)
에서 고른 디자인 열만 잘라 assets/ui/coin_1~4.png 로 저장 (마젠타 -> 투명).
art_source/coin_design_source.png 는 같은 디자인의 큰 원본 (보관용).
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COLUMN = 1          # 0부터: 1 = 2번 발바닥 코인
CELL = 10
STEP = 12           # 칸 사이 간격 포함
ORIGIN = 1

src = np.array(Image.open(os.path.join(ROOT, "art_source", "coin_source.png")).convert("RGBA"))
mag = (src[..., 0] > 200) & (src[..., 1] < 80) & (src[..., 2] > 200)
src[mag] = 0
out = os.path.join(ROOT, "assets", "ui")
os.makedirs(out, exist_ok=True)
for row in range(4):
    x = ORIGIN + COLUMN * STEP
    y = ORIGIN + row * STEP
    Image.fromarray(src[y:y + CELL, x:x + CELL], "RGBA").save(os.path.join(out, "coin_%d.png" % (row + 1)))
print("saved assets/ui/coin_1~4.png")
