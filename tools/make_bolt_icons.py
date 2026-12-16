"""번개·보석·의뢰 업그레이드 임시 아이콘 (20x20). 나중에 그린 그림으로 바꿀 수 있음.
실행: python3 -P tools/make_bolt_icons.py
  upgrade_lightning.png  노란 번개 하나
  upgrade_bolt_power.png 굵은 번개 + 주황 테두리 + 작은 '+' 
  upgrade_bolt_chain.png 번개 두 개가 이어짐"""
from PIL import Image, ImageDraw
Y, W, O, N = (255, 230, 80, 255), (255, 255, 255, 255), (255, 150, 60, 255), (36, 42, 70, 255)
BOLT = [(11, 1), (5, 10), (9, 10), (6, 18), (15, 7), (11, 7), (14, 1)]


def bolt(d, off=(0, 0), s=1.0, fill=Y):
    pts = [(off[0] + x * s, off[1] + y * s) for x, y in BOLT]
    d.polygon(pts, fill=fill, outline=N)


for name in ["lightning", "bolt_power", "bolt_chain"]:
    im = Image.new("RGBA", (20, 20), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if name == "lightning":
        bolt(d)
        d.point([(12, 3), (8, 9)], fill=W)
    elif name == "bolt_power":
        bolt(d, (-1, 0), 1.0, O)
        bolt(d, (0, 1), 0.85, Y)
        d.line([(16, 14), (16, 18)], fill=W); d.line([(14, 16), (18, 16)], fill=W)
    else:
        bolt(d, (-3, -1), 0.7)
        bolt(d, (6, 6), 0.7)
        d.line([(9, 9), (11, 10)], fill=W)
    im.save("assets/ui/upgrade_%s.png" % name)

# 보석 치석: 갈색 치석 덩어리 위 하늘색 보석 / 중증 환자 의뢰: 편지 봉투 + 빨간 느낌표
C, B, R = (127, 246, 255, 255), (150, 95, 50, 255), (240, 80, 80, 255)
im = Image.new("RGBA", (20, 20), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.ellipse((2, 9, 17, 18), fill=B, outline=N)
d.polygon([(10, 2), (15, 7), (10, 14), (5, 7)], fill=C, outline=N)
d.line([(5, 7), (15, 7)], fill=N); d.point([(9, 4), (8, 5)], fill=W)
im.save("assets/ui/upgrade_gem.png")
im = Image.new("RGBA", (20, 20), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.rectangle((1, 5, 15, 16), fill=(240, 235, 220, 255), outline=N)
d.line([(1, 5), (8, 11), (15, 5)], fill=N)
d.rectangle((16, 2, 18, 11), fill=R); d.rectangle((16, 14, 18, 16), fill=R)
im.save("assets/ui/upgrade_referral.png")
print("ok")
