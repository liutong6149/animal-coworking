"""小动物说话的"叽咕叽呱"：合成一组短音节。换声音就改这里，或者直接替换 game/assets/sounds/babble 里的 wav。
用法：python art/scripts/babble.py game/assets/sounds/babble [试听.wav]
"""
import sys, os, wave
import numpy as np
SR = 32000
# 元音的三个共振峰（按小个子的嗓子调高过）
V = dict(i=(380, 2900, 3700), u=(420, 1050, 2900), a=(980, 1700, 3300), e=(620, 2400, 3400), o=(600, 1150, 3000))
# 音节：辅音、起始元音、结尾元音、秒数
SYL = dict(ji=("j", "i", "i", .100), gu=("g", "u", "u", .105), gua=("g", "u", "a", .135), gi=("g", "i", "i", .095), ja=("j", "i", "a", .125), wa=("", "u", "a", .125),
           bu=("b", "u", "u", .100), mi=("m", "i", "i", .110), la=("l", "e", "a", .115), li=("l", "e", "i", .100), ne=("m", "e", "e", .110), yo=("", "i", "o", .130))


def burst(kind, rng):
    n = int(SR * dict(j=.030, g=.014, b=.010).get(kind, 0))
    if not n:
        return np.zeros(0)
    f = np.fft.rfftfreq(n, 1 / SR); c, w, g = dict(j=(4600, 1500, .30), g=(2100, 800, .34), b=(500, 400, .40))[kind]
    x = np.fft.irfft(np.fft.rfft(rng.normal(size=n)) * np.exp(-((f - c) / w) ** 2), n)
    return x / (abs(x).max() + 1e-9) * g * np.hanning(n * 2)[:n][::-1] ** .5


def syllable(cons, a, b, sec, rng, f0=360):
    n = int(SR * sec); t = np.arange(n) / n
    pitch = f0 * (1.10 - .16 * t + .05 * np.sin(np.pi * t))
    ph = 2 * np.pi * np.cumsum(pitch) / SR
    k = np.clip((t - .10) / .45, 0, 1); k = k * k * (3 - 2 * k)
    F = [np.array(V[a][i]) * (1 - k) + V[b][i] * k for i in range(3)]
    if cons == "b": F[0] = F[0] * (.6 + .4 * np.clip(t / .2, 0, 1))
    if cons == "g": F[1] = F[1] * (1 + .25 * np.clip(1 - t / .25, 0, 1))
    x = np.zeros(n)
    for h in range(1, 24):                                       # 一个个泛音叠起来，按共振峰给响度
        f = pitch * h
        g = sum(A * np.exp(-((f - Fi) / B) ** 2) for Fi, A, B in zip(F, (1, .50, .14), (240, 340, 450))) + .035 * np.exp(-f / 2600)      # 高音压低些，听着软
        x += np.where(f < SR * .45, g, 0) * np.sin(ph * h) / h ** .55
    env = np.clip(t * sec / .010, 0, 1) * np.clip((1 - t) * sec / .035, 0, 1) * (1 - .35 * t)
    if cons in ("m", "l"):                                       # 鼻音、边音：开头闷一点
        env *= .35 + .65 * np.clip((t * sec - .025) / .020, 0, 1)
    x = x * env / abs(x).max()
    c = burst(cons, rng)
    y = np.concatenate([c, np.zeros(n)]); o = max(0, len(c) - int(.006 * SR)); y[o:o + n] += x
    return y[:o + n] * .11 / np.sqrt((y ** 2).mean())            # 每个音节一样响


def save(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(x, -.98, .98) * 32767).astype("<i2").tobytes())


def demo(path, S):
    """两只聊天的试听：猫和熊，一人一句。节奏和游戏里（animal.gd）一样"""
    rng = np.random.default_rng(4); out = [np.zeros(int(.2 * SR))]
    for turn in range(6):
        voice = (1.12, .76)[turn % 2]; left = rng.uniform(.9, 2.0)
        while left > 0:
            s = S[rng.integers(len(S))]; p = voice * rng.uniform(.92, 1.12) * (1.18 if left < .16 and turn % 3 == 0 else 1)
            i = np.arange(0, len(s) - 1, p); y = np.interp(i, np.arange(len(s)), s)
            gap = rng.uniform(.0, .035) if rng.random() < .85 else rng.uniform(.10, .18)
            out += [y, np.zeros(int(gap * SR))]; left -= len(y) / SR + gap
        out.append(np.zeros(int(rng.uniform(.25, .5) * SR)))
    save(path, np.concatenate(out) * 10 ** (-10 / 20))      # 和游戏里站在旁边听一样响


if __name__ == "__main__":
    rng = np.random.default_rng(1); S = []
    for name, s in SYL.items():
        S.append(syllable(*s, rng)); save(os.path.join(sys.argv[1], name + ".wav"), S[-1])
        print(name, "%.0f 毫秒，峰值 %.2f" % (1000 * len(S[-1]) / SR, abs(S[-1]).max()))
    if len(sys.argv) > 2:
        demo(sys.argv[2], S)
