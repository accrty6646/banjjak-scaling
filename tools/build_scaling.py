"""스케일링 미니게임 그림/소리 만들기.  실행: python3 tools/build_scaling.py

1) art_source/scaler_source.png      -> assets/scaling/scaler_1~4.png(손잡이, 1=정지 2~4=진동), spray_1~4, unit, icon
2) art_source/scaling_fx_source.png  -> tartar_1~9(무름3/중간3/단단3), crumble_1~5, sparkle_1~5, inflam_1~4, damage_1~4, warn_*
3) 입 그림 (강아지 dog / 고양이 cat):
   art_source/mouth_<종>_source.png 가 있으면 그 그림을 색으로 나눠 씀 (이빨=아이보리, 잇몸=분홍, 입술/털=갈색·크림, 입안=자주)
   없으면 같은 색 규칙으로 임시 입 그림을 코드로 그림.
   결과: mouth_<종>_base.png (입안+이빨+잇몸), mouth_<종>_lips.png (입술, 투명 배경), mouth_<종>_map.png (게임이 읽는 판정 지도)
   판정 지도: R = 종류(0 입안 / 85 이빨 / 170 잇몸), G = 이빨 번호*8, B = 이빨이면 잇몸까지, 잇몸이면 이빨까지 거리(px)*8
4) assets/audio/scaler_loop.wav : 스케일러 진동음 (반복 재생용 1초)
"""
import json
import math
import os
import random
import struct
import wave

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art_source")
OUT = os.path.join(ROOT, "assets", "scaling")
os.makedirs(OUT, exist_ok=True)
layout = {}


def keyed(name):
    a = np.array(Image.open(os.path.join(SRC, name)).convert("RGBA"))
    mag = (a[..., 0] > 200) & (a[..., 1] < 70) & (a[..., 2] > 200)
    a[mag] = 0
    return Image.fromarray(a, "RGBA")


