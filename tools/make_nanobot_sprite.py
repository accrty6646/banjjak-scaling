"""나노봇 분사기 도트 그림 (손으로 찍은 96x12) + 게임 각도로 미리 돌린 그림.
실행: python3 -P tools/make_nanobot_sprite.py
- assets/scaling/tool_nanobot.png      : 똑바로 놓인 그림 (해금 창, 동물보건사 도구에 씀)
- assets/scaling/tool_nanobot_rot.png  : 게임 각도(-0.55 rad)로 RotSprite 방식으로 돌린 그림 (도트가 덜 깨짐)
  끝 위치(돌린 그림 안 좌표)를 출력하니 clinic_scaling.gd 의 NANO_ROT_TIP 에 넣을 것.
디자인: 짙은 보라 메탈 몸통 + 무지개 홀로그램 줄 + 빛나는 민트 캡슐(안에 나노봇) + 금색 띠 + 3색 LED + 크롬 노즐."""
import math
from PIL import Image

W, H = 96, 12
TIP = (0, 6)
ANGLE = -0.55            # scripts/original/scaling_minigame.gd SCALER_ANGLE

C = {
    "o": (26, 21, 48), "d": (43, 35, 80), "m": (74, 58, 140), "h": (141, 123, 255), "s": (217, 210, 255),
    "c1": (240, 244, 252), "c2": (170, 179, 199), "c3": (109, 118, 144),
    "g1": (255, 214, 92), "g2": (201, 143, 42),
    "gl": (14, 59, 74), "gw": (78, 242, 224), "gb": (180, 255, 246),
    "pk": (255, 79, 163), "yl": (255, 225, 77), "wh": (255, 255, 255), "cb": (42, 42, 53),
}
HOLO = [(255, 110, 199), (255, 170, 120), (255, 232, 110), (140, 245, 170), (90, 220, 255), (150, 140, 255)]

img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
px = img.load()


def put(x, y, col):
    if 0 <= x < W and 0 <= y < H:
        px[x, y] = (*col, 255) if len(col) == 3 else col


def col_span(x, top, bot, shade):
    """세로 한 줄: 위 외곽선, 몸통 음영, 아래 외곽선"""
    put(x, top, C["o"])
    put(x, bot, C["o"])
    n = bot - top - 1
    for i in range(n):
        put(x, top + 1 + i, shade(i, n))


def body_shade(i, n):
    f = i / max(1, n - 1)
    if f < 0.12:
        return C["s"]
    if f < 0.35:
        return C["h"]
    if f < 0.7:
        return C["m"]
    return C["d"]


def chrome_shade(i, n):
    f = i / max(1, n - 1)
    return C["c1"] if f < 0.3 else (C["c2"] if f < 0.75 else C["c3"])


def gold_shade(i, n):
    f = i / max(1, n - 1)
    return C["g1"] if f < 0.55 else C["g2"]


# 1) 끝: 빛나는 민트 구슬 (x0~2)
for y in range(5, 8):
    put(0, y, C["gw"])
put(1, 5, C["gb"]); put(1, 6, C["wh"]); put(1, 7, C["gw"])
put(2, 5, C["o"]); put(2, 6, C["gw"]); put(2, 7, C["o"])
# 2) 크롬 노즐 (x3~15, 점점 굵어짐)
for x in range(3, 16):
    half = 1 + (x - 3) * 3 // 12           # 1 -> 4
    col_span(x, 6 - half - 1, 6 + half, chrome_shade)
# 노즐 끝 민트 링
for y in range(4, 9):
    if px[5, y][3]:
        put(5, y, C["gw"])
# 3) 금색 띠 (x16~17)
for x in (16, 17):
    col_span(x, 1, 10, gold_shade)
# 4) 몸통 (x18~69)
for x in range(18, 70):
    top, bot = 1, 10
    if x in (18, 69):
        top, bot = 2, 9
    col_span(x, top, bot, body_shade)
