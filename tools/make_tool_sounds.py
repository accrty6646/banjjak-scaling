"""초음파, 레이저 작동음과 타격음 만들기 (귀가 편하도록 낮고 둥글게).
실행: python3 tools/make_tool_sounds.py assets/audio
  tool_ultra_synth_loop.wav  (안 씀, 녹음으로 교체: tools/cut_ultra_recording.py) 초음파 합성음: 맑은 이이잉 (1kHz 부드러운 사인 두 개 + 5도 위 반짝임 + 잔잔한 떨림 + 낮은 받침), 2초 반복
  tool_laser_synth_loop.wav  (안 씀, 녹음으로 교체) 레이저 합성음: 둥근 화음 코러스 + 낮게 오르내리는 작은 쉬이잉, 2초 반복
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
save("tool_ultra_synth_loop", lowpass(ultra + grit, 2500), 0.6)
# 레이저: 따뜻한 험 + 천천히 일렁이는 화음
laser = (np.sin(2 * np.pi * 90 * t) + 0.6 * np.sin(2 * np.pi * 135 * t) + 0.3 * np.sin(2 * np.pi * 180 * t)
         + 0.15 * np.sin(2 * np.pi * 270 * t + 0.5 * np.sin(2 * np.pi * 3 * t)))
laser *= 0.8 + 0.2 * np.sin(2 * np.pi * 2 * t)
save("tool_laser_synth_loop", lowpass(laser, 2000), 0.6)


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


# --- 2판 작동음 (귀가 편하게): 2초 반복, 모든 주파수가 0.5Hz 의 배수라 끝과 처음이 이어짐 ---
t2 = np.arange(SR * 2) / SR


def bandsweep(noise, centers, width):
    """잡음을 시간에 따라 움직이는 대역으로 거름 (짧은 조각마다 걸러 겹쳐 이음)"""
    n = len(noise); hop = 2048; win = np.hanning(hop * 2)
    out = np.zeros(n + hop * 2)
    padded = np.concatenate([noise, noise[: hop * 2]])
    for k, i in enumerate(range(0, n, hop)):
        seg = padded[i:i + hop * 2] * win
        S = np.fft.rfft(seg); f = np.fft.rfftfreq(len(seg), 1 / SR)
        c = centers[min(i, n - 1)]
        S *= np.exp(-((f - c) / width) ** 2)
        out[i:i + hop * 2] += np.fft.irfft(S, len(seg))
    out[:hop * 2] += out[n:n + hop * 2]      # 끝을 처음에 겹쳐 이음매 없앰
    return out[:n]


# 초음파: 맑은 '이이잉' (1,000Hz 대의 부드러운 사인 두 개가 살짝 어긋나 반짝이게) + 아주 작은 바람 + 낮은 받침
u = (np.sin(2 * np.pi * 1000 * t2) + np.sin(2 * np.pi * 1003.5 * t2)) * 0.35
u += np.sin(2 * np.pi * 1500 * t2 + 0.8 * np.sin(2 * np.pi * 6 * t2)) * 0.12      # 5도 위 반짝임
u *= 0.82 + 0.18 * np.sin(2 * np.pi * 40 * t2)                                     # 잔잔한 떨림 (초음파 느낌)
u += np.sin(2 * np.pi * 110 * t2) * 0.25 + np.sin(2 * np.pi * 220 * t2) * 0.1     # 낮은 받침
u += bandsweep(rng.normal(0, 1, len(t2)), np.full(len(t2), 3000.0), 1200) * 0.04
save("tool_ultra_synth_loop", lowpass(u, 4500), 0.55)
# 레이저 3판: 귀가 편한 '쉬이잉' (거슬리던 1~2kHz 바람을 낮추고 둥근 화음 위주로)
#   - 바람: 700~1,100Hz 사이를 2초에 한 번 천천히 오르내림, 작게
#   - 화음: A 장3화음(220, 277.5, 330Hz)을 0.5Hz 어긋난 쌍으로 겹쳐 잔잔한 코러스
#   - 반짝임: 660Hz 를 아주 작게, 숨쉬듯 커졌다 작아짐
centers = 900 + 200 * np.sin(2 * np.pi * 0.5 * t2)
shh = bandsweep(rng.normal(0, 1, len(t2)), centers, 350)
shh /= np.abs(shh).max() + 1e-9
pad = np.zeros_like(t2)
for f, a in ((220, 1.0), (277.5, 0.7), (330, 0.6)):
    pad += a * (np.sin(2 * np.pi * f * t2) + np.sin(2 * np.pi * (f + 0.5) * t2 + 1.0))
pad /= np.abs(pad).max() + 1e-9
shine = np.sin(2 * np.pi * 660 * t2) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.5 * t2 - np.pi / 2))
hum = np.sin(2 * np.pi * 110 * t2)
l2 = pad * 0.5 * (0.9 + 0.1 * np.sin(2 * np.pi * 1 * t2)) + shh * 0.18 + shine * 0.08 + hum * 0.2
save("tool_laser_synth_loop", lowpass(l2, 2500), 0.5)

for i, f0 in enumerate((180, 210, 240)):
    save("hit_ultra_%d" % (i + 1), hit_ultra(f0), 0.75)
for i, f0 in enumerate((260, 300, 340)):
    save("hit_laser_%d" % (i + 1), hit_laser(f0), 0.7)
print("ok")
