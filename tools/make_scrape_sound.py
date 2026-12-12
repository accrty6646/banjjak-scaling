"""수동 스케일러 긁는 소리 만들기. 실행: python3 tools/make_scrape_sound.py <저장 폴더>
A = 사각사각(가늘고 촘촘, 게임에서 씀 -> assets/audio/sfx_scrape.wav), B = 서걱서걱(굵고 거침 -> sfx_scrape_b.wav)."""
import numpy as np, wave, sys
sr = 44100
def hp(x, n=2):
    for _ in range(n): x = np.diff(x, prepend=0)
    return x
def bandish(x):
    x = hp(x, 2)
    k = np.ones(3) / 3
    return np.convolve(x, k, 'same')
def grains(dur, rate, seed, bright=1.0):
    rng = np.random.default_rng(seed)
    n = int(sr * dur); out = np.zeros(n)
    t = 0.0
    while t < dur:
        g = int(sr * rng.uniform(0.0015, 0.004))
        i = int(t * sr)
        if i + g >= n: break
        burst = rng.uniform(-1, 1, g) * np.hanning(g) * rng.uniform(0.4, 1.0)
        out[i:i + g] += burst
        t += 1.0 / (rate * rng.uniform(0.6, 1.4))
    out = bandish(out) * bright
    # 바탕의 가는 사르륵 잡음
    bed = bandish(rng.uniform(-1, 1, n)) * 0.12
    return out + bed
def env2(n, split=0.55):
    # "사" (부드럽게) + "각" (짧고 또렷)
    t = np.linspace(0, 1, n)
    a = np.exp(-((t - 0.22) / 0.16) ** 2) * 0.75
    b = np.exp(-((t - 0.70) / 0.10) ** 2) * 1.0
    return a + b
def make(dur, rate, seed):
    x = grains(dur, rate, seed)
    x *= env2(len(x))
    x *= np.minimum(1, np.arange(len(x)) / (sr * 0.004))
    x /= np.abs(x).max() + 1e-9
    return x * 0.8
def save(path, x):
    w = wave.open(path, 'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
    w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes()); w.close()
def demo(x, path, per_sec=3, secs=2.0):
    out = np.zeros(int(sr * secs))
    for k in range(int(per_sec * secs)):
        i = int(k * sr / per_sec); seg = x[: len(out) - i]
        out[i:i + len(seg)] += seg * np.random.default_rng(k).uniform(0.8, 1.0)
    save(path, out)
A = make(0.20, 260, 7)     # 사각사각 (가늘고 촘촘)
B = make(0.24, 150, 11)    # 서걱서걱 (조금 굵고 거침)
save(sys.argv[1] + '/A.wav', A); save(sys.argv[1] + '/B.wav', B)
demo(A, sys.argv[1] + '/A_2sec.wav'); demo(B, sys.argv[1] + '/B_2sec.wav')
