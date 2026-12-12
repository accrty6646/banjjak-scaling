"""수동 스케일러 긁는 소리 만들기 (사과 깎는 소리 느낌).
실행: python3 tools/make_scrape_sound.py <저장 폴더>
칼이 껍질을 미끄러지는 '스윽' (중간 톤 잡음) + 과육 섬유가 끊기는 촘촘한 '사각' 알갱이 + 살짝 촉촉한 물기.
게임은 peel1 -> assets/audio/sfx_scrape.wav. 연필 느낌 pencil1, pencil2 -> sfx_scrape_pencil1~2.wav (바꾸려면 sfx_scrape.wav 에 덮어쓰기)."""
import numpy as np, wave, sys

SR = 44100


def bandpass(x, center, width):
    # 주파수 영역에서 가우스 모양으로 걸러 냄 (center Hz 주변만 남김)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= np.exp(-((f - center) / width) ** 2)
    return np.fft.irfft(X, len(x))


def make(dur, center, crackle_rate, seed):
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR
    # 1) 슥: 중간 톤으로 걸러 낸 잡음, 칼이 지나가며 조금씩 높아짐
    slide = bandpass(rng.normal(0, 1, n), center, center * 0.45)
    slide *= 0.55 + 0.45 * (t / dur)
    # 2) 사각: 섬유가 끊기는 짧은 딱딱 소리 (불규칙하게 촘촘히)
    crack = np.zeros(n)
    pos = 0.0
    while pos < dur:
        i = int(pos * SR)
        g = int(SR * rng.uniform(0.0008, 0.0025))
        if i + g >= n:
            break
        crack[i:i + g] += rng.normal(0, 1, g) * np.hanning(g) * rng.uniform(0.3, 1.0) ** 2
        pos += 1.0 / (crackle_rate * rng.uniform(0.5, 1.5))
    crack = bandpass(crack, center * 1.5, center * 0.8)
    # 3) 촉촉함: 아주 낮게 깔리는 작은 물기 소리
    wet = bandpass(rng.normal(0, 1, n), 700, 300) * 0.25
    x = slide / (np.abs(slide).max() + 1e-9) * 0.5 + crack / (np.abs(crack).max() + 1e-9) * 0.9 + wet / (np.abs(wet).max() + 1e-9) * 0.15
    # 모양: 빠르게 시작 → 쭉 밀고 → 끝에서 톡 떨어짐
    env = np.minimum(1, t / 0.012) * np.where(t < dur * 0.8, 1.0, np.maximum(0, 1 - (t - dur * 0.8) / (dur * 0.2)))
    x *= env
    return x / (np.abs(x).max() + 1e-9) * 0.8


