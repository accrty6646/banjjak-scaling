"""나노봇 분사기 자르기 (art_source/nanobot_sprayer_v2_source.png -> 게임 크기 가로 96).
실행: python3 -P tools/cut_nanobot.py
- assets/scaling/tool_nanobot.png      : 똑바로 놓인 그림 (해금 창, 동물보건사 도구)
- assets/scaling/tool_nanobot_rot.png  : 게임 각도로 RotSprite 돌린 그림
끝 위치(돌린 그림 안 좌표)를 출력하니 clinic_scaling.gd 의 NANO_TIP / NANO_ROT_TIP 에 넣을 것.
줄이면 캡슐 안 나노봇 점과 LED 가 뭉개지므로, 그 색이 조금이라도 섞인 칸은 그 색으로 살림."""
import sys
import numpy as np
from PIL import Image
sys.path.insert(0, "tools")
from rotsprite import rotsprite  # noqa: E402

SRC = "art_source/nanobot_sprayer_v2_source.png"
W = 96
ANGLE = -0.55

a = np.array(Image.open(SRC).convert("RGBA"))
r, g, b = (a[..., i].astype(int) for i in range(3))
mag = (r > 200) & (g < 80) & (b > 200)          # 자홍 배경
a[mag] = 0
ys, xs = np.where(~mag)
c = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
H = max(1, round(c.shape[0] * W / c.shape[1]))
sy, sx = c.shape[0] / H, c.shape[1] / W
out = np.zeros((H, W, 4), np.uint8)
ACCENT_X = (40, 66)          # 게임 크기에서 캡슐(40~58)과 LED(59~66) 칸
ACCENTS = [  # 작은 점이라 살릴 색: (조건, 칠할 색)
    (lambda o: (o[:, 0] > 220) & (o[:, 1] < 140) & (o[:, 2] > 120) & (o[:, 2] < 220), (255, 90, 170)),   # 분홍
    (lambda o: (o[:, 0] > 220) & (o[:, 1] > 200) & (o[:, 2] < 110), (255, 225, 80)),                     # 노랑
]
for yy in range(H):
    for xx in range(W):
        blk = c[int(yy * sy):int((yy + 1) * sy), int(xx * sx):int((xx + 1) * sx)].reshape(-1, 4)
        op = blk[blk[:, 3] > 128]
        if len(op) * 3 < len(blk):
            continue
        q = op[:, :3] // 24
        keys, cnt = np.unique(q, axis=0, return_counts=True)
        k = keys[np.argmax(cnt)]
        out[yy, xx, :3] = op[(q == k).all(1)][:, :3].mean(0)
        out[yy, xx, 3] = 255
        o = op[:, :3].astype(int)
        if ACCENT_X[0] <= xx <= ACCENT_X[1]:          # 캡슐과 LED 칸에서만
            for cond, col in ACCENTS:
                if cond(o).sum() > 0.12 * len(op):
                    out[yy, xx, :3] = col
# 몸통 윗줄 얼룩 지우기: 양옆이 같은 색인데 혼자 튀는 칸은 옆 색으로 (캡슐, LED 칸 빼고)
src = out.copy()
for yy in range(H):
    for xx in range(1, W - 1):
        if ACCENT_X[0] <= xx <= ACCENT_X[1] or not (src[yy, xx - 1, 3] and src[yy, xx + 1, 3] and src[yy, xx, 3]):
            continue
        l, m, rr = (src[yy, xx + d, :3].astype(int) for d in (-1, 0, 1))
        if np.abs(l - rr).sum() < 40 and np.abs(m - l).sum() > 90:
            out[yy, xx, :3] = l
img = Image.fromarray(out, "RGBA")
img.save("assets/scaling/tool_nanobot.png")
left = np.where(out[:, 0, 3] > 0)[0]
tip = (0, float(round(left.mean()))) if len(left) else (0, H / 2)
rot, rtip = rotsprite(img, tip, ANGLE)
rot.save("assets/scaling/tool_nanobot_rot.png")
print("size", img.size, "NANO_TIP", tip, "rot", rot.size, "NANO_ROT_TIP", round(rtip[0], 1), round(rtip[1], 1))
