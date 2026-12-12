"""소닉, 초음파 스케일러 2판 자르기 (art_source/scaler_tools_v2_source.png -> assets/scaling/tool_sonic.png, tool_ultrasonic.png, 가로 96).
실행: python3 tools/cut_tools_v2.py <저장소 경로>"""
import sys, numpy as np
from PIL import Image
ROOT = sys.argv[1]
a = np.array(Image.open(ROOT + "/art_source/scaler_tools_v2_source.png").convert("RGBA"))
mag = (a[..., 0] > 150) & (a[..., 1] < 120) & (a[..., 2] > 150) & (np.abs(a[..., 0].astype(int) - a[..., 2].astype(int)) < 60)
a[mag] = 0
rows = [(265, 436), (663, 804)]
cols = [(49, 1417), (49, 1417)]
W = 96
for i, ((y0, y1), (x0, x1)) in enumerate(zip(rows, cols)):
    c = a[y0:y1 + 1, x0:x1 + 1]
    k = W / c.shape[1]
    H = max(1, round(c.shape[0] * k))
    sy = c.shape[0] / H; sx = c.shape[1] / W
    out = np.zeros((H, W, 4), np.uint8)
    for yy in range(H):
        for xx in range(W):
            blk = c[int(yy * sy):int((yy + 1) * sy), int(xx * sx):int((xx + 1) * sx)].reshape(-1, 4)
            op = blk[blk[:, 3] > 128]
            if len(op) * 4 < len(blk):      # 가는 갈고리가 사라지지 않게 25% 만 차도 칠함
                continue
            q = op[:, :3] // 24
            keys, cnt = np.unique(q, axis=0, return_counts=True)
            kk = keys[np.argmax(cnt)]
            out[yy, xx, :3] = op[(q == kk).all(1)][:, :3].mean(0); out[yy, xx, 3] = 255
    ys, xs = np.where(out[..., 3] > 0)
    left = xs < 8
    tip = (int(xs[left][np.argmax(ys[left])]), int(ys[left].max()))
    Image.fromarray(out, "RGBA").save(ROOT + "/assets/scaling/tool_%s.png" % ["sonic", "ultrasonic"][i])
    print(i + 1, out.shape, "tip", tip)
