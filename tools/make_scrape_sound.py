"""수동 스케일러 긁는 소리 만들기 (사과 깎는 소리 느낌).
실행: python3 tools/make_scrape_sound.py <저장 폴더>
칼이 껍질을 미끄러지는 '스윽' (중간 톤 잡음) + 과육 섬유가 끊기는 촘촘한 '사각' 알갱이 + 살짝 촉촉한 물기.
게임은 apple1 -> assets/audio/sfx_scrape.wav, 조금 더 낮고 굵은 apple2 -> sfx_scrape_b.wav."""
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
