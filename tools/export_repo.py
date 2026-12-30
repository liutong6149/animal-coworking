"""把能公开的文件挑出来，放进一个新文件夹，拿去做开源仓库（新建的 git 仓库，不带以前的历史）。
    python tools/export_repo.py [--out 文件夹]          默认 release/repo

只抄下面 PICK 里列的东西，没列的都不抄（存档、名册、对话、员工做的文件、截图、日志、PLAN.md 都不在里面）。
再导出到同一个文件夹时：里面的 .git 留着，别的清掉重抄，所以可以直接在那里 git commit 出新版本。
最后把整个文件夹查一遍有没有私人信息，查出来就报错（文件夹留着，方便看是哪里）：
  这台电脑的用户名、电脑名、用户文件夹、项目所在的文件夹、git 名字和邮箱、Tailscale 地址、remotes.json 里的远程主机，
  36 位对话编号、员工编号、C:\\Users\\某某 这样的路径，不该公开的文件（钥匙、名册、存档）；
  再加 PACK_SECRET（逗号隔开）和项目根目录下 .private_words（一行一个，不会被导出）里的词：人名、真实项目名这些不能写在脚本里的。"""
import argparse, json, os, pathlib, re, shutil, subprocess, sys
ROOT = pathlib.Path(__file__).resolve().parent.parent

# 要抄的：(来源, 不要的名字)。名字按 shutil.ignore_patterns 的写法，对每一层的文件和文件夹都管用
JUNK = ('__pycache__', '*.pyc', '.tmp*', '*.tmp', '*.bak', '*.bak*', '*.log', '*.orig', 'Thumbs.db', '.DS_Store', 'node_modules')
PICK = [
    ('game', ('.godot', 'shots', 'shot_*', '*.png~')),                       # .godot：编辑器缓存，打开时会重建
    ('backend', ('cache', 'sync_backup', 'state*', 'phone.json', 'remotes.json', 'settings.json', 'tools.json', 'machine.key', '*.key', '.credentials*')),
    ('web', ()),
    ('docs', ()),                                                            # README 用的图（logo，2026-12-30）
    ('tools', ()),
    ('art/scripts', ()),
    ('art/sources', ()),
]
# backend/fake 里只要测试用得到的假 agent / 假远程电脑（far_work、places、scene 三个测试要），别的是开发时的临时脚本
FAKE_KEEP = {'fake_claude.mjs', 'far_home.js', 'fake_gemini.mjs', 'fake_codex_server.mjs', 'fake_gemini_acp.mjs', 'fake_opencode_acp.mjs', 'fake_ssh_win.mjs'}
# 录音原件：只要 game/assets/music/CREDITS.md 里写了出处的
SOURCES_KEEP = {'birds.ogg', 'cicada1.ogg', 'crickets.mp3', 'rain_drips.ogg', 'rain_soft.ogg', 'traffic_ignasd.ogg'}
TOP = ('LICENSE', 'LICENSE.md', 'LICENSE.txt', 'README.md', 'README.zh.md', 'README_en.md', 'README.en.md', 'CREDITS.md', 'THIRD_PARTY_NOTICES.md', '.gitattributes')

GITIGNORE = """# 运行和编辑时生成的
node_modules/
game/.godot/
__pycache__/
*.tmp
.tmp*/
.test_shell/
shots/
release/
# 每台电脑自己的：名册状态、手机钥匙、远程电脑、设置、自己指定的程序位置、缓存
backend/state*.json*
backend/phone.json
backend/remotes.json
backend/settings.json
backend/tools.json
backend/machine.key
backend/cache/
backend/sync_backup/
# 玩的时候的存档和员工的工作文件夹
play/
saves/
workspace/
"""


