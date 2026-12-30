"""小动物敲键盘的声音：合成几个按键声（普通键、空格、回车）。换声音就改这里，或者直接替换 game/assets/sounds/keys 里的 wav。
用法：python art/scripts/keys.py game/assets/sounds/keys [试听.wav]
"""
import sys, os, wave
import numpy as np
SR = 32000


def band(x, lo, hi):
    n = len(x); f = np.fft.rfftfreq(n, 1 / SR)
    g = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * g, n)


def key(rng, body=1.0, click=1.0, low=1.0, sec=.06):
    """按下去的“嗒”：很短的一下高频噪声（塑料碰撞），跟着一点点低一些的“咚”（键帽到底），再弹回来一下小的"""
    n = int(sec * SR); t = np.arange(n) / SR
    tick = band(rng.normal(size=n), 2500, 9000) * np.exp(-t / .0025) * click
    f = rng.uniform(380, 520) * low
    thock = (np.sin(2 * np.pi * f * t) + .4 * np.sin(2 * np.pi * 2.7 * f * t)) * np.exp(-t / .012) * .45 * body
    x = tick + thock
    up = int(rng.uniform(.028, .040) * SR)                     # 松手：小一点、高一点
    if up < n:
        m = n - up; tu = np.arange(m) / SR
        x[up:] += band(rng.normal(size=m), 3500, 10000) * np.exp(-tu / .0018) * .35 * click
    x *= np.clip(t / .0003, 0, 1)
    return x / (abs(x).max() + 1e-9) * .8


def write(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    out = sys.argv[1]; os.makedirs(out, exist_ok=True); rng = np.random.default_rng(5); made = {}
    for i in range(6):
        made[f"k{i + 1}"] = key(rng, body=rng.uniform(.8, 1.2), click=rng.uniform(.8, 1.1), low=rng.uniform(.9, 1.15))
    made["space"] = key(rng, body=1.6, click=.7, low=.62, sec=.09)
    made["enter"] = key(rng, body=1.3, click=1.0, low=.8, sec=.08)
    for k, x in made.items():
        write(os.path.join(out, k + ".wav"), x)
    if len(sys.argv) > 2:                                       # 试听：一段随机敲出来的
        s = np.zeros(int(4 * SR)); at = 0
        names = [k for k in made if k.startswith("k")]
        while at < len(s) - SR // 5:
            k = "space" if rng.random() < .12 else "enter" if rng.random() < .03 else rng.choice(names)
            x = made[k]; s[at:at + len(x)] += x * rng.uniform(.7, 1.0)
            at += int(SR * (rng.uniform(.06, .16) if rng.random() < .9 else rng.uniform(.35, .8)))
        write(sys.argv[2], s / abs(s).max() * .8)
    print("做好了", ", ".join(made))
