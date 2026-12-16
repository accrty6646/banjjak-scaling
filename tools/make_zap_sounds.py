"""번개 스케일러 '지직' 소리 만들기 (임시, 나중에 녹음/생성 소리로 바꿀 수 있음).
실행: python3 -P tools/make_zap_sounds.py assets/audio
  zap_1~3.wav  짧은 전기 튀는 소리: 거친 잡음 펄스가 빠르게 끊기며(지지직) 끝에 높은 '틱'. 길이 약 0.18초, 세 가지 높이
  크기는 타격음과 같은 방법(RMS -15.5dBFS)으로 맞춤"""
import sys, wave, numpy as np

SR = 44100
out = sys.argv[1]
rng = np.random.default_rng(7)


def save(name, y, rms_db):
    y = y * (10 ** (rms_db / 20) / (np.sqrt((y ** 2).mean()) + 1e-12))
    pk = np.abs(y).max()
    if pk > 0.89:
        y = np.tanh(y / pk * 1.4) / np.tanh(1.4) * 0.89
    w = wave.open("%s/%s.wav" % (out, name), "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((np.clip(y, -1, 1) * 32767).astype("<i2").tobytes()); w.close()


def highpass(y, cut):
    Y = np.fft.rfft(y); f = np.fft.rfftfreq(len(y), 1 / SR)
    Y *= (f / cut) ** 2 / (1 + (f / cut) ** 2)
    return np.fft.irfft(Y, len(y))


for k, pitch in enumerate([1.0, 1.15, 0.88], 1):
    n = int(SR * 0.18)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    # 지지직: 25~60Hz 로 무작위하게 켜졌다 꺼지는 문
    gate = np.zeros(n)
    pos = 0
    while pos < n:
        on = int(SR * rng.uniform(0.002, 0.008)); off = int(SR * rng.uniform(0.004, 0.014) / pitch)
        gate[pos:pos + on] = rng.uniform(0.5, 1.0)
        pos += on + off
    buzz = np.sign(np.sin(2 * np.pi * 120 * pitch * t)) * 0.3       # 전기 웅 하는 바탕
    body = (noise * gate + buzz * gate) * np.exp(-t * 14)
    tick = np.sin(2 * np.pi * 3200 * pitch * t) * np.exp(-t * 90) * 0.6   # 처음 '틱'
    y = highpass(body + tick, 400 * pitch)
    save("zap_%d" % k, y, -15.5)
print("ok")