def export(out: pathlib.Path) -> list[pathlib.Path]:
    if out.exists():
        inside = ROOT / 'release' in out.parents
        if not inside and not (out / '.git').exists() and any(out.iterdir()):
            sys.exit(f'{out} 里已经有东西，又不是 release 下面、也不是 git 仓库：不敢清，换个空文件夹')
        for c in out.iterdir():
            if c.name != '.git': shutil.rmtree(c) if c.is_dir() else c.unlink()
    out.mkdir(parents=True, exist_ok=True)
    for src, skip in PICK:
        def ignore(d, names, skip=skip, src=src):
            no = set(shutil.ignore_patterns(*JUNK, *skip)(d, names))
            p = pathlib.Path(d)
            if p == ROOT / 'backend' / 'fake': no |= {n for n in names if n not in FAKE_KEEP}
            if p == ROOT / 'art' / 'sources' / 'sounds': no |= {n for n in names if n not in SOURCES_KEEP}
            return no
        shutil.copytree(ROOT / src, out / src, ignore=ignore)
    for n in TOP:
        if (ROOT / n).exists(): shutil.copy2(ROOT / n, out / n)
    (out / '.gitignore').write_bytes(GITIGNORE.encode('utf-8'))
    return sorted(f for f in out.rglob('*') if f.is_file() and '.git' not in f.relative_to(out).parts)


def secret_words() -> list[str]:
    env = os.environ.get
    git = lambda k: subprocess.run(['git', 'config', '--global', k], capture_output=True, text=True).stdout.strip() if shutil.which('git') else ''
    mail, gname = git('user.email'), git('user.name')
    ts = re.findall(r'\b100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d{1,3}\.\d{1,3}\b', subprocess.run(['ipconfig'], capture_output=True, text=True, errors='replace').stdout) if os.name == 'nt' else []
    hosts = []
    try:
        for r in json.loads((ROOT / 'backend/remotes.json').read_text(encoding='utf-8')).get('remotes', []):
            hosts += [str(r.get(k, '')) for k in ('host', 'name', 'ssh', 'user') if isinstance(r, dict)]
    except (OSError, ValueError, AttributeError): pass
    extra = []
    try: extra = [l.strip() for l in (ROOT / '.private_words').read_text(encoding='utf-8').splitlines() if l.strip() and not l.startswith('#')]
    except OSError: pass
    paths = []
    for p in (ROOT, ROOT.parent):
        s = str(p)
        paths += [s, p.as_posix(), s.replace('\\', '\\\\'), re.sub(r'[:\\/_ ]', '-', s)]       # 最后一种是 Claude Code 存对话用的文件夹名
    user = env('USERNAME', '')
    words = {user, env('USERPROFILE', ''), env('COMPUTERNAME', ''), env('USERDOMAIN', ''), mail, mail.split('@')[0], mail.split('@')[0].split('+')[-1],
             mail.split('@')[-1] if '@' in mail else '', gname, *gname.split(), *ts, *hosts, *paths, *extra, *env('PACK_SECRET', '').split(',')}
    return sorted({w.strip() for w in words if len(w.strip()) >= 3 and w.strip().lower() not in ('gmail.com', 'outlook.com', 'qq.com', '163.com', 'user', 'admin', 'root')}, key=len, reverse=True)


BINARY = {'.png', '.gif', '.jpg', '.jpeg', '.webp', '.glb', '.gltf', '.bin', '.ogg', '.mp3', '.wav', '.ttf', '.otf', '.woff', '.woff2', '.exe', '.ico', '.res', '.scn', '.ctex', '.blend'}
# 程序里本来就有的固定 GUID（Windows 接口、WebSocket 协议、测试里一看就是假的编号）
KNOWN_UUID = {'bcc18b79-ba16-442f-80c4-8a59c30c463b', '258eafa5-e914-47da-95ca-c5ab0dc85b11', '11111111-2222-3333-4444-555555555555', '99999999-2222-3333-4444-555555555555'}
# 对话编号：真的 UUID 第三段第一位是版本号 1~8；测试录音里换上的假编号写的是 0，不算
UUID = re.compile(r'(?<![0-9a-f])[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[0-9a-f]{4}-[0-9a-f]{12}(?![0-9a-f])')
EMPLOYEE = re.compile(r'(?<![a-z0-9])e(?=[a-z]*\d)[0-9a-z]{8}[0-9a-f]{6}(?![a-z0-9])')        # 员工编号：e + 8 位时间（36 进制）+ 6 位
TAILSCALE = re.compile(r'(?<![\d.])100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d{1,3}\.\d{1,3}(?![\d.])')
FAKE_IP = {'100.64.0.0', '100.64.0.10', '100.100.10.20'}                               # 说明里的网段、测试里的假地址
USERDIR = re.compile(r'(?:[a-z]:[\\/]{1,2}users[\\/]{1,2}|/home/|/users/)([^\\/\s"\'`<>|:*?)]+)')
GENERIC_USER = {'…', '...', 'me', 'you', 'name', 'user', 'username', 'someone', 'x', 'xx', 'xxx', 'a', 'b', 'test', 'demo', 'public', 'default', 'alice', 'bob', 'player',
                '某某', '你', '你的名字', '用户名', '<user>', '<name>', '$env', '${user}', '$user', '%username%', 'runner', 'node', 'dev', 'boss', 'tester'}
