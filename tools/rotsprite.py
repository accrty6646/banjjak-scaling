"""RotSprite: 도트 그림을 깨짐 적게 돌리기 (Scale2x 세 번으로 8배 -> 돌리기 -> 8칸마다 하나 고르기).
rotsprite(img, tip, angle) -> (돌린 그림, 돌린 그림 안의 끝 좌표). angle 은 Godot 회전(rad)과 같은 뜻."""
import math
from PIL import Image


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
            C = s[x - 1, y] if x > 0 else P
            D = s[x, y + 1] if y < h - 1 else P
            e0 = C if (C == A and C != D and A != B) else P
            e1 = A if (A == B and A != C and B != D) else P
            e2 = C if (D == C and D != B and C != A) else P
            e3 = B if (B == D and B != A and D != C) else P
            o[2 * x, 2 * y], o[2 * x + 1, 2 * y], o[2 * x, 2 * y + 1], o[2 * x + 1, 2 * y + 1] = e0, e1, e2, e3
    return out


def rotsprite(img, tip, angle, pad=2):
    w, h = img.size
    base = Image.new("RGBA", (w + pad * 2, h + pad * 2))
    base.paste(img, (pad, pad))
    big = scale2x(scale2x(scale2x(base)))
    k = 8
    deg = math.degrees(-angle)               # PIL 은 반시계(+) = Godot 회전 -angle
    rot = big.rotate(deg, resample=Image.NEAREST, expand=True)
    out = Image.new("RGBA", (rot.width // k, rot.height // k))
    ro, oo = rot.load(), out.load()
    for y in range(out.height):
        for x in range(out.width):
            oo[x, y] = ro[x * k + k // 2, y * k + k // 2]
    bw, bh = big.size
    tx, ty = (tip[0] + pad + 0.5) * k - bw / 2, (tip[1] + pad + 0.5) * k - bh / 2
    a = math.radians(deg)
    rx = tx * math.cos(a) + ty * math.sin(a) + rot.width / 2
    ry = -tx * math.sin(a) + ty * math.cos(a) + rot.height / 2
    bbox = out.getbbox()
    return out.crop(bbox), (rx / k - bbox[0], ry / k - bbox[1])
