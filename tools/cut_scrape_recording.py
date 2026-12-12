"""녹음(art_source/audio/scrape_recording.mp3)에서 긁는 소리 자르기.
먼저: ffmpeg -i art_source/audio/scrape_recording.mp3 -ac 1 -ar 44100 src.wav
실행: python3 tools/cut_scrape_recording.py src.wav <저장 폴더>
크고 고른 0.26초 구간 6개를 골라 모두 같은 크기(RMS -18dBFS), 같은 페이드로 맞춤. 평균에 가장 가까운 것을 rec_best 로."""
import wave, numpy as np, sys
src, outdir = sys.argv[1], sys.argv[2]
w = wave.open(src); sr = w.getframerate()
x = np.frombuffer(w.readframes(w.getnframes()), '<i2').astype(float) / 32768
# 저역 웅웅거림 제거 (150Hz 아래)
X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / sr)
X[f < 150] *= (f[f < 150] / 150) ** 2
x = np.fft.irfft(X, len(x))
L = int(sr * 0.26); hop = int(sr * 0.01)
cands = []
for s in range(0, len(x) - L, hop):
    seg = x[s:s + L]
    sub = seg[: (L // 10) * 10].reshape(10, -1)
    r = np.sqrt((sub ** 2).mean(1)) + 1e-9
    db = 20 * np.log10(r)
    cands.append((db.mean() - 2.0 * db.std(), s, db.mean(), db.std()))   # 크고 고른 구간
cands.sort(reverse=True)
picked = []
for score, s, m, sd in cands:
    if all(abs(s - p) > L * 1.2 for p in picked):
        picked.append(s)
    if len(picked) == 6:
        break
picked.sort()
TARGET = 10 ** (-18 / 20)    # 모두 같은 크기 (RMS -18 dBFS)
fade_in, fade_out = int(sr * 0.008), int(sr * 0.06)
segs = []
for k, s in enumerate(picked):
    seg = x[s:s + L].copy()
    seg *= TARGET / (np.sqrt((seg ** 2).mean()) + 1e-9)
    seg[:fade_in] *= np.linspace(0, 1, fade_in)
    seg[-fade_out:] *= np.linspace(1, 0, fade_out) ** 2
    pk = np.abs(seg).max()
    if pk > 0.89: seg *= 0.89 / pk
    segs.append(seg)
    print(k + 1, "from %.2fs" % (s / sr))
def save(p, y):
    o = wave.open(p, 'wb'); o.setnchannels(1); o.setsampwidth(2); o.setframerate(sr)
    o.writeframes((np.clip(y, -1, 1) * 32767).astype('<i2').tobytes()); o.close()
# 소리 결이 가장 '보통'인 것 = 평균 스펙트럼에 가장 가까운 것
specs = [np.abs(np.fft.rfft(s_)) for s_ in segs]
mean = np.mean(specs, 0)
best = int(np.argmin([np.linalg.norm(np.log(sp + 1e-6) - np.log(mean + 1e-6)) for sp in specs]))
print("best", best + 1)
for k, s_ in enumerate(segs):
    save("%s/rec_%d.wav" % (outdir, k + 1), s_)
save(outdir + "/rec_best.wav", segs[best])
def demo(clips, p):
    out = np.zeros(int(sr * 2.0))
    for k in range(6):
        c = clips[k % len(clips)]; i = int(k * sr / 3); c = c[: len(out) - i]
        out[i:i + len(c)] += c
    save(p, out)
demo([segs[best]], outdir + "/rec_best_2sec.wav")
demo(segs, outdir + "/rec_all6_2sec.wav")
