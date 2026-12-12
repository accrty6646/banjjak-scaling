"""수동 스케일러 시안 3개 자르기 (art_source/manual_scaler_source.png -> assets/scaling/tool_manual_1~3.png, 가로 96).
게임은 assets/scaling/tool_manual.png 를 씀 (지금은 1번을 복사해 둠).
실행: python3 tools/cut_manual.py <저장소 경로>"""
import sys, numpy as np
from PIL import Image
ROOT = sys.argv[1]
a = np.array(Image.open(ROOT + "/art_source/manual_scaler_source.png").convert("RGBA"))
mag = (a[..., 0] > 150) & (a[..., 1] < 120) & (a[..., 2] > 150) & (np.abs(a[..., 0].astype(int) - a[..., 2].astype(int)) < 60)
a[mag] = 0
rows = [(187, 308), (487, 608), (782, 909)]
cols = [(90, 1345), (82, 1362), (81, 1362)]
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
    Image.fromarray(out, "RGBA").save(ROOT + "/assets/scaling/tool_manual_%d.png" % (i + 1))
    print(i + 1, out.shape, "tip", tip)
