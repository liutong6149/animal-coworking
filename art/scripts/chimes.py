"""提醒音（2026-12-28，用户要的）：员工举手等你点头、交付了，各一声。不说话，轻轻的、不刺耳：
像木琴 / 小铃那样的正弦泛音，起音柔（几毫秒），尾巴慢慢散掉，音高不太高。换声音就改这里，或者直接替换 game/assets/sounds/chime 里的 wav。
  ask.wav  ：两下一样高的轻敲（“叮、叮”），有人在等你
  done.wav ：三个音往上走的小分解和弦（do mi sol），活做完了
用法：python art/scripts/chimes.py game/assets/sounds/chime
"""
import sys, os, wave
import numpy as np
SR = 32000


def note(f, sec=1.1, bright=1.0):
    """一个柔和的“叮”：基音 + 两个弱泛音，5 毫秒起音，指数衰减"""
    t = np.arange(int(sec * SR)) / SR
    x = np.sin(2 * np.pi * f * t) + .22 * bright * np.sin(2 * np.pi * 2.0 * f * t) * np.exp(-t / .18) + .06 * bright * np.sin(2 * np.pi * 3.01 * f * t) * np.exp(-t / .08)
    return x * np.clip(t / .005, 0, 1) * np.exp(-t / .32)


def mix(parts, sec):
    out = np.zeros(int(sec * SR))
    for start, x, g in parts:
        i = int(start * SR)
        n = min(len(x), len(out) - i)
        out[i:i + n] += x[:n] * g
    tail = int(.08 * SR)
    out[-tail:] *= np.linspace(1, 0, tail)                       # 最后淡掉，不咔哒
    return out / (abs(out).max() + 1e-9) * .30                   # 峰值约 -10 dB，不吵


def write(path, x):
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())


if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), '..', '..', 'game', 'assets', 'sounds', 'chime')
    os.makedirs(out, exist_ok=True)
    a5 = 880.0
    write(os.path.join(out, 'ask.wav'), mix([(0.0, note(a5, .9), 1.0), (.17, note(a5, .9), .85)], 1.15))
    c5, e5, g5 = 523.25, 659.26, 783.99
    write(os.path.join(out, 'done.wav'), mix([(0.0, note(c5, 1.2, .8), .8), (.11, note(e5, 1.2, .8), .8), (.22, note(g5, 1.3, .8), .95)], 1.55))
    print('写好了', out)
