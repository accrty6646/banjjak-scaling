"""치석 단계 1~4 타일 자르기 (art_source/tartar_stages_source.png -> assets/scaling/tartar_stage<단계>_<1~3>.png, 16x16).
실행: python3 tools/cut_tartar.py <저장소 경로>"""
import sys, numpy as np
from PIL import Image
ROOT = sys.argv[1]
a = np.array(Image.open(ROOT + "/art_source/tartar_stages_source.png").convert("RGBA"))
mag = (a[..., 0] > 150) & (a[..., 1] < 120) & (a[..., 2] > 150) & (np.abs(a[..., 0].astype(int) - a[..., 2].astype(int)) < 60)
a[mag] = 0
rows = [(117, 316), (451, 651), (786, 997), (1144, 1339)]
cols = [[(87, 317), (426, 662), (765, 982)], [(87, 325), (426, 656), (760, 1004)],
        [(87, 318), (426, 663), (760, 1003)], [(79, 314), (427, 661), (769, 1011)]]
S = 16
for r, (y0, y1) in enumerate(rows):
    for i, (x0, x1) in enumerate(cols[r]):
        c = a[y0:y1 + 1, x0:x1 + 1]
        k = (S - 1) / max(c.shape)      # 긴 쪽을 15px 로
        H = max(1, round(c.shape[0] * k)); W = max(1, round(c.shape[1] * k))
        sy = c.shape[0] / H; sx = c.shape[1] / W
        out = np.zeros((S, S, 4), np.uint8)
        oy = (S - H) // 2; ox = (S - W) // 2
        for yy in range(H):
            for xx in range(W):
                blk = c[int(yy * sy):int((yy + 1) * sy), int(xx * sx):int((xx + 1) * sx)].reshape(-1, 4)
                op = blk[blk[:, 3] > 128]
                if len(op) * 2 < len(blk):
                    continue
                q = op[:, :3] // 24
                keys, cnt = np.unique(q, axis=0, return_counts=True)
                kk = keys[np.argmax(cnt)]
                out[oy + yy, ox + xx, :3] = op[(q == kk).all(1)][:, :3].mean(0); out[oy + yy, ox + xx, 3] = 255
        Image.fromarray(out, "RGBA").save(ROOT + "/assets/scaling/tartar_stage%d_%d.png" % (r + 1, i + 1))
print("ok")
