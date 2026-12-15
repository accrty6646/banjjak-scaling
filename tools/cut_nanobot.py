"""나노봇 분사기 자르기 (art_source/nanobot_sprayer_source.png -> assets/scaling/tool_nanobot.png, 가로 96).
실행: python3 -P tools/cut_nanobot.py   (끝 위치 = 맨 왼쪽 열의 가운데, 출력해 줌)
줄이면 유리 캡슐 안 나노봇 점이 사라지므로, 캡슐 안 민트 픽셀을 한두 개 살림."""
import numpy as np
from PIL import Image
a = np.array(Image.open("art_source/nanobot_sprayer_source.png").convert("RGBA"))
r, g, b = (a[..., i].astype(int) for i in range(3))
mag = (r > 150) & (g < 120) & (b > 150) & (np.abs(r - b) < 60)
a[mag] = 0
ys, xs = np.where(~mag)
c = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
W = 96
H = max(1, round(c.shape[0] * W / c.shape[1]))
sy, sx = c.shape[0] / H, c.shape[1] / W
out = np.zeros((H, W, 4), np.uint8)
mint = np.zeros((H, W), bool)
for yy in range(H):
    for xx in range(W):
        blk = c[int(yy * sy):int((yy + 1) * sy), int(xx * sx):int((xx + 1) * sx)].reshape(-1, 4)
        op = blk[blk[:, 3] > 128]
        if len(op) * 4 < len(blk):
            continue
        q = op[:, :3] // 24
        keys, cnt = np.unique(q, axis=0, return_counts=True)
        k = keys[np.argmax(cnt)]
        out[yy, xx, :3] = op[(q == k).all(1)][:, :3].mean(0); out[yy, xx, 3] = 255
        o = op[:, :3].astype(int)
        mint[yy, xx] = ((o[:, 1] > 200) & (o[:, 0] < 150) & (o[:, 2] > 150)).sum() > 0.08 * len(op)
# 캡슐(어두운 회청색 칸) 안에서 민트가 섞인 칸을 민트 점으로
for yy, xx in zip(*np.where(mint)):
    px = out[yy, xx, :3].astype(int)
    if px.sum() < 500:
        out[yy, xx, :3] = (120, 230, 190)
Image.fromarray(out, "RGBA").save("assets/scaling/tool_nanobot.png")
left = np.where(out[:, 0, 3] > 0)[0]
print(out.shape, "tip y", left.mean() if len(left) else None)
