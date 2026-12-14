"""레이저 스케일러 2판 자르기 (art_source/laser_scaler_v2_source.png -> assets/scaling/tool_laser.png, 가로 96, 끝 (0, 9)).
실행: python3 -P tools/cut_laser.py
줄이면 1픽셀 광섬유가 테두리 색에 묻히므로, 끝 6칸의 밝은 픽셀을 분홍으로 칠하고 맨 끝은 밝은 분홍 점으로 둠."""
import numpy as np
from PIL import Image
a = np.array(Image.open("art_source/laser_scaler_v2_source.png").convert("RGBA"))
r, g, b = (a[..., i].astype(int) for i in range(3))
mag = (r > 150) & (g < 120) & (b > 150) & (np.abs(r - b) < 60)
a[mag] = 0
ys, xs = np.where(~mag)
c = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
W = 96
H = max(1, round(c.shape[0] * W / c.shape[1]))
sy, sx = c.shape[0] / H, c.shape[1] / W
out = np.zeros((H, W, 4), np.uint8)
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
for yy in range(H - 4, H):
    for xx in range(6):
        if out[yy, xx, 3] and out[yy, xx, :3].astype(int).sum() >= 200:
            out[yy, xx] = (232, 80, 106, 255)
out[H - 1, 0] = (255, 190, 205, 255)
Image.fromarray(out, "RGBA").save("assets/scaling/tool_laser.png")
print(out.shape)
