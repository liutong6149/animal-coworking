"""山城小街的窗外声音：白天街上的车流（录音），偶尔远处按一下喇叭，隔一阵半山腰的轻轨开过去；夜里车少、远、闷，轻轨照样过。
录音是 OpenGameArt 上 IgnasD 的 "High traffic road sounds"（CC0），放在 art/sources/sounds/traffic_ignasd.ogg；喇叭和轻轨是合成的。
用法：python art/scripts/city_sounds.py game/assets/sounds/outside
"""
import sys, os
import numpy as np, soundfile as sf
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ambience import load, band, loop, SR      # 共用：读录音、滤波、做首尾相接的循环

SEC = 54


def level(x, rms):
    """把整段调到差不多的响度，大车过来时也不会一下冲太响"""
    e = np.concatenate([[0.0], np.cumsum((x ** 2).mean(1))]); h = SR // 2; i = np.arange(len(x)); lo = np.maximum(i - h, 0); hi = np.minimum(i + h, len(x))
    env = np.sqrt((e[hi] - e[lo]) / (hi - lo)) + 1e-4                  # 前后各半秒的平均响度
    g = np.clip(rms / env, 0.4, 2.5)[:, None]
    return x * g


def horn(t0, n, rng, far=1.0):
    """远处的一声喇叭：两个音叠在一起，短短的，被楼挡得有点闷"""
    out = np.zeros((n, 2)); d = rng.uniform(0.18, 0.45); k = int(d * SR); t = np.arange(k) / SR
    f = rng.choice([392.0, 440.0, 349.0]); s = np.sign(np.sin(2 * np.pi * f * t)) * 0.5 + np.sign(np.sin(2 * np.pi * f * 1.26 * t)) * 0.5
    env = np.minimum(1, t / 0.02) * np.minimum(1, (d - t) / 0.05)
    y = band((s * env)[:, None].repeat(2, 1), 200, 1400 / far) * 0.05 / far
    pan = rng.uniform(-0.6, 0.6); y[:, 0] *= 1 - pan * 0.5; y[:, 1] *= 1 + pan * 0.5
    a = int(t0 * SR); out[a:a + k] += y[:max(0, min(k, n - a))]
    if rng.random() < 0.5 and a + 2 * k + SR // 6 < n:          # 常常按两下
        b = a + k + SR // 6; out[b:b + k] += y
    return out


def rail(t0, n, rng, dur=9.0, loud=0.11):
    """半山腰的轻轨开过：低沉的隆隆声加一点电机的呜呜声，从一边慢慢过到另一边"""
    out = np.zeros((n, 2)); k = int(dur * SR); t = np.arange(k) / SR; u = t / dur
    noise = band(rng.standard_normal((k, 1)).repeat(2, 1) + 0.3 * rng.standard_normal((k, 2)), 40, 380)
    whine = np.sin(2 * np.pi * (620 + 60 * np.sin(np.pi * u)) * t)[:, None] * 0.05
    clack = np.zeros((k, 1)); step = int(0.42 * SR)
    for c in range(int(0.15 * SR), k, step):
        clack[c:c + 400, 0] += np.exp(-np.arange(min(400, k - c)) / 60) * 0.6
    body = noise * 0.9 + whine + band(clack.repeat(2, 1), 150, 1200)
    env = np.sin(np.pi * u) ** 2
    body *= (env * loud / (np.abs(body).max() + 1e-6))[:, None]
    body[:, 0] *= 1.2 - u; body[:, 1] *= 0.2 + u            # 从左往右
    a = int(t0 * SR); m = max(0, min(k, n - a)); out[a:a + m] += body[:m]
    return out


def main(out):
    rng = np.random.default_rng(11)
    src = load("traffic_ignasd.ogg")
    n = SEC * SR
    # 白天：车流去掉最刺耳的高音，调匀，前景再加几声喇叭和一趟轻轨
    day = level(band(src, 60, 6500), 0.08)
    day = loop(day, SEC)                                                      # 录音 60 秒，够做 54 秒的循环
    for t0 in rng.uniform(3, SEC - 4, 4):
        day += horn(t0, n, rng)
    day += rail(18.0, n, rng)
    # 夜里：同一条街，车少、远（更闷、更轻），偶尔一声远远的喇叭，轻轨照样过
    night = level(band(src, 50, 1500), 0.045)
    night = loop(np.roll(night, -3 * SR, axis=0), SEC)                        # 从另一处开始，和白天错开
    night += horn(rng.uniform(10, 40), n, rng, far=2.0)
    night += rail(30.0, n, rng, dur=11.0, loud=0.08)
    for name, x in (("city_day", day), ("city_night", night)):
        x = x / max(1e-6, np.abs(x).max()) * 0.8
        x = x.astype("float32")
        with sf.SoundFile(os.path.join(out, name + ".ogg"), "w", SR, 2, format="OGG", subtype="VORBIS", compression_level=.62) as f:
            for i in range(0, len(x), 8192): f.write(x[i:i + 8192])          # 一次写太多会让编码库崩掉（和 ambience.py 一样）
        print(name, f"{len(x) / SR:.0f} 秒", f"响度 {20 * np.log10(np.sqrt((x ** 2).mean())):.1f} dB")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "sounds", "outside"))