def make_peel(dur, center, stick_hz, density, seed):
    """껍질 벗기기: 칼이 걸렸다(stick) 미끄러졌다(slip)를 빠르게 반복.
    미끄러질 때마다 섬유가 우두둑 끊기는 짧은 알갱이가 몰려서 남 → '사각사각'."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR
    out = np.zeros(n)
    pos = 0.0
    while pos < dur:
        # 한 번 미끄러짐: 3~9ms 동안 알갱이 여러 개
        slip = rng.uniform(0.003, 0.009)
        amp = rng.uniform(0.5, 1.0)
        k = int(density * slip)
        for _ in range(max(1, k)):
            i = int((pos + rng.uniform(0, slip)) * SR)
            g = int(SR * rng.uniform(0.0004, 0.0016))
            if i + g >= n:
                continue
            out[i:i + g] += rng.normal(0, 1, g) * np.hanning(g) * amp * rng.uniform(0.3, 1.0)
        pos += 1.0 / (stick_hz * rng.uniform(0.7, 1.3))
    crisp = bandpass(out, center, center * 0.6)
    body = bandpass(out, center * 0.4, center * 0.25) * 0.6      # 과육의 아삭한 몸통
    hiss = bandpass(rng.normal(0, 1, n), center * 1.8, center) * 0.08   # 칼날이 스치는 바람
    x = crisp / (np.abs(crisp).max() + 1e-9) + body / (np.abs(body).max() + 1e-9) * 0.5 + hiss / (np.abs(hiss).max() + 1e-9) * 0.2
    env = np.minimum(1, t / 0.008) * (0.8 + 0.2 * np.sin(np.pi * t / dur)) * np.where(t < dur * 0.85, 1.0, np.maximum(0, 1 - (t - dur * 0.85) / (dur * 0.15)))
    x *= env
    return x / (np.abs(x).max() + 1e-9) * 0.8


def make_pencil(dur, grain_center, density, seed, soft=False):
    """연필로 글씨 쓰는 소리: 흑연이 종이 결을 긁는 마른 알갱이 잡음 + 책상에 울리는 낮은 몸통.
    획의 속도에 따라 소리 크기가 출렁임 (빨리 그을 때 커짐)."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR
    # 종이 결: 아주 촘촘한 마른 알갱이
    grit = np.zeros(n)
    m = int(density * dur)
    idx = rng.integers(0, n - 40, m)
    for i in idx:
        g = int(rng.integers(6, 30))
        grit[i:i + g] += rng.normal(0, 1, g) * np.hanning(g) * rng.uniform(0.2, 1.0)
    grit = bandpass(grit, grain_center, grain_center * (0.5 if soft else 0.7))
    body = bandpass(rng.normal(0, 1, n), 450 if soft else 600, 250) * (0.5 if soft else 0.35)
    x = grit / (np.abs(grit).max() + 1e-9) + body / (np.abs(body).max() + 1e-9) * 0.4
    # 획 속도: 시작에서 빨라졌다가 끝에서 느려짐 + 손떨림 같은 잔물결
    speed = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 0.6 * (0.85 + 0.15 * np.sin(2 * np.pi * 23 * t + rng.uniform(0, 6)))
    x *= speed * np.minimum(1, t / 0.006)
    return x / (np.abs(x).max() + 1e-9) * 0.8