def cut(img, box, name, cell=None):
    x0, y0, x1, y1 = box
    im = img.crop((x0, y0, x1, y1))
    bb = im.getbbox()
    if bb is None:
        return None
    im = im.crop(bb)
    if cell:
        out = Image.new("RGBA", (cell, cell))
        out.paste(im, ((cell - im.width) // 2, (cell - im.height) // 2))
        im = out
    im.save(os.path.join(OUT, name + ".png"))
    return im


# ---------------------------------------------------------------- 스케일러 시트
sc = keyed("scaler_source.png")
for i in range(4):
    im = sc.crop((100 * i, 0, 100 * i + 96, 24))
    bb = im.getbbox()
    im = im.crop((0, bb[1] - 1, 96, bb[3] + 1))
    im.save(os.path.join(OUT, "scaler_%d.png" % (i + 1)))
    if i == 0:
        a = np.array(im)[..., 3] > 0
        ys, xs = np.where(a)
        tip_x = int(xs.min())
        tip_y = int(round(ys[xs == tip_x].mean()))
        layout["scaler"] = {"size": [im.width, im.height], "tip": [tip_x, tip_y]}
for i in range(4):
    cut(sc, (34 * i, 28, 34 * i + 34, 60), "spray_%d" % (i + 1), 32)
cut(sc, (0, 62, 120, 136), "unit")
cut(sc, (122, 64, 150, 84), "icon")

# ---------------------------------------------------------------- 이펙트 시트
fx = keyed("scaling_fx_source.png")
for i in range(9):
    cut(fx, (20 * i, 0, 20 * i + 20, 18), "tartar_%d" % (i + 1), 16)
for i in range(5):
    cut(fx, (28 * i, 22, 28 * i + 28, 44), "crumble_%d" % (i + 1), 28)
for i in range(5):
    cut(fx, (36 * i, 46, 36 * i + 36, 82), "sparkle_%d" % (i + 1), 36)
for i in range(4):
    cut(fx, (36 * i, 84, 36 * i + 36, 118), "inflam_%d" % (i + 1), 36)
for i in range(4):
    cut(fx, (36 * i, 120, 36 * i + 36, 154), "damage_%d" % (i + 1), 36)
for name, box in (("warn_time", (0, 155, 26, 180)), ("warn_tooth", (28, 155, 54, 180)), ("warn_gum", (56, 155, 80, 180))):
    cut(fx, box, name)

# ---------------------------------------------------------------- 입 그림
INSIDE = [(107, 74, 90), (74, 48, 64)]
TOOTH = [(244, 246, 251), (232, 226, 208), (201, 194, 173)]
T_OUT = (138, 128, 112)
GUM = [(232, 160, 168), (212, 124, 136), (184, 92, 108)]
LIP_DOG = [(92, 74, 72), (59, 48, 54), (138, 112, 104)]
LIP_CAT = [(240, 217, 176), (217, 178, 122), (92, 74, 72)]

# 이빨: (가운데 x, 폭, 길이, 모양)  모양: inc=앞니 can=송곳니 pre=작은어금니(삼각) car=큰어금니(봉우리 2~3개) mol=뭉툭
SPECIES = {
    "dog": {
        "size": (520, 220), "upper_gum": 62, "lower_gum": 160, "lips": LIP_DOG,
        "upper": [(28, 11, 22, "inc"), (42, 12, 24, "inc"), (57, 13, 26, "inc"), (92, 24, 58, "can"), (150, 26, 24, "pre"),
                  (198, 30, 28, "pre"), (252, 34, 32, "pre"), (334, 70, 46, "car"), (418, 40, 26, "mol"), (466, 34, 22, "mol")],
        "lower": [(30, 11, 20, "inc"), (44, 12, 22, "inc"), (59, 12, 22, "inc"), (122, 22, 52, "can"), (176, 24, 22, "pre"),
                  (222, 28, 26, "pre"), (272, 32, 30, "pre"), (346, 62, 40, "car"), (424, 40, 26, "mol"), (472, 30, 20, "mol")],
    },
    "cat": {
        "size": (480, 220), "upper_gum": 64, "lower_gum": 158, "lips": LIP_CAT,
        "upper": [(30, 8, 14, "inc"), (41, 8, 15, "inc"), (52, 8, 15, "inc"), (90, 18, 60, "can"), (160, 18, 18, "pre"),
                  (220, 34, 30, "pre"), (310, 64, 40, "car"), (392, 22, 14, "mol")],
        "lower": [(32, 7, 12, "inc"), (42, 7, 12, "inc"), (52, 7, 12, "inc"), (118, 16, 50, "can"), (200, 30, 28, "pre"),
                  (262, 32, 30, "pre"), (338, 56, 38, "car")],
    },
}


def tooth_poly(cx, w, length, kind, gum_y, up):
    """이빨 외곽선 (잇몸 안쪽 뿌리 8px 포함). up=True 면 위턱(아래로 자람)"""
    s = 1 if up else -1
    root = gum_y - s * 8
    hw = w / 2.0
    tip = gum_y + s * length
    if kind == "inc":
        pts = [(cx - hw, root), (cx + hw, root), (cx + hw * 0.9, tip - s * 3), (cx + hw * 0.4, tip), (cx - hw * 0.4, tip), (cx - hw * 0.9, tip - s * 3)]
    elif kind == "can":
        pts = [(cx - hw, root), (cx + hw, root), (cx + hw * 0.85, gum_y + s * length * 0.45), (cx + hw * 0.2, tip - s * 2),
               (cx - hw * 0.05, tip), (cx - hw * 0.35, gum_y + s * length * 0.7), (cx - hw * 0.8, gum_y + s * length * 0.3)]
    elif kind == "pre":
        pts = [(cx - hw, root), (cx + hw, root), (cx + hw, gum_y + s * 4), (cx + hw * 0.45, gum_y + s * length * 0.55),
               (cx + hw * 0.1, tip), (cx - hw * 0.25, gum_y + s * length * 0.7), (cx - hw * 0.6, gum_y + s * length * 0.5), (cx - hw, gum_y + s * 4)]
    elif kind == "car":
        pts = [(cx - hw, root), (cx + hw, root), (cx + hw, gum_y + s * 6), (cx + hw * 0.55, gum_y + s * length * 0.55),
               (cx + hw * 0.3, gum_y + s * length * 0.45), (cx + hw * 0.05, tip), (cx - hw * 0.25, gum_y + s * length * 0.6),
               (cx - hw * 0.45, gum_y + s * length * 0.75), (cx - hw * 0.7, gum_y + s * length * 0.45), (cx - hw, gum_y + s * 6)]
    else:
        pts = [(cx - hw, root), (cx + hw, root), (cx + hw, gum_y + s * length * 0.6), (cx + hw * 0.5, tip),
               (cx - hw * 0.5, tip), (cx - hw, gum_y + s * length * 0.6)]
    return pts


def placeholder(name, sp):
    W, H = sp["size"]
    rng = random.Random(7)
    base = Image.new("RGB", (W, H), INSIDE[0])
    d = ImageDraw.Draw(base)
    cls = Image.new("L", (W, H), 0)
    dc = ImageDraw.Draw(cls)
    idx = Image.new("L", (W, H), 0)
    di = ImageDraw.Draw(idx)
    # 입안 아래쪽 혀 그림자
    d.ellipse((60, H * 0.42, W - 30, H * 0.78), fill=INSIDE[1])
    ug, lg = sp["upper_gum"], sp["lower_gum"]
    # 이빨
    n = 0
    for row, gum_y, up in (("upper", ug, True), ("lower", lg, False)):
        for cx, w, ln, kind in sp[row]:
            n += 1
            pts = tooth_poly(cx, w * 1.1, ln * 1.25, kind, gum_y, up)
            d.polygon(pts, fill=TOOTH[0], outline=T_OUT)
            # 그늘: 오른쪽 절반을 한 단계 어둡게
            shade = [(x if x < cx else x, y) for x, y in pts]
            m = Image.new("L", (W, H), 0)
            ImageDraw.Draw(m).polygon(pts, fill=255)
            arr = np.array(base)
            mm = np.array(m) > 0
            xs = np.arange(W)[None, :].repeat(H, 0)
            arr[mm & (xs > cx + w * 0.15)] = TOOTH[1]
            arr[mm & (xs > cx + w * 0.38)] = TOOTH[2]
            base = Image.fromarray(arr)
            d = ImageDraw.Draw(base)
            d.polygon(pts, outline=T_OUT)
            dc.polygon(pts, fill=85)
            di.polygon(pts, fill=n * 8)
    # 잇몸 띠 (이빨 뿌리를 덮으며 이빨 사이로 살짝 내려오는 물결 모양)
    for gum_y, up in ((ug, True), (lg, False)):
        s = 1 if up else -1
        pts = []
        for x in range(0, W + 1, 4):
            wave_ = 3 + 2 * math.sin(x * 0.19) + rng.random()
            pts.append((x, gum_y + s * wave_))
        far = 0 if up else H
        poly = [(0, far)] + pts + [(W, far)]
        d.polygon(poly, fill=GUM[0])
        dc.polygon(poly, fill=170)
        di.polygon(poly, fill=0)
        # 잇몸 그늘선 / 반짝임
        d.line(pts, fill=GUM[2], width=1)
        d.line([(x, y - s * 3) for x, y in pts], fill=GUM[1], width=1)
        for _ in range(14):
            x = rng.randrange(10, W - 10)
            y = gum_y - s * rng.randrange(8, 26)
            d.line([(x, y), (x + rng.randrange(3, 8), y)], fill=GUM[1])
    # 입술 / 털 (위, 아래, 오른쪽 볼) - 별도 그림
    lips = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dl = ImageDraw.Draw(lips)
    L = sp["lips"]
    top = [(0, 0)] + [(x, 14 + 6 * math.sin(x / W * math.pi) + (x / W) ** 2 * 26) for x in range(0, W + 1, 8)] + [(W, 0)]
    bot = [(0, H)] + [(x, H - 14 - 6 * math.sin(x / W * math.pi) - (x / W) ** 2 * 28) for x in range(0, W + 1, 8)] + [(W, H)]
    cheek = [(W, 0), (W - 50, 40), (W - 74, H * 0.5), (W - 50, H - 40), (W, H)]
    for poly in (top, bot, cheek):
        dl.polygon(poly, fill=L[0] + (255,))
    # 입술 가장자리 진한 선 + 털 결
    la = np.array(lips)
    edge = (la[..., 3] > 0) & ~ndi.binary_erosion(la[..., 3] > 0, iterations=2)
    la[edge & ~((np.indices((H, W))[1] == 0) | (np.indices((H, W))[1] == W - 1))] = L[2] + (255,)
    lips = Image.fromarray(la)
    dl = ImageDraw.Draw(lips)
    for _ in range(160):
        x = rng.randrange(0, W)
        y = rng.randrange(0, H)
        if la[y, x, 3] > 0 and not edge[y, x]:
            dl.line([(x, y), (x + 2, y + 1)], fill=L[1] + (255,))
    return base, lips, np.array(cls), np.array(idx)


def from_source(path):
    """AI 입 그림을 색으로 나눔 (그림이 프롬프트 팔레트 색을 그대로 씀).
    입 벌린 부분(이빨+잇몸+입안 색이 이어진 가장 큰 덩어리) 밖은 전부 입술/털/코 = 입술 그림.
    입술 밑 10px 까지는 숨은 잇몸(밑으로 들어가면 반투명하게 보임), 그보다 바깥은 판정 없음."""
    a = np.array(Image.open(path).convert("RGB")).astype(int)
    H, W = a.shape[:2]

    def has(cols):
        m = np.zeros((H, W), bool)
        for c in cols:
            m |= (abs(a[..., 0] - c[0]) < 7) & (abs(a[..., 1] - c[1]) < 7) & (abs(a[..., 2] - c[2]) < 7)
        return m

    mag = (a[..., 0] > 200) & (a[..., 1] < 70) & (a[..., 2] > 200)
    tooth = has(TOOTH)
    gum = has(GUM)
    inside = has(INSIDE)
    lab, n = ndi.label(tooth | gum | inside)
    sizes = ndi.sum(np.ones_like(lab), lab, range(1, n + 1))
    mouth = ndi.binary_fill_holes(lab == 1 + int(np.argmax(sizes)))
    tooth &= mouth
    gum &= mouth
    lip = ~mouth & ~mag
    hidden_gum = lip & (ndi.distance_transform_edt(~gum) <= 8)
    lab_t, nt = ndi.label(tooth)
    cls = np.zeros((H, W), np.uint8)
    cls[tooth] = 85
    cls[gum | hidden_gum] = 170
    idx = (np.minimum(lab_t, 31) * 8).astype(np.uint8)
    base = np.zeros((H, W, 4), np.uint8)
    base[..., :3] = a
    base[..., 3] = 255
    # 원본의 누런 그늘색(잇몸선을 따라 치석처럼 보임)을 푸른빛 도는 회백색으로 바꿈
    for src_c, dst_c in (((232, 226, 208), (222, 228, 238)), ((201, 194, 173), (178, 188, 204))):
        m = tooth & (abs(a[..., 0] - src_c[0]) < 7) & (abs(a[..., 1] - src_c[1]) < 7) & (abs(a[..., 2] - src_c[2]) < 7)
        base[m, :3] = dst_c
    base[hidden_gum, :3] = GUM[0]
    base[lip & ~hidden_gum, :3] = INSIDE[1]          # 입술 밑 더 바깥은 어두운 볼 안쪽 (반투명 창에서 밝게 튀지 않게)
    base[mag, 3] = 0
    lips = np.zeros((H, W, 4), np.uint8)
    lips[lip, :3] = a[lip]
    lips[lip, 3] = 255
    print(path, "이빨", nt, "개")
    return Image.fromarray(base, "RGBA"), Image.fromarray(lips, "RGBA"), cls, idx


for name, sp in SPECIES.items():
    src = os.path.join(SRC, "mouth_%s_source.png" % name)
    if os.path.exists(src):
        base, lips, cls, idx = from_source(src)
    else:
        base, lips, cls, idx = placeholder(name, sp)
    tooth = cls == 85
    gum = cls == 170
    dist = ndi.distance_transform_edt(~gum)                 # 이빨 픽셀: 잇몸까지 거리
    dist_t = ndi.distance_transform_edt(~tooth)             # 잇몸 픽셀: 이빨까지 거리 (치은 경계 판정용)
    dist_b = np.where(tooth, np.minimum(dist, 31) * 8, np.where(gum, np.minimum(dist_t, 31) * 8, 0)).astype(np.uint8)
    m = np.stack([cls, idx, dist_b], -1)
    base.save(os.path.join(OUT, "mouth_%s_base.png" % name))
    lips.save(os.path.join(OUT, "mouth_%s_lips.png" % name))
    Image.fromarray(m, "RGB").save(os.path.join(OUT, "mouth_%s_map.png" % name))
    # 이빨 중심 (반짝 이펙트 위치)
    centers = {}
    for t in range(1, int(idx.max() // 8) + 1):
        ys, xs = np.where(idx == t * 8)
        if len(xs):
            centers[t] = [int(xs.mean()), int(ys.mean())]
    layout["mouth_" + name] = {"size": list(base.size), "teeth": centers}

with open(os.path.join(OUT, "layout.json"), "w") as fh:
    json.dump(layout, fh, indent=1)
print(json.dumps(layout)[:400])

# ---------------------------------------------------------------- 스케일러 소리 (1초 반복)
RATE = 22050
frames = []
rng = random.Random(3)
for i in range(RATE):
    t = i / RATE
    v = 0.18 * math.sin(2 * math.pi * 1500 * t) + 0.08 * math.sin(2 * math.pi * 3000 * t) + 0.05 * math.sin(2 * math.pi * 250 * t)
    v *= 0.85 + 0.15 * math.sin(2 * math.pi * 30 * t)
    v += 0.04 * (rng.random() * 2 - 1)
    frames.append(int(max(-1, min(1, v)) * 32767 * 0.6))
os.makedirs(os.path.join(ROOT, "assets", "audio"), exist_ok=True)
with wave.open(os.path.join(ROOT, "assets", "audio", "scaler_loop.wav"), "w") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(b"".join(struct.pack("<h", f) for f in frames))

# ---------------------------------------------------------------- 치아 시간 UI 시트 (AI 그림, 큰 크기로 그려져서 줄여 씀)
if os.path.exists(os.path.join(SRC, "scaling_timer_source.png")):
    rgb = np.array(Image.open(os.path.join(SRC, "scaling_timer_source.png")).convert("RGB")).astype(int)
    magm = (rgb[..., 0] > 200) & (rgb[..., 1] < 80) & (rgb[..., 2] > 200)
    fgm = ndi.binary_erosion(~magm, iterations=2)
    near = ndi.distance_transform_edt(~fgm, return_distances=False, return_indices=True)
    rgb_f = rgb[near[0], near[1]].astype(np.uint8)

    def shrink(box, size):
        x0, y0, x1, y1 = box
        a_ = Image.fromarray((fgm[y0:y1, x0:x1] * 255).astype(np.uint8)).resize(size, Image.LANCZOS)
        c_ = Image.fromarray(rgb_f[y0:y1, x0:x1]).resize(size, Image.LANCZOS)
        o = np.array(c_.convert("RGBA"))
        o[..., 3] = np.where(np.array(a_) >= 128, 255, 0)
        return Image.fromarray(o, "RGBA")

    S_P = 150.0 / 1376.0
    shrink((80, 46, 1456, 311), (150, 29)).save(os.path.join(OUT, "timer_panel.png"))
    for i, (name, x) in enumerate((("empty", 458), ("mint", 594), ("yellow", 730), ("red", 865), ("white", 999))):
        shrink((x, 356, x + 80, 491), (7, 15)).save(os.path.join(OUT, "timer_cell_%s.png" % name))
    ring_x = [59, 241, 421, 602, 784, 965, 1147, 1328]
    for i, x in enumerate(ring_x):
        ring = shrink((x, 542, x + 152, 694), (24, 24))
        a_ = np.array(ring)
        # 민트 칸을 노랑/빨강으로 바꾼 버전도 만듦 (경고 구간)
        mint = (a_[..., 1] > 150) & (a_[..., 0] < 170) & (a_[..., 3] > 0)
        ring.save(os.path.join(OUT, "ring_mint_%d.png" % (i + 1)))
        for cname, col in (("yellow", (242, 209, 107)), ("red", (224, 90, 90))):
            b_ = a_.copy()
            b_[mint, :3] = col
            Image.fromarray(b_, "RGBA").save(os.path.join(OUT, "ring_%s_%d.png" % (cname, i + 1)))
    for name, x in (("clean", 392), ("warn", 671), ("cracked", 949)):
        shrink((x, 756, x + 195, 959), (16, 17)).save(os.path.join(OUT, "tooth_%s.png" % name))
    slots = [[round((356 - 80 + i * 67.93) * S_P, 2), round((106 - 46) * S_P, 2), round(58 * S_P, 2), round(142 * S_P, 2)] for i in range(15)]
    print("timer slots", slots[0], slots[-1], "icon slot", [round((152 - 80) * S_P, 1), round((95 - 46) * S_P, 1), round((313 - 152) * S_P, 1), round((262 - 95) * S_P, 1)])

# ---------------------------------------------------------------- 팁 2종 스케일러 (4프레임 x 2줄, 96px 칸)
if os.path.exists(os.path.join(SRC, "scaler_tips_source.png")):
    tips = keyed("scaler_tips_source.png")
    tip_pts = {}
    for row, name in ((0, "universal"), (1, "beaver")):
        for i in range(4):
            im = tips.crop((100 * i, 18 * row, 100 * i + 96, 18 * row + 18))
            im.save(os.path.join(OUT, "scaler_%s_%d.png" % (name, i + 1)))
            if i == 0:
                a = np.array(im)[..., 3] > 0
                lab, n = ndi.label(a)
                big = lab == 1 + int(np.argmax(ndi.sum(a, lab, range(1, n + 1))))   # 반짝 점 말고 본체
                ys, xs = np.where(big)
                tx = int(xs.min())
                tip_pts[name] = [tx, int(round(ys[xs <= tx + 1].mean()))]
    print("tip points", tip_pts)

# ---------------------------------------------------------------- 등급 배지 + 점수 막대 틀 (큰 AI 그림을 줄여 씀)
if os.path.exists(os.path.join(SRC, "scaling_grade_source.png")):
    g_rgb = np.array(Image.open(os.path.join(SRC, "scaling_grade_source.png")).convert("RGB")).astype(int)
    g_mag = (g_rgb[..., 0] > 190) & (g_rgb[..., 1] < 80) & (g_rgb[..., 2] > 190)
    g_fg = ndi.binary_erosion(~g_mag, iterations=2)
    g_near = ndi.distance_transform_edt(~g_fg, return_distances=False, return_indices=True)
    g_fill = g_rgb[g_near[0], g_near[1]].astype(np.uint8)

    def g_shrink(box, size):
        x0, y0, x1, y1 = box
        a_ = Image.fromarray((g_fg[y0:y1, x0:x1] * 255).astype(np.uint8)).resize(size, Image.LANCZOS)
        c_ = Image.fromarray(g_fill[y0:y1, x0:x1]).resize(size, Image.LANCZOS)
        o = np.array(c_.convert("RGBA"))
        o[..., 3] = np.where(np.array(a_) >= 128, 255, 0)
        return Image.fromarray(o, "RGBA")

    for name, box in (("s", (41, 38, 462, 453)), ("a", (475, 38, 892, 453)), ("b", (904, 38, 1320, 453)),
                      ("c", (1332, 38, 1745, 453)), ("f", (1758, 38, 2176, 453))):
        g_shrink(box, (56, 56)).save(os.path.join(OUT, "grade_%s.png" % name))
    g_shrink((28, 492, 2187, 669), (228, 19)).save(os.path.join(OUT, "score_bar_frame.png"))
    print("grade badges ok")
