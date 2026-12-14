"""마인드맵 업그레이드 아이콘 시트 A, B 자르기 (art_source/upgrade_icons_{a,b}_source.png -> assets/ui/upgrade_<id>.png, 20x20).
실행: python3 -P tools/cut_icons_v2.py [크기=20]
타일은 자홍색이 아닌 큰 덩어리로 자동으로 찾고, 위에서 아래, 왼쪽에서 오른쪽 순서로 이름을 붙임."""
import sys, numpy as np
from PIL import Image
from scipy import ndimage
S = int(sys.argv[1]) if len(sys.argv) > 1 else 20
SHEETS = {
    "a": ["power", "range", "focus", "helper_power", "helper_range", "helper_tool", "softener", "thin", "research"],
    "b": ["coin_value", "lucky_coin", "tooth_bonus", "finish_bonus", "magnet", "auto_collect", "hospital", "unit"],
}
for sheet, ids in SHEETS.items():
    a = np.array(Image.open("art_source/upgrade_icons_%s_source.png" % sheet).convert("RGBA"))
    r, g, b = (a[..., i].astype(int) for i in range(3))
    mag = (r > 150) & (g < 120) & (b > 150) & (np.abs(r - b) < 60)
    a[mag] = 0
    lab, n = ndimage.label(ndimage.binary_opening(~mag, iterations=2))
    boxes = []
    for i, sl in enumerate(ndimage.find_objects(lab)):
        h, w = sl[0].stop - sl[0].start, sl[1].stop - sl[1].start
        if h > 100 and w > 100:
            boxes.append(sl)
    assert len(boxes) == len(ids), (sheet, len(boxes))
    rowh = max(s[0].stop - s[0].start for s in boxes)
    boxes.sort(key=lambda s: (round(s[0].start / rowh), s[1].start))
    for sl, name in zip(boxes, ids):
        c = a[sl].copy()
        side = max(c.shape[:2])
        sq = np.zeros((side, side, 4), np.uint8)
        oy, ox = (side - c.shape[0]) // 2, (side - c.shape[1]) // 2
        sq[oy:oy + c.shape[0], ox:ox + c.shape[1]] = c
        out = np.zeros((S, S, 4), np.uint8)
        st = side / S
        for yy in range(S):
            for xx in range(S):
                blk = sq[int(yy * st):int((yy + 1) * st), int(xx * st):int((xx + 1) * st)].reshape(-1, 4)
                op = blk[blk[:, 3] > 128]
                if len(op) * 2 < len(blk):
                    continue
                q = op[:, :3] // 24
                keys, cnt = np.unique(q, axis=0, return_counts=True)
                k = keys[np.argmax(cnt)]
                out[yy, xx, :3] = op[(q == k).all(1)][:, :3].mean(0); out[yy, xx, 3] = 255
        Image.fromarray(out, "RGBA").save("assets/ui/upgrade_%s.png" % name)
        print(sheet, name, c.shape[:2])
