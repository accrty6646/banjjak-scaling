"""손님 캐릭터 시트(앉은 모습 1 + 옆으로 걷기 8, 자홍 배경)를 게임 크기로 자름.
실행: python3 -P tools/cut_guest.py wolf panda dino
  입력: art_source/<id>_source.png  (윗줄 왼쪽에 앉은 모습, 아랫줄에 걷는 모습 8장)
  결과: assets/sprites/<id>_pose_sit.png, <id>_walk_side_1~8.png
칸마다 가장 많이 쓰인 색을 골라 줄이므로 흐릿한 중간색이 생기지 않음 (cut_senior.py 와 같은 방식).
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# 원본 → 게임 배율. 노령견 0.133 (걷기 폭 약 30px), 허스키 걷기 폭 약 46px
SCALE = {"wolf": 0.19, "panda": 0.2, "dino": 0.2, "mammoth": 0.2, "sabertooth": 0.21}


def shrink(c, k):
    H = max(1, round(c.shape[0] * k))
    W = max(1, round(c.shape[1] * k))
    sy = c.shape[0] / H
    sx = c.shape[1] / W
    out = np.zeros((H, W, 4), np.uint8)
    for yy in range(H):
        for xx in range(W):
            blk = c[int(yy * sy):int((yy + 1) * sy), int(xx * sx):int((xx + 1) * sx)].reshape(-1, 4)
            op = blk[blk[:, 3] > 128]
            if len(op) * 2 < len(blk):
                continue
            q = op[:, :3] // 24
            keys, cnt = np.unique(q, axis=0, return_counts=True)
            kk = keys[np.argmax(cnt)]
            out[yy, xx, :3] = op[(q == kk).all(1)][:, :3].mean(0)
            out[yy, xx, 3] = 255
    return out


def clean_pink(img):
    """원본에 섞여 있는 분홍(자홍 번짐) 점을 투명으로. 갈색, 주황 털은 파랑이 초록보다 작아서 남음"""
    r, g, b = (img[..., i].astype(int) for i in range(3))
    img[(img[..., 3] > 0) & (b > g + 25) & (r > 110), 3] = 0
    return img


def trim(img):
    ys, xs = np.where(img[..., 3] > 0)
    return img[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def place(img, size):
    """발 기준 아래 맞춤, 가로 가운데"""
    canvas = np.zeros((size[1], size[0], 4), np.uint8)
    h, w = img.shape[:2]
    x0 = (size[0] - w) // 2
    canvas[size[1] - h:, x0:x0 + w] = img
    return canvas


def cut(name):
    a = np.array(Image.open(os.path.join(ROOT, "art_source", "%s_source.png" % name)).convert("RGBA"))
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    mag = (r > 150) & (g < 120) & (b > 150) & (np.abs(r - b) < 60)
    a[mag] = 0
    body = ndi.binary_dilation(~mag, iterations=6)
    lab, n = ndi.label(body)
    boxes = [s for s in ndi.find_objects(lab) if (s[0].stop - s[0].start) * (s[1].stop - s[1].start) > 4000]
    mid = a.shape[0] * 0.45
    sit = [s for s in boxes if (s[0].start + s[0].stop) / 2 < mid]
    walk = sorted([s for s in boxes if (s[0].start + s[0].stop) / 2 >= mid], key=lambda s: s[1].start)
    assert len(sit) == 1 and len(walk) == 8, (name, len(sit), len(walk))
    k = SCALE.get(name, 0.18)
    sit_img = trim(clean_pink(shrink(a[sit[0]], k)))
    frames = [trim(clean_pink(shrink(a[s], k))) for s in walk]
    ws = (max(f.shape[1] for f in frames) + 2, max(f.shape[0] for f in frames) + 1)
    out = os.path.join(ROOT, "assets", "sprites")
    Image.fromarray(place(sit_img, (sit_img.shape[1] + 2, sit_img.shape[0] + 1)), "RGBA").save(os.path.join(out, "%s_pose_sit.png" % name))
    for i, f in enumerate(frames):
        Image.fromarray(place(f, ws), "RGBA").save(os.path.join(out, "%s_walk_side_%d.png" % (name, i + 1)))
    print(name, "앉기", sit_img.shape[1::-1], "걷기 칸", ws)


if __name__ == "__main__":
    for nm in sys.argv[1:] or ["wolf", "panda", "mammoth", "sabertooth", "dino"]:
        cut(nm)
