"""星际战舰里的声音（合成的，不用录音）：飞船低低的嗡鸣、通风口的气流声，都是首尾相接的循环。
用法：python art/scripts/ship_sounds.py game/assets/sounds/outside [只做哪几样...]
哪种窗外放哪几样、多大声，写在 data/scenery/space.json 的 sounds 里；换声音直接替换 outside 里同名的 ogg 也行。
"""
import sys, os
import numpy as np, soundfile as sf
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ambience import SR, band, loop, level, slow, pink

SEC = 60


def ship_hum():
    """船体深处的嗡鸣：几条低频（整数圈，接缝处不跳），两条略差一点的频率慢慢拍；底下一层很低的隆隆声"""
    rng = np.random.default_rng(31); n = SEC * SR; t = np.arange(n) / SR
    tone = np.zeros((n, 2))
    for f, a in [(55.0, 1.0), (110.0, 0.55), (110.25, 0.45), (165.0, 0.18), (220.5, 0.08)]:
        for c, ph in [(0, 0.0), (1, 0.7)]:
            tone[:, c] += a * np.sin(2 * np.pi * f * t + ph)
    tone *= (1 + 0.12 * slow(n, rng, 9))[:, None]
    m = n + 3 * SR
    rumble = np.stack([band(pink(m, rng), 30, 260), band(pink(m, rng), 30, 260)], 1)
    rumble = loop(rumble, SEC, 3.0)
    x = tone / np.abs(tone).max() * 0.6 + rumble / rumble.std() * 0.25
    return level(x, -16)


def ship_air():
    """通风口吹出来的气流：中高频的噪声，强弱慢慢起伏"""
    rng = np.random.default_rng(47); m = (SEC + 3) * SR
    x = np.stack([band(pink(m, rng), 250, 3200, .4), band(pink(m, rng), 250, 3200, .4)], 1)
    x = loop(x, SEC, 3.0)
    x *= (1 + 0.25 * slow(len(x), rng, 6))[:, None]
    return level(x, -24)


def alien_day():
    """异星丛林的白天：一声声往上、往下滑的鸟叫（带颤音、两个泛音），东一声西一声，底下一层很轻的林子声"""
    rng = np.random.default_rng(53); n = SEC * SR
    out = np.zeros((n + 2 * SR, 2))
    for _ in range(140):
        at = int(rng.uniform(0, SEC) * SR); dur = rng.uniform(0.12, 0.45); k = int(dur * SR); t = np.arange(k) / SR
        f0 = rng.uniform(900, 2600); f1 = f0 * rng.choice([0.55, 0.7, 1.4, 1.8])
        f = f0 + (f1 - f0) * (t / dur) ** rng.uniform(0.5, 2.0) + 40 * np.sin(2 * np.pi * rng.uniform(18, 40) * t)
        ph = 2 * np.pi * np.cumsum(f) / SR
        s = (np.sin(ph) + 0.3 * np.sin(2 * ph) + 0.12 * np.sin(3 * ph)) * np.sin(np.pi * t / dur) ** 1.5 * rng.uniform(0.3, 1.0)
        pan = rng.uniform(0.15, 0.85)
        out[at:at + k, 0] += s * (1 - pan); out[at:at + k, 1] += s * pan
    out[:2 * SR] += out[n:n + 2 * SR]; out = out[:n]                         # 尾巴折回开头，接缝听不出
    bed = loop(np.stack([band(pink(n + 3 * SR, rng), 400, 5000, .5), band(pink(n + 3 * SR, rng), 400, 5000, .5)], 1), SEC, 3.0)
    return level(out / np.abs(out).max() + bed / bed.std() * 0.05, -20)


def alien_night():
    """异星丛林的夜里：一阵阵柔和的“啵啵”脉冲（像会发光的虫子），偶尔几声玻璃一样的长音"""
    rng = np.random.default_rng(61); n = SEC * SR; t = np.arange(n) / SR
    out = np.zeros((n, 2))
    for c in range(2):
        for _ in range(3):                                                    # 几群虫子各有各的节拍，整数圈，接缝不跳
            rate = rng.integers(120, 240) / SEC; f = rng.uniform(500, 900)
            env = np.maximum(0, np.sin(2 * np.pi * rate * t + rng.uniform(0, 6))) ** 8 * (0.5 + 0.5 * np.sin(2 * np.pi * t / SEC * rng.integers(2, 6)))
            out[:, c] += np.sin(2 * np.pi * f * t) * env * 0.4
    for _ in range(18):
        at = int(rng.uniform(0, SEC - 3) * SR); k = int(2.5 * SR); tt = np.arange(k) / SR; f = rng.uniform(1200, 2400)
        s = np.sin(2 * np.pi * f * tt) * np.exp(-tt * 1.6) * 0.5; pan = rng.uniform(0.2, 0.8)
        out[at:at + k, 0] += s * (1 - pan); out[at:at + k, 1] += s * pan
    return level(out, -22)


def titan_wind():
    """泰坦的风：浓大气里低沉、慢慢起伏的风声"""
    rng = np.random.default_rng(67); m = (SEC + 3) * SR
    x = np.stack([band(pink(m, rng), 40, 700, .5), band(pink(m, rng), 40, 700, .5)], 1)
    x = loop(x, SEC, 3.0)
    x *= (0.8 + 0.4 * slow(len(x), rng, 7))[:, None]
    return level(x, -18)


ALL = dict(ship_hum=ship_hum, ship_air=ship_air, alien_day=alien_day, alien_night=alien_night, titan_wind=titan_wind)
if __name__ == "__main__":
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    for k in sys.argv[2:] or ALL:
        x = ALL[k]().astype("float32")
        with sf.SoundFile(os.path.join(out, k + ".ogg"), "w", SR, 2, format="OGG", subtype="VORBIS", compression_level=.62) as f:
            for i in range(0, len(x), 8192): f.write(x[i:i + 8192])
        print(k, f"{len(x) / SR:.0f} 秒，最高 {abs(x).max():.2f}，{os.path.getsize(os.path.join(out, k + '.ogg')) // 1024} KB")
