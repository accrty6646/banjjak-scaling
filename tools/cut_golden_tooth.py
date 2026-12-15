"""황금 이빨 아이콘 자르기 (art_source/golden_tooth_source.png -> assets/ui/golden_tooth.png).
실행: python3 -P tools/cut_golden_tooth.py [높이]   (기본 14)
원본은 큰 도트 그림이라, 칸마다 가장 많은 색을 골라 줄임."""
import sys
import numpy as np
from PIL import Image

H = int(sys.argv[1]) if len(sys.argv) > 1 else 14
a = np.array(Image.open("art_source/golden_tooth_source.png").convert("RGBA"))
r, g, b = (a[..., i].astype(int) for i in range(3))
mag = (r > 200) & (g < 90) & (b > 200)
a[mag] = 0
ys, xs = np.where(~mag)
c = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
W = max(1, round(c.shape[1] * H / c.shape[0]))
sy, sx = c.shape[0] / H, c.shape[1] / W
out = np.zeros((H, W, 4), np.uint8)
for yy in range(H):
    for xx in range(W):
        blk = c[int(yy * sy):int((yy + 1) * sy), int(xx * sx):int((xx + 1) * sx)].reshape(-1, 4)
        op = blk[blk[:, 3] > 128]
        if len(op) * 2 < len(blk):
            continue
        q = op[:, :3] // 32
        keys, cnt = np.unique(q, axis=0, return_counts=True)
        k = keys[np.argmax(cnt)]
        out[yy, xx, :3] = op[(q == k).all(1)][:, :3].mean(0)
        out[yy, xx, 3] = 255
        # 반짝이(흰색)는 작아서 조금만 섞여도 살림
        o = op[:, :3].astype(int)
        if ((o.min(1) > 235)).sum() > 0.2 * len(op):
            out[yy, xx, :3] = (255, 255, 255)
Image.fromarray(out, "RGBA").save("assets/ui/golden_tooth.png")
print("size", W, H)
