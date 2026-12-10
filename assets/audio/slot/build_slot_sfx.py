"""돈을 번 알림(`health_hud.gd`)과 튜토리얼(`tutorial.gd`)이 트는 효과음을 합성해 이 폴더에 WAV로 쓴다.
임시 소리라 녹음한 것으로 바꿔도 된다.

슬롯머신을 뺀 뒤 안 쓰는 tick, stop, lose, win은 지웠다. 난수를 쓰는 차례가 그때와 달라서,
다시 돌리면 lever와 jackpot이 저장소에 있는 것과 조금 다르게 나온다.

    python3 assets/audio/slot/build_slot_sfx.py
"""
import math, os, random, struct, wave

RATE = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
random.seed(11)


def tone(freq, seconds, volume=0.5, attack=0.004, decay=6.0, shape="sine", slide=0.0):
    out = []
    phase = 0.0
    count = int(RATE * seconds)
    for index in range(count):
        t = index / RATE
        f = freq * (1.0 + slide * t / max(seconds, 1e-6))
        phase += 2.0 * math.pi * f / RATE
        value = math.sin(phase)
        if shape == "square":
            value = 0.6 if value > 0 else -0.6
        elif shape == "bell":
            value = 0.7 * value + 0.3 * math.sin(phase * 2.76)
        envelope = min(t / attack, 1.0) * math.exp(-decay * t)
        out.append(value * envelope * volume)
    return out


def noise(seconds, volume=0.4, decay=30.0):
    return [(random.random() * 2.0 - 1.0) * volume * math.exp(-decay * i / RATE)
            for i in range(int(RATE * seconds))]


def mix(length, *layers):
    out = [0.0] * int(RATE * length)
    for start, samples in layers:
        offset = int(RATE * start)
        for index, value in enumerate(samples):
            if offset + index < len(out):
                out[offset + index] += value
    return out


def save(name, samples):
    peak = max(1e-6, max(abs(v) for v in samples))
    scale = min(1.0, 0.89 / peak)
    with wave.open(os.path.join(HERE, name), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes(b"".join(struct.pack("<h", int(v * scale * 32767)) for v in samples))


C5, E5, G5, C6, E6, G6, C7 = 523.25, 659.25, 783.99, 1046.5, 1318.5, 1567.98, 2093.0

# 레버를 당기는 소리.
save("lever.wav", mix(0.4, (0, noise(0.12, 0.3, 30)), (0.02, tone(240, 0.3, 0.5, 0.002, 14, slide=-0.6)),
                      (0.26, tone(120, 0.12, 0.6, 0.001, 30))))
# 짧게 딸랑.
save("win_small.wav", mix(0.5, (0, tone(E6, 0.2, 0.45, 0.002, 14, "bell")), (0.09, tone(G6, 0.4, 0.45, 0.002, 9, "bell"))))
# 팡파르 + 길게 쏟아지는 동전.
fanfare = []
for step, (start, note) in enumerate([(0.0, C5), (0.14, E5), (0.28, G5), (0.42, C6), (0.62, G5), (0.76, C6), (0.94, E6)]):
    fanfare.append((start, tone(note, 0.34, 0.42, 0.003, 5, "square")))
    fanfare.append((start, tone(note * 2, 0.34, 0.3, 0.003, 6, "bell")))
fanfare.append((1.12, tone(C6, 1.4, 0.42, 0.003, 2.2, "square")))
fanfare.append((1.12, tone(E6, 1.4, 0.34, 0.003, 2.2, "bell")))
fanfare.append((1.12, tone(G6, 1.4, 0.34, 0.003, 2.2, "bell")))
rain = [(0.9 + i * 0.05, tone(random.choice([C7, G6, E6 * 2, C7 * 1.19]), 0.1, 0.18, 0.001, 40, "bell")) for i in range(40)]
save("jackpot.wav", mix(3.1, *fanfare, *rain))
print("wrote", sorted(f for f in os.listdir(HERE) if f.endswith(".wav")))
