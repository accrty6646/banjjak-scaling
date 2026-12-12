"""초음파, 레이저 작동음과 타격음 만들기 (귀가 편하도록 낮고 둥글게).
실행: python3 tools/make_tool_sounds.py assets/audio
  tool_ultra_loop.wav  초음파 작동음: 낮은 모터 웅~ (110Hz 바탕 + 부드러운 배음, 4kHz 위는 거의 없음), 1초 반복
  tool_laser_loop.wav  레이저 작동음: 따뜻한 전자 험 (90Hz + 5도 위 화음 + 천천히 일렁임), 1초 반복
  hit_ultra_1~3.wav    초음파 타격음: '톡' (낮은 쿵 + 짧은 딸깍), 세 가지 높이
  hit_laser_1~3.wav    레이저 타격음: '퐁' 하고 터지는 부드러운 팝 + 작은 지직"""
import sys, wave, numpy as np

SR = 44100
out = sys.argv[1]
rng = np.random.default_rng(5)


def save(name, y, peak=0.8):
    y = y / (np.abs(y).max() + 1e-9) * peak
    w = wave.open("%s/%s.wav" % (out, name), "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((np.clip(y, -1, 1) * 32767).astype("<i2").tobytes()); w.close()


def lowpass(y, cut):
    Y = np.fft.rfft(y); f = np.fft.rfftfreq(len(y), 1 / SR)
    Y *= 1 / (1 + (f / cut) ** 4)
    return np.fft.irfft(Y, len(y))


t = np.arange(SR) / SR          # 1초 (주파수를 정수 Hz 로 해서 끝과 처음이 이어짐)
# 초음파: 낮은 모터 + 약간의 거친 질감 (높은 삐 소리 없음)
ultra = (np.sin(2 * np.pi * 110 * t) + 0.5 * np.sin(2 * np.pi * 220 * t) + 0.25 * np.sin(2 * np.pi * 330 * t)
         + 0.12 * np.sin(2 * np.pi * 440 * t))
ultra *= 0.85 + 0.15 * np.sin(2 * np.pi * 8 * t)
grit = lowpass(rng.normal(0, 1, SR), 1800) * 0.25
grit = np.roll(grit, 0); grit[-2000:] = grit[-2000:] * np.linspace(1, 0, 2000) + grit[:2000] * np.linspace(0, 1, 2000)
save("tool_ultra_loop", lowpass(ultra + grit, 2500), 0.6)
# 레이저: 따뜻한 험 + 천천히 일렁이는 화음
laser = (np.sin(2 * np.pi * 90 * t) + 0.6 * np.sin(2 * np.pi * 135 * t) + 0.3 * np.sin(2 * np.pi * 180 * t)
         + 0.15 * np.sin(2 * np.pi * 270 * t + 0.5 * np.sin(2 * np.pi * 3 * t)))
laser *= 0.8 + 0.2 * np.sin(2 * np.pi * 2 * t)
save("tool_laser_loop", lowpass(laser, 2000), 0.6)


def hit_ultra(f0):
    n = int(SR * 0.09); tt = np.arange(n) / SR
    thump = np.sin(2 * np.pi * f0 * tt * (1 - 0.35 * tt / tt[-1])) * np.exp(-tt * 45)     # 낮은 쿵
    click = lowpass(rng.normal(0, 1, n), 3500) * np.exp(-tt * 260) * 0.6                 # 짧은 딸깍
    y = thump + click
    y[:40] *= np.linspace(0, 1, 40)
    return y


def hit_laser(f0):
    n = int(SR * 0.12); tt = np.arange(n) / SR
    pop = np.sin(2 * np.pi * f0 * tt * (1 + 0.8 * tt / tt[-1])) * np.exp(-tt * 30)       # 퐁 (살짝 올라감)
    fizz = lowpass(rng.normal(0, 1, n), 3000) * np.exp(-tt * 60) * 0.35                 # 작은 지직
    y = pop + fizz
    y[:60] *= np.linspace(0, 1, 60)
    return y


for i, f0 in enumerate((180, 210, 240)):
    save("hit_ultra_%d" % (i + 1), hit_ultra(f0), 0.75)
for i, f0 in enumerate((260, 300, 340)):
    save("hit_laser_%d" % (i + 1), hit_laser(f0), 0.7)
print("ok")
