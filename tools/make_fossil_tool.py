"""임시 '화석 발굴기'(치과용 미니 착암기) 도구 그림 96x14. 끝(정)은 왼쪽 가운데 (0, 7).
실행: python3 tools/make_fossil_tool.py assets/scaling/tool_fossil.png  (ChatGPT 그림이 오면 교체)"""
import sys
from PIL import Image
W, H = 96, 14
im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
px = im.load()
NAVY = (31, 34, 51, 255); STEEL = (169, 181, 199, 255); STEEL_D = (110, 120, 140, 255); STEEL_L = (220, 228, 240, 255)
ORANGE = (232, 140, 60, 255); ORANGE_D = (180, 96, 40, 255); YEL = (242, 209, 107, 255); BLACK = (24, 26, 36, 255)
def rect(x0, y0, x1, y1, c):
    for x in range(x0, x1):
        for y in range(y0, y1):
            if 0 <= x < W and 0 <= y < H: px[x, y] = c
# 정(끝): 가늘고 뾰족
for x in range(0, 14):
    h = 1 + x // 5
    rect(x, 7 - h // 2, x + 1, 7 + (h + 1) // 2, STEEL if x > 1 else STEEL_L)
rect(2, 6, 14, 7, STEEL_L)
# 정 고정 링
rect(14, 4, 18, 10, STEEL_D); rect(15, 4, 17, 5, STEEL_L)
# 몸통 (주황 공구)
rect(18, 2, 52, 12, ORANGE); rect(18, 2, 52, 4, YEL); rect(18, 10, 52, 12, ORANGE_D)
for x in range(22, 50, 5): rect(x, 5, x + 2, 9, ORANGE_D)       # 통풍구
# 손잡이
rect(52, 4, 90, 10, BLACK); rect(52, 4, 90, 5, (60, 64, 80, 255))
for x in range(56, 88, 4): rect(x, 5, x + 1, 10, (44, 48, 62, 255))
rect(90, 3, 94, 11, ORANGE_D)
# 테두리
src = im.copy(); sp = src.load()
for x in range(W):
    for y in range(H):
        if sp[x, y][3] == 0 and any(0 <= x + dx < W and 0 <= y + dy < H and sp[x + dx, y + dy][3] > 0 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            px[x, y] = NAVY
im.save(sys.argv[1])
print("ok")
