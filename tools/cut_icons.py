"""ChatGPT로 만든 큰 마젠타 시트를 게임 크기로 줄이는 도구 (cut_icons).
실행: python3 tools/cut_icons.py <저장소 경로> [인자]  (cut_icons 는 <크기> <저장 폴더> 도 받음, 예: 20 assets/ui)
칸마다 가장 많이 쓰인 색을 골라 줄이므로 흐릿한 중간색이 생기지 않음."""
import sys, numpy as np
from PIL import Image
ROOT = sys.argv[1]; S = int(sys.argv[2]); OUTDIR = sys.argv[3]
a = np.array(Image.open(ROOT + "/art_source/upgrade_icons_source.png").convert("RGBA"))
mag = (a[..., 0] > 150) & (a[..., 1] < 120) & (a[..., 2] > 150) & (np.abs(a[..., 0].astype(int) - a[..., 2].astype(int)) < 60)
a[mag] = 0
cols = [(21, 268), (290, 537), (558, 806), (828, 1073), (1095, 1342), (1364, 1610), (1633, 1880), (1902, 2150)]
ids = ["scaler", "tip", "tool", "helper", "training", "hours", "waiting", "insurance"]
y0, y1 = 240, 490
for (x0, x1), name in zip(cols, ids):
    c = a[y0:y1 + 1, x0:x1 + 1]
    out = np.zeros((S, S, 4), np.uint8)
    sy = c.shape[0] / S; sx = c.shape[1] / S
    for yy in range(S):
        for xx in range(S):
            blk = c[int(yy * sy):int((yy + 1) * sy), int(xx * sx):int((xx + 1) * sx)].reshape(-1, 4)
            op = blk[blk[:, 3] > 128]
            if len(op) * 2 < len(blk):
                continue
            q = op[:, :3] // 24
            keys, cnt = np.unique(q, axis=0, return_counts=True)
            k = keys[np.argmax(cnt)]
            out[yy, xx, :3] = op[(q == k).all(1)][:, :3].mean(0); out[yy, xx, 3] = 255
    Image.fromarray(out, "RGBA").save("%s/upgrade_%s.png" % (OUTDIR, name))
