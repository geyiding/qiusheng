#!/usr/bin/env python3
"""生成 Demo 用的占位音频（纯标准库，无第三方依赖）。

输出到 assets/audio/：
  bgm_ocean.wav   12 秒无缝循环的海浪 + 风声环境音（16 kHz 单声道）
  sfx_click.wav   UI 点击
  sfx_throw.wav   抛钩破风声
  sfx_splash.wav  入水 / 出水水花
  sfx_pickup.wav  获得物品叮当
  sfx_quest.wav   任务完成上行琶音

正式版请替换为美术/音频外包的成品，文件名保持不变即可直接生效。
用法：python3 devtools/gen_placeholder_audio.py
"""
import math
import os
import random
import struct
import wave

RATE = 16000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")


def write_wav(name, samples):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    peak = max(1e-6, max(abs(s) for s in samples))
    gain = 0.89 / peak
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * gain)) * 32767)) for s in samples))
    print("wrote", path, len(samples) / RATE, "s")


def lowpass(samples, cutoff):
    rc = 1.0 / (2 * math.pi * cutoff)
    a = (1.0 / RATE) / (rc + 1.0 / RATE)
    out, y = [], 0.0
    for s in samples:
        y += a * (s - y)
        out.append(y)
    return out


def ocean_loop(seconds=12.0):
    n = int(RATE * seconds)
    rnd = random.Random(7)
    white = [rnd.uniform(-1, 1) for _ in range(n)]
    # 两层：低频浪涌 + 高频碎浪嘶声
    low = lowpass(lowpass(white, 380), 380)
    high = lowpass(white, 2600)
    out = []
    for i in range(n):
        t = i / RATE
        # 周期 6s / 4s / 3s 的涌浪包络（都能整除 12s，保证循环无缝）
        swell = 0.55 + 0.45 * math.sin(2 * math.pi * t / 6.0) ** 2
        crest = max(0.0, math.sin(2 * math.pi * t / 4.0 + 1.3)) ** 3
        wind = 0.5 + 0.5 * math.sin(2 * math.pi * t / 3.0 + 0.4)
        out.append(low[i] * swell * 1.6 + high[i] * (0.10 + 0.35 * crest) + high[i] * 0.04 * wind)
    # 首尾 0.25s 交叉淡化，消除接缝
    fade = int(RATE * 0.25)
    for i in range(fade):
        k = i / fade
        out[i] = out[i] * k + out[n - fade + i] * (1 - k)
    return out[: n - fade]


def env(n, attack, release_pow=2.0):
    a = max(1, int(RATE * attack))
    return [min(1.0, i / a) * (1 - i / n) ** release_pow for i in range(n)]


def click():
    n = int(RATE * 0.07)
    e = env(n, 0.002, 3)
    return [math.sin(2 * math.pi * (900 - 500 * i / n) * i / RATE) * e[i] for i in range(n)]


def throw():
    n = int(RATE * 0.28)
    rnd = random.Random(3)
    e = env(n, 0.06, 1.5)
    noise = [rnd.uniform(-1, 1) for _ in range(n)]
    out, y = [], 0.0
    for i in range(n):
        cutoff = 600 + 3000 * math.sin(math.pi * i / n)
        rc = 1.0 / (2 * math.pi * cutoff)
        a = (1.0 / RATE) / (rc + 1.0 / RATE)
        y += a * (noise[i] - y)
        out.append(y * e[i])
    return out


def splash():
    n = int(RATE * 0.45)
    rnd = random.Random(5)
    e = env(n, 0.004, 2.6)
    noise = lowpass([rnd.uniform(-1, 1) for _ in range(n)], 2200)
    bubble = [math.sin(2 * math.pi * (300 + 900 * (i / n)) * i / RATE) * 0.25 for i in range(n)]
    return [(noise[i] + bubble[i] * (1 - i / n)) * e[i] for i in range(n)]


def tone(freqs, dur, gap, decay=3.0):
    out = []
    for f in freqs:
        n = int(RATE * dur)
        e = env(n, 0.004, decay)
        for i in range(n):
            t = i / RATE
            s = math.sin(2 * math.pi * f * t) + 0.35 * math.sin(2 * math.pi * f * 2 * t) + 0.12 * math.sin(2 * math.pi * f * 3 * t)
            out.append(s * e[i])
        out.extend([0.0] * int(RATE * gap))
    return out


def pickup():
    a = tone([1046.5], 0.12, 0.0, 2.0)
    b = tone([1568.0], 0.30, 0.0, 2.5)
    return a + b


def quest():
    return tone([523.25, 659.25, 783.99, 1046.5], 0.16, 0.0, 1.8) + tone([1318.5], 0.5, 0.0, 2.2)


if __name__ == "__main__":
    write_wav("bgm_ocean.wav", ocean_loop())
    write_wav("sfx_click.wav", click())
    write_wav("sfx_throw.wav", throw())
    write_wav("sfx_splash.wav", splash())
    write_wav("sfx_pickup.wav", pickup())
    write_wav("sfx_quest.wav", quest())
