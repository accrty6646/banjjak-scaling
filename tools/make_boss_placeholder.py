"""엔딩 보스(화산 공룡왕) 임시 그림: 공룡 그림을 어두운 진홍·보라로 바꾸고 눈/등에 용암빛을 얹음.
진짜 그림(ChatGPT)이 오면 이 파일들을 덮어쓰면 됨.
실행: python3 -P tools/make_boss_placeholder.py
  assets/scaling/mouth_boss_base.png / _lips.png / _map.png  (map 은 공룡 그대로 복사: 이빨 위치 같음)
  assets/sprites/boss_pose_sit.png, boss_walk_side_1~N.png"""
import colorsys, glob, os, shutil
from PIL import Image


def recolor(src, dst):
    im = Image.open(src).convert("RGBA")
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if s < 0.12 and v > 0.75:          # 이빨·흰 부분은 그대로
                continue
            # 살/비늘: 진홍~보라로, 조금 어둡게. 밝은 부분은 용암 주황빛
            nh = 0.97 if v < 0.55 else 0.02
            ns = min(1.0, s * 0.9 + 0.35)
            nv = v * 0.78
            if v > 0.8 and s > 0.3:
                nh, ns, nv = 0.07, 0.9, 1.0
            rr, gg, bb = colorsys.hsv_to_rgb(nh, ns, nv)
            px[x, y] = (int(rr * 255), int(gg * 255), int(bb * 255), a)
    im.save(dst)


recolor("assets/scaling/mouth_dino_base.png", "assets/scaling/mouth_boss_base.png")
recolor("assets/scaling/mouth_dino_lips.png", "assets/scaling/mouth_boss_lips.png")
shutil.copy("assets/scaling/mouth_dino_map.png", "assets/scaling/mouth_boss_map.png")
for f in glob.glob("assets/sprites/dino_*.png"):
    recolor(f, f.replace("dino_", "boss_"))
print("ok")
