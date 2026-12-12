"""ChatGPT로 만든 큰 마젠타 시트를 게임 크기로 줄이는 도구 (cut_tools).
실행: python3 tools/cut_tools.py <저장소 경로> [인자]  (cut_icons 는 <크기> <저장 폴더> 도 받음, 예: 20 assets/ui)
칸마다 가장 많이 쓰인 색을 골라 줄이므로 흐릿한 중간색이 생기지 않음."""
import sys, numpy as np
from PIL import Image
from scipy import ndimage as ndi
ROOT = sys.argv[1]
a = np.array(Image.open(ROOT + "/art_source/scaler_tools_source.png").convert("RGBA"))
mag = (a[..., 0] > 150) & (a[..., 1] < 120) & (a[..., 2] > 150) & (np.abs(a[..., 0].astype(int) - a[..., 2].astype(int)) < 60)
a[mag] = 0
rows = [(78, 199), (294, 431), (516, 660)]
col = (44, 511)  # 1열(정지 프레임)
W = 96
info = {}
for i, (y0, y1) in enumerate(rows):
    x0 = [44, 28, 26][i]; x1 = [511, 510, 514][i]
    c = a[y0 - 4:y1 + 5, x0 - 4:x1 + 5].copy()
    lab, n = ndi.label(c[..., 3] > 0)
    sizes = ndi.sum(np.ones_like(lab), lab, range(1, n + 1))
    keep = 1 + int(np.argmax(sizes))
    c[lab != keep] = 0
    ys, xs = np.where(c[..., 3] > 0)
    c = c[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h = max(1, round(c.shape[0] * W / c.shape[1]))
    im = Image.fromarray(c, "RGBA")
    # 색은 가장 많이 쓰인 색으로 (흐릿한 중간색이 안 생기게): 큰 그림을 칸마다 최빈색으로 줄임
    sx = c.shape[1] / W; sy = c.shape[0] / h
    out = np.zeros((h, W, 4), np.uint8)
    for yy in range(h):
        for xx in range(W):
            blk = c[int(yy * sy):max(int(yy * sy) + 1, int((yy + 1) * sy)), int(xx * sx):max(int(xx * sx) + 1, int((xx + 1) * sx))].reshape(-1, 4)
            op = blk[blk[:, 3] > 128]
            if len(op) * 2 < len(blk):
                continue
            q = (op[:, :3] // 16)
            keys, cnt = np.unique(q, axis=0, return_counts=True)
            k = keys[np.argmax(cnt)]
            m = op[(q == k).all(1)][:, :3].mean(0)
            out[yy, xx, :3] = m; out[yy, xx, 3] = 255
    ys, xs = np.where(out[..., 3] > 0)
    left = xs.min()
    tip_y = int(np.median(ys[xs <= left + 1]))
    name = ["sonic", "ultrasonic", "laser"][i]
    Image.fromarray(out, "RGBA").save(ROOT + "/assets/scaling/tool_%s.png" % name)
    info[name] = (out.shape, int(left), tip_y)
print(info)