# 무지개 홀로그램 줄 (x20~39, 두 줄)
for x in range(20, 40):
    c = HOLO[((x - 20) // 3) % len(HOLO)]
    put(x, 4, c)
    put(x, 5, tuple(min(255, v + 30) for v in c))
# 반짝 별 (몸통 위)
for (x, y) in ((24, 2), (33, 3)):
    put(x, y, C["wh"])
# 캡슐 창 (x42~58, y3~8): 금테 + 빛나는 유리 + 안의 나노봇
for x in range(42, 59):
    for y in range(3, 9):
        edge = x in (42, 58) or y in (3, 8)
        put(x, y, C["g2"] if edge else C["gl"])
for x in range(43, 58):
    put(x, 4, C["gw"] if x % 2 else C["gb"])      # 유리 위쪽 빛
for x in range(43, 58):
    put(x, 7, (20, 120, 130))
for (x, y, c) in ((45, 6, "wh"), (48, 5, "pk"), (51, 6, "wh"), (54, 5, "yl"), (56, 6, "wh")):
    put(x, y, C[c])
put(43, 4, C["wh"])
# LED 3개 (x61, 64, 67)
for x, c in ((61, "pk"), (64, "gw"), (67, "yl")):
    put(x, 4, C[c]); put(x, 5, C[c]); put(x + 1, 4, C["wh"])
# 5) 금색 띠 (x70~71)
for x in (70, 71):
    col_span(x, 1, 10, gold_shade)
# 6) 손잡이 홈 (x72~82): 크롬 / 어두운 홈 번갈아
for x in range(72, 83):
    if (x - 72) % 3 == 2:
        col_span(x, 2, 9, lambda i, n: C["c3"])
    else:
        col_span(x, 2, 9, chrome_shade)
# 7) 끝 마개 (x83~86)
for x in range(83, 87):
    col_span(x, 3, 8, lambda i, n: C["m"] if i < n // 2 else C["d"])
put(84, 4, C["h"])
# 8) 줄 (x87~95)
for x in range(87, 96):
    put(x, 5, C["cb"]); put(x, 6, (20, 20, 28))

img.save("assets/scaling/tool_nanobot.png")


# ---- RotSprite: Scale2x 세 번(8배) -> 돌리기 -> 8칸마다 하나 고르기 ----
def scale2x(im):
    w, h = im.size
    s = im.load()
    out = Image.new("RGBA", (w * 2, h * 2))
    o = out.load()
    for y in range(h):
        for x in range(w):
            P = s[x, y]
            A = s[x, y - 1] if y > 0 else P
            B = s[x + 1, y] if x < w - 1 else P
            Cc = s[x - 1, y] if x > 0 else P
            D = s[x, y + 1] if y < h - 1 else P
            e0 = Cc if (Cc == A and Cc != D and A != B) else P
            e1 = A if (A == B and A != Cc and B != D) else P
            e2 = Cc if (D == Cc and D != B and Cc != A) else P
            e3 = B if (B == D and B != A and D != Cc) else P
            o[2 * x, 2 * y], o[2 * x + 1, 2 * y], o[2 * x, 2 * y + 1], o[2 * x + 1, 2 * y + 1] = e0, e1, e2, e3
    return out


PAD = 2
base = Image.new("RGBA", (W + PAD * 2, H + PAD * 2))
base.paste(img, (PAD, PAD))
big = scale2x(scale2x(scale2x(base)))
deg = math.degrees(-ANGLE)                # PIL 은 반시계(+) = 고도 회전 -ANGLE
rot = big.rotate(deg, resample=Image.NEAREST, expand=True)
k = 8
out = Image.new("RGBA", (rot.width // k, rot.height // k))
ro, oo = rot.load(), out.load()
for y in range(out.height):
    for x in range(out.width):
        oo[x, y] = ro[x * k + k // 2, y * k + k // 2]
# 끝 위치 계산: 원래 그림 좌표 -> 돌린 그림 좌표
bw, bh = big.size
cx, cy = bw / 2, bh / 2
tx, ty = (TIP[0] + PAD + 0.5) * k, (TIP[1] + PAD + 0.5) * k
a = math.radians(deg)
dx, dy = tx - cx, ty - cy
rx = dx * math.cos(a) + dy * math.sin(a) + rot.width / 2
ry = -dx * math.sin(a) + dy * math.cos(a) + rot.height / 2
bbox = out.getbbox()
out = out.crop(bbox)
tipx, tipy = rx / k - bbox[0], ry / k - bbox[1]
out.save("assets/scaling/tool_nanobot_rot.png")
print("rot size", out.size, "NANO_ROT_TIP", round(tipx, 1), round(tipy, 1))
