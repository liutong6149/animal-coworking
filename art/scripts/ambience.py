"""窗外的声音：把 art/sources/sounds 里的录音（都是 CC0）剪干净、做成首尾相接的循环；溪水、风、竹筒敲石头是合成的。
用法：python art/scripts/ambience.py game/assets/sounds/outside [只做哪几样...]
换声音：换掉 sources 里的录音重跑，或者直接替换 outside 里的 ogg。
"""
import sys, os
import numpy as np, soundfile as sf
SR = 44100
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sources", "sounds")


def load(name):
    x, sr = sf.read(os.path.join(SRC, name), dtype="float64", always_2d=True)
    if x.shape[1] == 1: x = np.repeat(x, 2, 1)
    if sr != SR:
        n = int(len(x) * SR / sr); X = np.fft.rfft(x, axis=0); Y = np.zeros((n // 2 + 1, 2), complex); k = min(len(X), len(Y)); Y[:k] = X[:k]
        x = np.fft.irfft(Y, n, axis=0) * n / len(x)
    return x


def band(x, lo=0, hi=1e9, soft=.25):
    """只留 lo 到 hi 之间的频率，边缘缓一点"""
    n = len(x); f = np.fft.rfftfreq(n, 1 / SR); g = np.ones(len(f))
    if lo > 0: g *= 1 / (1 + (lo / np.maximum(f, 1)) ** (2 / soft))
    if hi < SR: g *= 1 / (1 + (f / hi) ** (2 / soft))
    return np.fft.irfft(np.fft.rfft(x, axis=0) * (g[:, None] if x.ndim > 1 else g), n, axis=0)


def loop(x, sec, fade=2.0):
    """截成 sec 秒，尾巴叠进开头，听不出接缝"""
    n, k = int(sec * SR), int(fade * SR); assert len(x) >= n + k, (len(x) / SR, sec)
    t = np.linspace(0, np.pi / 2, k)[:, None]; y = x[:n].copy(); y[:k] = x[:k] * np.sin(t) + x[n:n + k] * np.cos(t)
    return y


def repeat(x, sec, fade=1.5):
    """短录音接成长的：一遍遍交叉着接"""
    k = int(fade * SR); step = len(x) - k; n = int(sec * SR); out = np.zeros((n + step + len(x), 2)); w = np.ones((len(x), 1)); t = np.linspace(0, np.pi / 2, k)[:, None]
    w[:k] = np.sin(t); w[-k:] = np.cos(t)
    for a in range(0, n + step, step): out[a:a + len(x)] += x * w
    return out[k:n + k]


def level(x, db):
    """响的部分调到 db；稀疏的声音按有声的那些时候算"""
    b = SR // 4; k = len(x) // b; r = np.sqrt((x[:k * b].reshape(k, b, 2) ** 2).mean((1, 2))); r = np.sqrt((r[r >= np.percentile(r, 60)] ** 2).mean())
    x = x * 10 ** (db / 20) / r
    return np.tanh(x / .9) * .9


def slow(n, rng, sec):
    """慢慢起伏的随机曲线，首尾相接，大小约 -1 到 1"""
    m = max(3, int(n / SR / sec)); p = rng.normal(size=m) * .6
    X = np.zeros(n // 2 + 1, complex); F = np.fft.rfft(p); X[:len(F)] = F
    return np.fft.irfft(X, n) * n / m


def pink(n, rng):
    f = np.fft.rfftfreq(n, 1 / SR); X = np.fft.rfft(rng.normal(size=n)) / np.sqrt(np.maximum(f, 20)); y = np.fft.irfft(X, n)
    return y / y.std()


def far(x, rng, wet=.5, hi=6000):
    """像从远处传来：高音少一点，带一点山谷里的回声"""
    n = int(1.6 * SR); t = np.arange(n) / SR; ir = rng.normal(size=(n, 2)) * np.exp(-t * 4.2)[:, None]; ir = band(ir, 300, 4200); ir /= np.sqrt((ir ** 2).sum(0))
    m = len(x) + n; y = np.fft.irfft(np.fft.rfft(x, m, axis=0) * np.fft.rfft(ir, m, axis=0), m, axis=0)
    d = np.zeros((m, 2)); d[:len(x)] = band(x, 0, hi)
    return d * (1 - wet) + y * wet


def birds():
    rng = np.random.default_rng(7); x = load("birds.ogg").mean(1); SEC = 96
    # 原录音里挑几句好听的：[从几秒, 到几秒, 多大声]；叫得太凶的不要
    says = [(0.0, 1.9, 1.0), (1.9, 3.3, .9), (5.0, 6.2, .9), (6.6, 7.6, .8), (9.8, 11.2, .9), (11.2, 12.4, .9), (17.7, 18.6, .8), (15.2, 16.2, .8)]
    out = np.zeros((SEC * SR, 2)); at = 1.5
    while at < SEC - .5:
        a, b, g = says[rng.integers(len(says))]; s = x[int(a * SR):int(b * SR)].copy(); k = int(.05 * SR); w = np.linspace(0, 1, k); s[:k] *= w; s[-k:] *= w[::-1]
        s /= np.sqrt((s ** 2).mean()) + 1e-6
        p = rng.uniform(.80, 1.02); s = np.interp(np.arange(0, len(s) - 1, p), np.arange(len(s)), s)
        away = rng.uniform(0, 1); pan = rng.uniform(.15, .85); y = far(np.stack([s * np.cos(pan * np.pi / 2), s * np.sin(pan * np.pi / 2)], 1), rng, .25 + .5 * away, 9000 - 5500 * away) * g * (1 - .72 * away)
        i = int(at * SR); idx = (np.arange(len(y)) + i) % len(out); out[idx] += y
        at += (b - a) / p + (rng.uniform(.3, 1.4) if rng.random() < .45 else rng.uniform(2.5, 7.5))
    air = np.stack([pink(len(out), rng) for _ in range(2)], 1); air = band(air, 180, 1400) * (1 + .5 * slow(len(out), rng, 9))[:, None]      # 一点点树叶声垫底
    return level(out + .035 * air, -22)


def crickets():
    rng = np.random.default_rng(3); a = band(load("crickets.mp3"), 1800); SEC = 66
    two = np.stack([np.interp(np.arange(0, len(a) - 1, .93), np.arange(len(a)), a[:, c]) for c in (1, 0)], 1)                                      # 第二只低一点，在另一边
    x = repeat(a, SEC, .6)[:SEC * SR]; y = repeat(two, SEC, .6)[:SEC * SR]
    v = (1 + .30 * slow(len(x), rng, 7))[:, None]; u = np.clip(.45 + .45 * slow(len(x), rng, 11), 0, 1)[:, None]
    return level(loop(np.concatenate([x * v + y * u * .6] * 2)[:int((SEC + .5) * SR)], SEC, .4), -27)


def cicadas():
    rng = np.random.default_rng(5); x = band(load("cicada1.ogg")[int(.3 * SR):int(18.5 * SR)], 3000, 9000, .16); SEC = 60
    y = repeat(x, SEC + 3, 2.0); k = np.clip(.62 + .55 * slow(SEC * SR, rng, 9), .12, 1.1)[:, None]                                                 # 一阵响一阵轻
    return level(loop(y, SEC, 2.0) * k, -30)


def rain():
    rng = np.random.default_rng(9); a = repeat(band(load("rain_soft.ogg"), 90), 74, 3); b = repeat(band(load("rain_drips.ogg"), 300), 74, 3); a /= a.std(); b /= b.std()
    return level(loop(a + .55 * b, 70, 3), -24)


def stream():
    """溪水：水声底子加上一大把小气泡，每个气泡是一声很短、往上滑的“咕”"""
    rng = np.random.default_rng(2); SEC = 40; n = SEC * SR; out = np.zeros((n, 2))
    for c in range(2):
        out[:, c] = band(pink(n, rng), 260, 2600) * (1 + .22 * slow(n, rng, .7) + .2 * slow(n, rng, 5))
    out /= out.std(); b = np.zeros((n, 2))
    for i in range(SEC * 85):
        f = 380 * 2 ** rng.uniform(0, 2.6); d = rng.uniform(.010, .045) * (700 / f) ** .3; m = int(d * 6 * SR); t = np.arange(m) / SR
        s = np.sin(2 * np.pi * f * (t + rng.uniform(.03, .28) / (6 * d) * t * t)) * np.exp(-t / d) * np.clip(t / .0015, 0, 1) * rng.lognormal(-1.0, .7) * (600 / f) ** .35
        pan = rng.uniform(.1, .9) * np.pi / 2; k = (rng.integers(n) + np.arange(m)) % n; b[k, 0] += s * np.cos(pan); b[k, 1] += s * np.sin(pan)
    return level(out + 1.25 * b / b.std(), -25)


def wind():
    """雪天：很轻的风"""
    rng = np.random.default_rng(6); SEC = 60; n = SEC * SR; out = np.zeros((n, 2)); g = slow(n, rng, 6)
    for c in range(2):
        p = pink(n, rng); k = .5 + .5 * np.tanh(g + .4 * slow(n, rng, 3))
        out[:, c] = band(p, 60, 260) * (.7 + .5 * k) + band(p, 200, 620, .5) * k * .9 + band(p, 500, 1300, .5) * k ** 3 * .5
    return level(out, -27)


def knock():
    """竹筒落在石头上：几个很快消掉的音，加一点回声"""
    rng = np.random.default_rng(1); n = int(.5 * SR); t = np.arange(n) / SR; s = np.zeros(n)
    for f, d, g in ((395, .060, 1.0), (810, .042, .55), (1240, .028, .45), (2150, .014, .30), (3300, .008, .16)):
        s += g * np.sin(2 * np.pi * f * t * (1 - .02 * np.exp(-t / .01))) * np.exp(-t / d)
    s += band(rng.normal(size=n), 700, 5000) * np.exp(-t / .004) * .5; s *= np.clip(t / .0006, 0, 1)
    y = far(np.stack([s, s], 1), rng, .22, 7000)[:int(1.4 * SR)]; y *= np.linspace(1, 0, len(y))[:, None] ** .5
    return y / abs(y).max() * .6


def thunder(near, seed):
    """打雷：近的先是一声脆响，再是滚过去的闷雷；远的只有低低的隆隆声。时长 6 到 9 秒"""
    rng = np.random.default_rng(seed); sec = 8.5 if near else 7.0; n = int(sec * SR); t = np.arange(n) / SR; out = np.zeros((n, 2))
    for c in range(2):
        r = rng.normal(size=n)
        rumble = band(r, 22, 180 if near else 120) * (7.0 if near else 3.2)       # 低沉的部分
        mid = band(r, 120, 900) * (.9 if near else .25)
        env = np.zeros(n)                                                        # 一阵一阵滚过去：几个起伏叠起来
        for k in range(rng.integers(4, 7)):
            at = rng.uniform(.05, sec * .55) + (.0 if k else .02); w = rng.uniform(.6, 1.8); g = rng.uniform(.4, 1.0)
            env += g * np.exp(-((t - at - w) / w) ** 2) * (t > at)
        env = env / env.max() * np.exp(-t / (sec * .45)) * np.clip(t / .08, 0, 1)
        y = (rumble + mid) * env
        if near:                                                                 # 开头的劈啪
            crack = band(r, 800, 7000) * np.exp(-t / .07) * np.clip(t / .003, 0, 1) * .55
            crack += band(rng.normal(size=n), 200, 2000) * np.exp(-np.maximum(t - .1, 0) / .35) * (t > .1) * .45
            y += crack
        out[:, c] = y
    out = far(out, rng, .35 if near else .5, 5000 if near else 2500)[:n]
    out *= np.clip((sec - t) / 1.2, 0, 1)[:, None]                             # 尾巴收干净
    return out / abs(out).max() * (.85 if near else .6)


ALL = dict(birds=birds, crickets=crickets, cicadas=cicadas, rain=rain, stream=stream, wind=wind, knock=knock,
           thunder_near=lambda: thunder(True, 21), thunder_near2=lambda: thunder(True, 34), thunder_far=lambda: thunder(False, 8), thunder_far2=lambda: thunder(False, 13))
if __name__ == "__main__":
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    for k in sys.argv[2:] or ALL:
        x = ALL[k]().astype("float32")
        with sf.SoundFile(os.path.join(out, k + ".ogg"), "w", SR, 2, format="OGG", subtype="VORBIS", compression_level=.62) as f:
            for i in range(0, len(x), 8192): f.write(x[i:i + 8192])                                                                                  # 一次写太多会让编码库崩掉
        print(k, f"{len(x) / SR:.0f} 秒，最高 {abs(x).max():.2f}，{os.path.getsize(os.path.join(out, k + '.ogg')) // 1024} KB")
