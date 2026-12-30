"""英文版翻译表的检查和整理。

翻译表在 game/data/i18n/en/*.json，每张都是 {"中文原文": "English"}（_ 开头的键是备注）。
游戏代码里要显示的字写成 Lang.t("中文")；数据文件（房间名、闲聊……）读进来时整份按表换。

  python tools/i18n.py check            查缺：代码和数据里有、表里没有的字；占位符（%s %d {name}）对不上的
  python tools/i18n.py todo [文件]      把缺的列成 {"中文": ""} 写出来（默认 .tmp_i18n_todo.json），填好再并进表里
  python tools/i18n.py loose            代码里没包 Lang.t 的中文（可能漏翻）

check 有缺的或对不上的就以 1 退出。
"""
import json, re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
GAME = ROOT / "game"
TABLES = GAME / "data" / "i18n" / "en"
CJK = re.compile(r"[㐀-鿿＀-￯　-〿]")
STR = re.compile(r'(?<![\w\\])(r?)"((?:[^"\\\n]|\\.)*)"')
SKIP_FILES = {"dev.gd", "prefs.gd", "mats.gd", "stall.gd", "animal.gd", "art.gd", "lang.gd"}
LOG = re.compile(r"\b(print|printerr|push_warning|push_error|prints)\(")
HOLES = re.compile(r"%[-+ 0-9.]*[sdfx%]|\{[a-z_]+\}")
DATA_SKIP = {"i18n"}


def unescape(s):
    return json.loads('"' + s + '"')


def code_part(line):
    i, ins = 0, False
    while i < len(line):
        c = line[i]
        if c == "\\" and ins:
            i += 2
            continue
        if c == '"':
            ins = not ins
        elif c == "#" and not ins:
            return line[:i]
        i += 1
    return line


def script_strings():
    """代码里所有要显示的中文：(文本, 位置, 包了没有)"""
    out = []
    for f in sorted((GAME / "scripts").glob("*.gd")):
        if f.name in SKIP_FILES or f.name.startswith("_tmp"):
            continue
        for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
            code = code_part(line)
            if not CJK.search(code) or LOG.search(code) or code.lstrip().startswith("##"):
                continue
            for m in STR.finditer(code):
                if m.group(1) == "r" or not CJK.search(m.group(2)):
                    continue
                wrapped = code[:m.start()].endswith("Lang.t(")
                out.append((unescape(m.group(2)), f"{f.name}:{n}", wrapped, code.lstrip().startswith(("const", "static var", "var"))))
    return out


def data_strings():
    """数据文件里要显示的中文（值，不含 _ 开头的备注）"""
    out = []

    def walk(v, where):
        if isinstance(v, str):
            if CJK.search(v):
                out.append((v, where))
        elif isinstance(v, dict):
            for k, x in v.items():
                if not str(k).startswith("_"):
                    walk(x, where)
        elif isinstance(v, list):
            for x in v:
                walk(x, where)

    for f in sorted((GAME / "data").rglob("*.json")):
        rel = f.relative_to(GAME / "data")
        if rel.parts[0] in DATA_SKIP or f.name == "names.json":
            continue
        walk(json.loads(f.read_text(encoding="utf-8")), str(rel).replace("\\", "/"))
    return out


def tables():
    got = {}
    for f in sorted(TABLES.glob("*.json")):
        d = json.loads(f.read_text(encoding="utf-8"))
        if not isinstance(d, dict):
            continue
        for k, v in d.items():
            if not k.startswith("_") and isinstance(v, str):
                got[k] = (v, f.name)
    return got


def holes(s):
    return sorted(HOLES.findall(s))


def missing():
    have = tables()
    need = {}
    for s, where, wrapped, decl in script_strings():
        if (wrapped or decl) and (s not in have or not have[s][0]):        # 没包 Lang.t 的是故意不翻的（比如“语言 Language”）
            need.setdefault(s, where)
    for s, where in data_strings():
        if s not in have or not have[s][0]:
            need.setdefault(s, where)
    return need, have


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "check"
    if cmd == "loose":
        for s, where, wrapped, decl in script_strings():
            if not wrapped:
                print(f"{where}\t{'(表)' if decl else ''}\t{s}")
        return 0
    need, have = missing()
    if cmd == "todo":
        to = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / ".tmp_i18n_todo.json"
        to.write_text(json.dumps({k: "" for k in need}, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"缺 {len(need)} 条，写到 {to}")
        return 0
    bad = []
    for k, (v, f) in have.items():
        if v and holes(k) != holes(v):
            bad.append(f"{f}: 占位对不上 {k!r} → {v!r}")
        if v and re.search(r"[㐀-鿿]", v):          # 全角标点（｜）可以留着，汉字不行
            bad.append(f"{f}: 译文里还有中文 {k!r} → {v!r}")
    by = {}
    for k, where in need.items():
        by.setdefault(where.split(":")[0].split("/")[0], []).append(k)
    for f, ks in sorted(by.items(), key=lambda x: -len(x[1])):
        print(f"缺 {len(ks):4d}  {f}")
    for b in bad:
        print(b)
    print(f"表里 {len(have)} 条；缺 {len(need)} 条；对不上 {len(bad)} 条")
    return 1 if need or bad else 0


if __name__ == "__main__":
    sys.exit(main())
