import math
import os
import struct
import wave

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, "android", "app", "src", "main", "res", "raw")
ASSETS = os.path.join(ROOT, "assets", "sounds")
os.makedirs(RAW, exist_ok=True)
os.makedirs(ASSETS, exist_ok=True)


def write_tone(path: str, freqs: list[float], dur: float = 1.2, vol: float = 0.35, sr: int = 22050) -> None:
    n = int(sr * dur)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        frames = bytearray()
        for i in range(n):
            t = i / sr
            env = 1.0
            if t < 0.05:
                env = t / 0.05
            if t > dur - 0.08:
                env = max(0.0, (dur - t) / 0.08)
            if (t % 0.35) > 0.22:
                env *= 0.15
            sample = 0.0
            for f in freqs:
                sample += math.sin(2 * math.pi * f * t)
            sample = (sample / len(freqs)) * vol * env
            frames += struct.pack("<h", int(max(-1.0, min(1.0, sample)) * 32767))
        w.writeframes(frames)


tones = {
    "alarm_bright": [880.0, 1320.0],
    "alarm_soft": [523.25, 659.25],
    "alarm_pulse": [740.0, 980.0],
}

for name, freqs in tones.items():
    write_tone(os.path.join(RAW, f"{name}.wav"), freqs)
    write_tone(os.path.join(ASSETS, f"{name}.wav"), freqs)
    print("wrote", name)
