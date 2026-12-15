"""ChatGPT 입 그림(큰 원본, 자홍 배경)을 게임용 입 그림 3장으로 자름.

실행: python3 -P tools/cut_mouth.py husky
  입력: art_source/mouth_<종>_raw.png (아무 크기, 가로:세로 약 2.55:1)
  결과: assets/scaling/mouth_<종>_base.png, _lips.png, _map.png 와 layout.json 의 mouth_<종>
  판정 지도 형식은 build_scaling.py 와 같음:
    R = 종류(0 입안 / 85 이빨 / 170 잇몸), G = 이빨 번호*8, B = 잇몸(이빨)까지 거리*8
원본은 팔레트가 정해져 있지 않아서 색 범위로 나눔. 흰 털과 흰 이빨은 색이 같으므로
'잇몸+입안으로 둘러싸인 곳' 안의 밝은 색만 이빨로 봄.
"""
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art_source")
OUT = os.path.join(ROOT, "assets", "scaling")
SIZE = (560, 220)
GUM0 = (232, 160, 168)
INSIDE_DARK = (74, 48, 64)
MIN_RING = 0.35
MAX_AREA = {"mammoth": 12000}   # 매머드 어금니는 아주 큼
MIN_RING_BY = {"sabertooth": 0.25}   # 아래 앞니 첫 개는 입술 가장자리에 붙어 있음


