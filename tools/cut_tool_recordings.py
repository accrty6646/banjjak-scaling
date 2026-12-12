"""녹음한 스케일러 작동음을 반복음으로 만듦. 지금은 원본 그대로 모드 (RAW = True): 보정 없이 전체 크기만 맞춤.
실행: python3 tools/cut_tool_recordings.py art_source/audio assets/audio
  초음파 (ultrasonic_recording.mp3 → tool_ultra_loop.wav)
    5.85초부터. 물 분사 쉬익 소리가 대부분이라 5kHz 위 -9dB, 10kHz 위 깎기, 1.8kHz 근처 +4dB 몸통감
  레이저 (laser_recording.mp3 → tool_laser_loop.wav)
    2.0초부터. 2.9~3.0kHz 삐 소리 -7dB, 6kHz 위 깎기, 400Hz 근처 +3dB 따뜻하게
  공통: 120Hz 아래 제거 → 크기 흔들림을 느리게 반쯤 고르게 → 끝 0.25초를 처음에 겹쳐 이음매 없앰 → RMS -17dBFS"""
import sys, subprocess, wave, numpy as np

SR = 44100
src_dir, dst_dir = sys.argv[1], sys.argv[2]


def db(x):
    return 10 ** (x / 20)


def bell(f, fc, gain_db, width_oct):
    return 1 + (db(gain_db) - 1) * np.exp(-((np.log2(np.maximum(f, 1) / fc)) ** 2) / (2 * (width_oct / 2) ** 2))


def ultra_eq(f):
    shelf = db(-9) + (1 - db(-9)) / (1 + (f / 5000) ** 2)
    return shelf / (1 + (f / 10000) ** 4) * bell(f, 1800, 4, 1.4)


def laser_eq(f):
    return bell(f, 2940, -7, 0.35) * bell(f, 400, 3, 1.5) / (1 + (f / 6000) ** 4)


def raw_eq(f):
    return np.ones_like(f)


# 사용자 요청: 음색 보정 없이 원본 그대로. 소리 나는 구간 전체를 쓰고, 이음매만 0.25초 겹쳐 이음.
# (보정판으로 되돌리려면 raw_eq 를 ultra_eq / laser_eq 로, 길이를 2.2초로)
JOBS = [("ultrasonic_recording.mp3", "tool_ultra_loop.wav", 1.30, 7.30, raw_eq),
        ("laser_recording.mp3", "tool_laser_loop.wav", 0.55, 3.75, raw_eq)]
XF = 0.25
RAW = True

for src, dst, start, LEN, eq in JOBS:
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", "%s/%s" % (src_dir, src), "-ac", "1", "-ar", str(SR),
                          "-f", "s16le", "-"], capture_output=True, check=True).stdout
    y = np.frombuffer(raw, "<i2") / 32768.0
    seg = y[int(start * SR): int((start + LEN + XF) * SR)].copy()
    S = np.fft.rfft(seg); f = np.fft.rfftfreq(len(seg), 1 / SR)
    if not RAW:
        hp = 1 / (1 + (120 / np.maximum(f, 1)) ** 4)
        seg = np.fft.irfft(S * eq(f) * hp, len(seg))
    # 크기 고르게 (원본 모드에서는 안 함)
    h = int(SR * 0.05)
    env = np.sqrt(np.convolve(seg ** 2, np.ones(h) / h, mode="same")) + 1e-6
    env = np.convolve(env, np.hanning(h * 4) / np.hanning(h * 4).sum(), mode="same")
    if not RAW:
        seg *= (np.median(env) / env) ** 0.5
    # 이음매 없는 반복
    n, x = int(LEN * SR), int(XF * SR)
    loop = seg[:n].copy()
    fade = np.sin(np.linspace(0, np.pi / 2, x)) ** 2
    loop[:x] = seg[:x] * fade + seg[n:n + x] * (1 - fade)
    loop *= db(-17) / np.sqrt((loop ** 2).mean())
    cap = 0.9 if RAW else 0.6
    if np.abs(loop).max() > cap:
        loop *= cap / np.abs(loop).max()
    w = wave.open("%s/%s" % (dst_dir, dst), "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((np.clip(loop, -1, 1) * 32767).astype("<i2").tobytes()); w.close()
    print(dst, "rms %.1f dB, peak %.2f" % (20 * np.log10(np.sqrt((loop ** 2).mean())), np.abs(loop).max()))
