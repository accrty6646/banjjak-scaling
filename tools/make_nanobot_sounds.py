"""나노봇 분사기 작동음과 치석 깨지는 소리 만들기.
실행: python3 -P tools/make_nanobot_sounds.py assets/audio
  tool_nanobot_loop.wav  작동음: 작은 로봇 떼가 윙윙 (높고 가는 소리 여러 개가 조금씩 어긋나며 팔랑임 + 낮은 받침), 2초 반복
  hit_nano_1~3.wav       치석 깨지는 소리: 작은 로봇들이 '사각사각' 갉아 먹음 (아주 짧은 딸깍 3번 + 작은 반짝임), 세 가지 높이
  크기는 기존 소리와 같은 방법(RMS 맞춤)으로 맞춤
  nanobot_demo.wav       들어 보기용: 작동음 4초 위에 깨지는 소리를 섞은 것 (게임에서는 안 씀)"""
import sys, wave, numpy as np

SR = 44100
out = sys.argv[1]
rng = np.random.default_rng(11)


def save(name, y, rms_db, folder=None):
    # 기존 소리와 같은 방법으로 크기를 맞춤: 작동음 RMS -17dBFS (tools/cut_tool_recordings.py), 타격음 RMS -15.5dBFS (hit_ultra, hit_laser 와 같게)
    y = y * (10 ** (rms_db / 20) / (np.sqrt((y ** 2).mean()) + 1e-12))
    pk = np.abs(y).max()
    if pk > 0.89:                                  # 봉우리가 -1dB 를 넘으면 부드럽게 눌러 줌
        y = np.tanh(y / pk * 1.4) / np.tanh(1.4) * 0.89
    w = wave.open("%s/%s.wav" % (folder or out, name), "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((np.clip(y, -1, 1) * 32767).astype("<i2").tobytes()); w.close()
    return y


def lowpass(y, cut):
    Y = np.fft.rfft(y); f = np.fft.rfftfreq(len(y), 1 / SR)
    Y *= 1 / (1 + (f / cut) ** 4)
    return np.fft.irfft(Y, len(y))


# 작동음: 2초 반복 (주파수와 떨림이 모두 0.5Hz 배수라 끝과 처음이 이어짐)
n = SR * 2
t = np.arange(n) / SR
loop = np.zeros(n)
for i, f in enumerate([620.0, 643.5, 668.0, 701.5, 742.0, 780.5]):
    flutter = 0.55 + 0.45 * np.sin(2 * np.pi * (9.5 + i * 1.5) * t + i)      # 날갯짓처럼 팔랑임
    loop += np.sin(2 * np.pi * f * t + 0.4 * np.sin(2 * np.pi * 3.0 * t + i)) * flutter / (1 + i * 0.15)
loop += 0.9 * np.sin(2 * np.pi * 155.0 * t) * (0.8 + 0.2 * np.sin(2 * np.pi * 2.0 * t))   # 낮은 받침 (분사기 본체)
hiss = lowpass(rng.normal(0, 1, n), 5000) - lowpass(rng.normal(0, 1, n), 1500)
hiss[-3000:] = hiss[-3000:] * np.linspace(1, 0, 3000) + hiss[:3000] * np.linspace(0, 1, 3000)
loop = lowpass(loop + 0.12 * hiss, 3200)
loop = save("tool_nanobot_loop", loop, -17.0)


def hit_nano(f0):
    m = int(SR * 0.16); tt = np.arange(m) / SR
    y = np.zeros(m)
    for k, d in enumerate([0.0, 0.045, 0.09]):                               # 사각, 사각, 사각
        s = int(d * SR); seg = m - s; ts = np.arange(seg) / SR
        click = lowpass(rng.normal(0, 1, seg), 4500) * np.exp(-ts * 300)
        tick = np.sin(2 * np.pi * f0 * (1 + 0.1 * k) * ts) * np.exp(-ts * 120) * 0.5
        y[s:] += (click + tick) * (1.0 - 0.2 * k)
    y += np.sin(2 * np.pi * f0 * 2.5 * tt) * np.exp(-((tt - 0.11) ** 2) / 0.0004) * 0.25   # 끝에 작은 반짝
    y[:40] *= np.linspace(0, 1, 40)
    return y


hits = [save("hit_nano_%d" % (i + 1), hit_nano(f), -15.5) for i, f in enumerate([900.0, 1050.0, 1200.0])]

if len(sys.argv) > 2:
    demo = np.concatenate([loop, loop]) * 0.6
    for k, at in enumerate(np.arange(0.4, 3.8, 0.28)):
        h = hits[k % 3] * 0.8; s = int(at * SR)
        demo[s:s + len(h)] += h[:len(demo) - s]
    save("nanobot_demo", demo, -16.0, folder=sys.argv[2])