def cut(name):
    im = Image.open(os.path.join(SRC, "mouth_%s_raw.png" % name)).convert("RGB")
    a = np.array(im).astype(int)          # 원본 크기에서 나눔 (테두리가 두꺼워 이빨이 잘 떨어짐)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    H, W = r.shape
    k = (W / SIZE[0]) * (H / SIZE[1])      # 넓이 비율

    mag = (r > 190) & (g < 90) & (b > 190)
    navy = (r + g + b < 150) & (b >= r)
    gum = (r > 215) & (g > 120) & (g < 205) & (b > 130) & (b < 215) & (r - g > 35)
    inside = (r > 55) & (r < 175) & (g < 115) & (b > 55) & (b < 160) & (r - g > 20)

    # 입안 = 잇몸+입안 색이 이어진 가장 큰 덩어리 (코는 따로 떨어져 있어 빠짐)
    # (잇몸과 입안 사이 남색 선은 살짝 메워서 한 덩어리로 봄)
    sc = W / SIZE[0]
    lab, n = ndi.label(ndi.binary_closing(gum | inside, iterations=int(3 * sc)))
    sizes = ndi.sum(np.ones_like(lab), lab, range(1, n + 1))
    main = (lab == 1 + int(np.argmax(sizes))) & (gum | inside)
    # 이빨 = 남색 테두리로 둘러싸인 밝은 조각 중 입안 바로 옆에 있는 것 (털은 크고 가장자리에 닿음)
    bright = ~mag & ~gum & (r + g + b > 480)
    lab_b, nb = ndi.label(bright)
    near = ndi.binary_dilation(main, iterations=int(4 * W / SIZE[0]))
    tooth = np.zeros_like(bright)
    for i in range(1, nb + 1):
        comp = lab_b == i
        area = comp.sum()
        ys, xs = np.where(comp)
        if area < 25 * k or area > MAX_AREA.get(name, 4000) * k or ys.min() == 0 or xs.min() == 0 or ys.max() == H - 1 or xs.max() == W - 1:
            continue
        if not (comp & near).any():
            continue
        # 둘레(테두리 바로 바깥)가 잇몸이나 입안이어야 이빨. 털 조각은 둘레가 털임
        sl = ndi.find_objects(comp.astype(int))[0]
        pad = int(5 * sc)
        y0, y1 = max(0, sl[0].start - pad), min(H, sl[0].stop + pad)
        x0, x1 = max(0, sl[1].start - pad), min(W, sl[1].stop + pad)
        c = comp[y0:y1, x0:x1]
        ring = ndi.binary_dilation(c, iterations=pad) & ~ndi.binary_dilation(c, iterations=int(2.5 * sc))
        frac = ((gum | inside)[y0:y1, x0:x1] & ring).sum() / max(1, ring.sum())
        if frac < MIN_RING_BY.get(name, MIN_RING):
            continue
        # 입꼬리의 가는 반달 하이라이트 같은 얇은 조각은 뺌
        if area / float(c.shape[0] * c.shape[1]) < 0.12 or min(sl[0].stop - sl[0].start, sl[1].stop - sl[1].start) < 4 * sc:
            continue
        tooth |= comp
    mouth = ndi.binary_fill_holes(ndi.binary_closing(main | tooth, iterations=int(2 * W / SIZE[0]))) & ~mag
    gum &= main
    inside &= main
    # 테두리(남색)는 가장 가까운 종류로 붙임
    known = tooth | gum | inside
    _, (iy, ix) = ndi.distance_transform_edt(~known, return_indices=True)
    lab_full, nf = ndi.label(tooth)       # 이빨 번호는 원본 크기에서 매김 (줄이면 앞니끼리 붙음)
    # 한 이빨이 선 때문에 둘로 나뉜 경우(머리와 드러난 뿌리) 합침: 가로로 겹치고 세로로 바로 붙은 조각
    boxes = ndi.find_objects(lab_full)
    parent = list(range(nf + 1))

    def root(i):
        while parent[i] != i:
            i = parent[i]
        return i
    for i in range(nf):
        for j in range(i + 1, nf):
            bi, bj = boxes[i], boxes[j]
            ox = min(bi[1].stop, bj[1].stop) - max(bi[1].start, bj[1].start)
            wmin = min(bi[1].stop - bi[1].start, bj[1].stop - bj[1].start)
            gap = max(bi[0].start, bj[0].start) - min(bi[0].stop, bj[0].stop)
            same_jaw = (bi[0].start + bi[0].stop < H) == (bj[0].start + bj[0].stop < H)
            if same_jaw and ox > 0.6 * wmin and gap < 6 * sc:
                parent[root(j + 1)] = root(i + 1)
    lab_full = np.array([root(i) for i in range(nf + 1)])[lab_full]
    out = mouth & navy
    add_t = out & tooth[iy, ix]
    lab_full[add_t] = lab_full[iy, ix][add_t]
    tooth |= add_t
    gum |= out & gum[iy, ix]
    # 게임 크기로 줄임 (가장 가까운 점)
    ys = ((np.arange(SIZE[1]) + 0.5) * H / SIZE[1]).astype(int)
    xs = ((np.arange(SIZE[0]) + 0.5) * W / SIZE[0]).astype(int)
    pick = np.ix_(ys, xs)
    a, mag, tooth, gum, inside, mouth, lab_full = a[pick], mag[pick], tooth[pick], gum[pick], inside[pick], mouth[pick], lab_full[pick]
    H, W = SIZE[1], SIZE[0]
    # 너무 작은 조각(반짝이 점 등)은 이빨에서 뺌
    ids = [i for i in np.unique(lab_full[tooth]) if (lab_full == i).sum() >= 25]
    tooth &= np.isin(lab_full, ids)
    lab_t = np.zeros_like(lab_full)
    for k, i in enumerate(ids):
        lab_t[tooth & (lab_full == i)] = k + 1
    nt = len(ids)
    # 이빨 번호: 위 줄 왼쪽부터, 그다음 아래 줄 (보기 쉽게)
    cents = ndi.center_of_mass(tooth, lab_t, range(1, nt + 1))
    mid = H * 0.5
    order = sorted(range(nt), key=lambda i: (cents[i][0] > mid, cents[i][1]))
    remap = np.zeros(nt + 1, int)
    for k, i in enumerate(order):
        remap[i + 1] = k + 1
    lab_t = remap[lab_t]

    lip = ~mouth & ~mag
    hidden_gum = lip & (ndi.distance_transform_edt(~gum) <= 8)
    cls = np.zeros((H, W), np.uint8)
    cls[tooth] = 85
    cls[gum | hidden_gum] = 170
    idx = (np.minimum(lab_t, 31) * 8).astype(np.uint8)

    base = np.zeros((H, W, 4), np.uint8)
    base[..., :3] = a
    base[..., 3] = 255
    base[hidden_gum, :3] = GUM0
    base[lip & ~hidden_gum, :3] = INSIDE_DARK
    base[mag, 3] = 0
    lips = np.zeros((H, W, 4), np.uint8)
    lips[lip, :3] = a[lip]
    lips[lip, 3] = 255
    fringe = lip & (a[..., 1] < 80) & (a[..., 0] > 110) & (a[..., 2] > 110)   # 자홍 배경이 번진 테두리
    lips[fringe, 3] = 0

    tooth_c = cls == 85
    gum_c = cls == 170
    dist = ndi.distance_transform_edt(~gum_c)
    dist_t = ndi.distance_transform_edt(~tooth_c)
    dist_b = np.where(tooth_c, np.minimum(dist, 31) * 8, np.where(gum_c, np.minimum(dist_t, 31) * 8, 0)).astype(np.uint8)
    Image.fromarray(base, "RGBA").save(os.path.join(OUT, "mouth_%s_base.png" % name))
    Image.fromarray(lips, "RGBA").save(os.path.join(OUT, "mouth_%s_lips.png" % name))
    Image.fromarray(np.stack([cls, idx, dist_b], -1), "RGB").save(os.path.join(OUT, "mouth_%s_map.png" % name))

    centers = {}
    for t in range(1, nt + 1):
        ys, xs = np.where(lab_t == t)
        if len(xs):
            centers[str(t)] = [int(xs.mean()), int(ys.mean())]
    path = os.path.join(OUT, "layout.json")
    layout = json.load(open(path))
    layout["mouth_" + name] = {"size": [W, H], "teeth": centers}
    with open(path, "w") as fh:
        json.dump(layout, fh, indent=1)
    up = sum(1 for c in centers.values() if c[1] <= mid)
    print(name, "이빨", nt, "개 (위", up, "/ 아래", nt - up, ")")


if __name__ == "__main__":
    for nm in sys.argv[1:] or ["husky"]:
        cut(nm)