def make_pencil_clear(dur, grain_center, density, seed, soft=False):
    """연필 소리 (선명한 판): 알갱이를 더 짧고 드물게, 크기 차이는 크게 해서 하나하나 또렷하게.
    바탕 잡음과 낮은 몸통은 줄이고, 3~6kHz 를 살짝 올려 귀에 잘 들리게."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR
    grit = np.zeros(n)
    m = int(density * dur)
    idx = np.sort(rng.integers(0, n - 20, m))
    for i in idx:
        g = int(rng.integers(3, 12))
        a = rng.uniform(0, 1) ** 3          # 대부분 작고 가끔 큰 알갱이 → 또렷한 사각
        grit[i:i + g] += rng.choice([-1, 1]) * np.hanning(g + 2)[1:-1] * a
    # 가끔 종이 결에 걸리는 '틱'
    for i in rng.integers(0, n - 60, int(dur * 25)):
        g = int(rng.integers(20, 50))
        grit[i:i + g] += rng.normal(0, 1, g) * np.hanning(g) * 0.8
    crisp = bandpass(grit, grain_center, grain_center * (0.55 if soft else 0.75))
    presence = bandpass(grit, 4500, 1200)
    body = bandpass(rng.normal(0, 1, n), 500 if soft else 650, 200)
    x = crisp / (np.abs(crisp).max() + 1e-9) + presence / (np.abs(presence).max() + 1e-9) * 0.5 \
        + body / (np.abs(body).max() + 1e-9) * (0.18 if soft else 0.1)
    speed = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 0.5 * (0.85 + 0.15 * np.sin(2 * np.pi * 23 * t + rng.uniform(0, 6)))
    x *= speed * np.minimum(1, t / 0.004)
    x = np.tanh(x / (np.abs(x).max() + 1e-9) * 1.6)   # 살짝 눌러서 작은 알갱이도 들리게
    return x / (np.abs(x).max() + 1e-9) * 0.85


def make_fountain(dur, nib_hz, slip_rate, seed, broad=False):
    """만년필을 귀 가까이서 듣는 소리: 금속 펜촉이 종이 위에서 아주 잘게 걸렸다 미끄러지며(stick-slip)
    펜촉이 살짝 울리는 '스릭'(좁은 대역) + 잉크로 젖어 부드러운 종이 마찰 + 가까이 들어서 생기는 따뜻한 저음."""
    rng = np.random.default_rng(seed)
    n = int(SR * dur)
    t = np.arange(n) / SR
    speed = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 0.5
    # stick-slip 충격: 속도가 빠를수록 촘촘
    imp = np.zeros(n)
    pos = 0.002
    while pos < dur:
        i = int(pos * SR)
        v = speed[min(i, n - 1)]
        imp[i] += rng.uniform(0.4, 1.0) * (0.4 + 0.6 * v)
        pos += 1.0 / (slip_rate * (0.4 + 0.8 * v) * rng.uniform(0.7, 1.3))
    nib = bandpass(imp, nib_hz, nib_hz * (0.12 if not broad else 0.2))          # 펜촉 울림 (스릭)
    nib2 = bandpass(imp, nib_hz * 1.9, nib_hz * 0.25)                            # 배음
    paper = bandpass(rng.normal(0, 1, n), 5200 if not broad else 3800, 2500) * speed   # 젖은 종이 마찰
    warm = bandpass(rng.normal(0, 1, n) * speed, 260, 120)                       # 가까이서 듣는 저음
    x = nib / (np.abs(nib).max() + 1e-9) + nib2 / (np.abs(nib2).max() + 1e-9) * 0.35 \
        + paper / (np.abs(paper).max() + 1e-9) * 0.35 + warm / (np.abs(warm).max() + 1e-9) * (0.35 if broad else 0.25)
    x *= np.minimum(1, t / 0.004) * (0.9 + 0.1 * np.sin(2 * np.pi * 17 * t))
    x = np.tanh(x / (np.abs(x).max() + 1e-9) * 1.3)
    return x / (np.abs(x).max() + 1e-9) * 0.85


def save(path, x):
    w = wave.open(path, "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    w.close()


def demo(x, path, per_sec=3, secs=2.0):
    out = np.zeros(int(SR * secs))
    for k in range(int(per_sec * secs)):
        i = int(k * SR / per_sec)
        seg = x[: len(out) - i]
        out[i:i + len(seg)] += seg * np.random.default_rng(k).uniform(0.85, 1.0)
    save(path, out)


if __name__ == "__main__":
    d = sys.argv[1]
    A1 = make(0.26, 2400, 520, 3)    # 사과 깎는 소리
    A2 = make(0.28, 1700, 420, 5)    # 조금 더 낮고 굵게
    save(d + "/apple1.wav", A1); save(d + "/apple2.wav", A2)
    demo(A1, d + "/apple1_2sec.wav"); demo(A2, d + "/apple2_2sec.wav")
    P1 = make_peel(0.30, 3800, 70, 1800, 21)   # 껍질 벗기기: 사각사각 (게임에서 씀)
    P2 = make_peel(0.30, 2800, 50, 1500, 22)   # 조금 더 낮고 아삭하게
    P3 = make_peel(0.30, 4500, 95, 2200, 23)   # 더 잘고 빠르게
    W1 = make_pencil(0.26, 4200, 9000, 31)              # 연필 HB: 또렷하게 사각
    W2 = make_pencil(0.28, 2600, 7000, 32, soft=True)   # 연필 4B: 부드럽고 낮게
    C1 = make_pencil_clear(0.26, 4000, 2600, 41)              # 연필 HB 선명
    C2 = make_pencil_clear(0.28, 2700, 2000, 42, soft=True)   # 연필 4B 선명
    for name, x in (("peel1", P1), ("peel2", P2), ("peel3", P3), ("pencil1", W1), ("pencil2", W2),
                    ("pencil1_clear", C1), ("pencil2_clear", C2),
                    ("fountain1", make_fountain(0.27, 3100, 650, 51)),              # 가는 펜촉 (F)
                    ("fountain2", make_fountain(0.29, 2300, 480, 52, broad=True))): # 굵은 펜촉 (M)
        save(d + "/%s.wav" % name, x)
        demo(x, d + "/%s_2sec.wav" % name)
