"""ChatGPT로 만든 큰 마젠타 시트를 게임 크기로 줄이는 도구 (cut_senior).
실행: python3 tools/cut_senior.py <저장소 경로> [인자]  (cut_icons 는 <크기> <저장 폴더> 도 받음, 예: 20 assets/ui)
칸마다 가장 많이 쓰인 색을 골라 줄이므로 흐릿한 중간색이 생기지 않음."""
import sys, numpy as np
from PIL import Image
ROOT = sys.argv[1]
a = np.array(Image.open(ROOT + "/art_source/senior_dog_source.png").convert("RGBA"))
mag = (a[..., 0] > 150) & (a[..., 1] < 120) & (a[..., 2] > 150) & (np.abs(a[..., 0].astype(int) - a[..., 2].astype(int)) < 60)
a[mag] = 0
K = 0.133   # 원본 → 게임 배율 (강아지 걷기 폭 약 30px 에 맞춤)

def shrink(c):
    H = max(1, round(c.shape[0] * K)); W = max(1, round(c.shape[1] * K))
    sy = c.shape[0] / H; sx = c.shape[1] / W
    out = np.zeros((H, W, 4), np.uint8)
    for yy in range(H):
        for xx in range(W):
            blk = c[int(yy * sy):int((yy + 1) * sy), int(xx * sx):int((xx + 1) * sx)].reshape(-1, 4)
            op = blk[blk[:, 3] > 128]
            if len(op) * 2 < len(blk):
                continue
            q = op[:, :3] // 24
            keys, cnt = np.unique(q, axis=0, return_counts=True)
            k = keys[np.argmax(cnt)]
            out[yy, xx, :3] = op[(q == k).all(1)][:, :3].mean(0); out[yy, xx, 3] = 255
    return out

def place(img, size):
    # 바닥(발) 기준 아래 맞춤, 가로 가운데
    ys, xs = np.where(img[..., 3] > 0)
    img = img[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    canvas = np.zeros((size[1], size[0], 4), np.uint8)
    h, w = img.shape[:2]
    x0 = (size[0] - w) // 2
    canvas[size[1] - h:, x0:x0 + w] = img
    return canvas

sit = shrink(a[71:298, 51:239])
Image.fromarray(place(sit, (28, 32)), "RGBA").save(ROOT + "/assets/sprites/senior_pose_sit.png")
cols = [(25, 250), (298, 524), (570, 794), (840, 1063), (1109, 1335), (1381, 1606), (1651, 1876), (1922, 2147)]
for i, (x0, x1) in enumerate(cols):
    f = shrink(a[424 - 8:605, x0:x1 + 1])
    Image.fromarray(place(f, (34, 32)), "RGBA").save(ROOT + "/assets/sprites/senior_walk_side_%d.png" % (i + 1))
print("ok")