BAD_FILE = re.compile(r'^(state.*\.json.*|phone\.json|remotes\.json|settings\.json|tools\.json|machine\.key|\.credentials.*|.*\.pem|id_rsa.*|id_ed25519.*|\.env|.*\.jsonl\.bak)$', re.I)


def scan(out: pathlib.Path, files: list[pathlib.Path]) -> list[str]:
    # 老板自己决定公开的名字（.public_words，一行一个，比如署名用的 GitHub 用户名）：不算私人信息，查之前先从内容里去掉
    public = [l.strip().lower() for l in ((ROOT / '.public_words').read_text(encoding='utf-8').splitlines() if (ROOT / '.public_words').exists() else []) if l.strip() and not l.startswith('#')]
    words = [w for w in secret_words() if w.lower() not in public]
    pats = [(w, re.compile(r'(?<![a-z0-9])' + re.escape(w.lower()) + r'(?![a-z0-9])')) for w in words]
    leak = []
    for f in files:
        rel = f.relative_to(out).as_posix()
        if BAD_FILE.match(f.name) or any(p in ('.claude', '.codex', 'play', 'saves', 'workspace', '存档') for p in f.relative_to(out).parts):
            leak.append(f'{rel}：不该公开的文件')
        b = f.read_bytes()
        for x in public:
            b = b.replace(x.encode(), b'').replace(x.title().encode(), b'').replace(x.upper().encode(), b'')
        if f.suffix.lower() in BINARY:                         # 二进制里只查长的词，短词容易碰巧对上
            low = b.lower()
            leak += [f'{rel}：{w}' for w in words if len(w) >= 5 and (w.lower().encode() in low or w.lower().encode('utf-16-le') in low)]
            continue
        t = b.decode('utf-8', errors='replace').lower()
        leak += [f'{rel}：{w}' for w, p in pats if p.search(t)]
        leak += [f'{rel}：对话编号 {u}' for u in sorted(set(UUID.findall(t)) - KNOWN_UUID)]
        leak += [f'{rel}：员工编号 {u}' for u in sorted(set(EMPLOYEE.findall(t)))]
        leak += [f'{rel}：Tailscale 地址 {u}' for u in sorted(set(TAILSCALE.findall(t)) - FAKE_IP)]
        leak += [f'{rel}：用户文件夹 {u}' for u in sorted(set(USERDIR.findall(t))) if u.strip('.') and u not in GENERIC_USER]
    return leak


if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('--out', default=str(ROOT / 'release' / 'repo')); a = ap.parse_args()
    out = pathlib.Path(a.out).resolve()
    if out == ROOT or ROOT in out.parents and ROOT / 'release' not in out.parents and out != ROOT / 'release':
        sys.exit('导出的文件夹不能放在项目里面（release 下面除外）')
    files = export(out)
    size = sum(f.stat().st_size for f in files)
    print(f'抄到 {out}：{len(files)} 个文件，{size / 1e6:.0f} MB', flush=True)
    leak = scan(out, files)
    if leak: sys.exit(f'查出 {len(leak)} 处可能的私人信息（文件夹留着，改好再导一次）：\n' + '\n'.join(leak))
    print('没查出私人信息。')
