"""重建近战和落地的一次性音效。只用标准库，固定种子，44.1 kHz 单声道。"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parents[1] / "assets" / "audio" / "sfx"


def bake(name, seed, length, peak, low, tail, metal, cracks):
    rng = random.Random(seed)
    samples = []
    bass = body = edge = 0.0
    for i in range(round(length * RATE)):
        t = i / RATE
        # 将冲击拆成三条噪声带。高频只留在接触瞬间，落地则多留一点尘响。
        noise = rng.uniform(-1, 1)
        edge += 0.49 * (noise - edge)
        body += 0.13 * (edge - body)
        bass += 0.035 * (body - bass)
        thump = low * t + 2.1 * (1 - math.exp(-t / 0.012))
        value = (0.79 * math.sin(math.tau * thump) + 1.4 * bass) * math.exp(-t / tail)
        value += (body - bass) * 2.1 * math.exp(-t / (tail * 0.81))
        value += (edge - body) * 0.44 * math.exp(-t / (tail * 1.3))
        for delay, strength in cracks:
            x = t - delay
            if x < 0:
                continue
            snap = (noise - edge) * metal + (edge - body) * 1.6
            value += strength * snap * math.exp(-x / 0.007)
            value += strength * (body - bass) * math.exp(-x / 0.025)
        # 刃口碰撞后短促、不谐和的余振，收招拖长，落地去掉。
        for freq, weight in ((1274, 0.13), (2140, 0.09), (3761, 0.06)):
            phase = freq * (t + 0.0012 * (1 - math.exp(-t / 0.01)))
            value += metal * weight * math.sin(math.tau * phase) * math.exp(-t / (tail * 0.87))
        env = min(1.0, t / 0.00045, (length - t) / 0.035)
        samples.append(round(32767 * peak * env * math.tanh(value * 1.14)))
    with wave.open(str(OUT / f"impact_{name}.wav"), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", ""))
        wav.writeframes(struct.pack(f"<{len(samples)}h", *samples))


if __name__ == "__main__":
    bake("light", 46, 0.19, 0.56, 164, 0.026, 1.1, [(0, 0.90)])
    bake("heavy", 32, 0.32, 0.68, 101, 0.055, 0.78, [(0, 1.14), (0.018, 0.57)])
    bake("finish", 85, 0.54, 0.78, 68, 0.096, 0.83, [(0, 1.25), (0.011, 0.83), (0.048, 0.61)])
    bake("land", 14, 0.33, 0.52, 84, 0.055, 0, [(0, 0.6), (0.026, 0.44), (0.062, 0.24)])
