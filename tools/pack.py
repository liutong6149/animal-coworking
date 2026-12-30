"""做一个给别人试玩的压缩包。   python tools/pack.py [--out 文件夹] [--test] [--lang en]
--lang en：英文包（Animal Coworking.exe、英文 README.txt、第一次打开默认英文）；存档、设置的文件夹和中文包共用 AnimalOffice。
先抄一份到临时文件夹再导出，不动原来的项目；最后检查里面有没有混进这台电脑的私人信息。
包里不带 Claude Code、Codex、OpenCode，也不带任何名册、对话和员工做的文件。
--test 只摊开成文件夹，不压缩。"""
import argparse, json, os, pathlib, re, shutil, subprocess, sys, tempfile, zipfile
ROOT = pathlib.Path(__file__).resolve().parent.parent
GODOT = os.environ.get('GODOT', 'E:/Godot/Godot_v4.7.2-stable_win64_console.exe')
TEMPLATE = os.environ.get('GODOT_TEMPLATE', 'E:/Godot/templates_4.7.2/windows_release_x86_64.exe')
NODE = os.environ.get('NODE_EXE') or shutil.which('node')
VERSION, NAME, FOLDER = '0.0.1', '动物工友会', 'AnimalOffice'
ap = argparse.ArgumentParser(); ap.add_argument('--out', default=str(ROOT / 'release')); ap.add_argument('--test', action='store_true'); ap.add_argument('--lang', default='zh', choices=['zh', 'en']); a = ap.parse_args()
EN = a.lang == 'en'
SHOWN = 'Animal Coworking' if EN else NAME                 # 程序名、窗口名
BOX = f'AnimalCoworking-{a.lang}'                         # 压缩包和里面那一层文件夹：AnimalCoworking-zh / -en（用户 2026-12-29）；用户数据的文件夹还是 FOLDER（两种包共用）
out = pathlib.Path(a.out).resolve(); out.mkdir(parents=True, exist_ok=True)
pack = pathlib.Path(__file__).resolve().parent / 'pack'

def strip_notes(folder):
    """数据文件里 _ 开头的字段都是开发备注（“_说明”“老板 2026-12-28 要的”这种），游戏和后台都不读：进包前去掉（用户 2026-12-28 定）"""
    import json
    def clean(o):
        if isinstance(o, dict): return {k: clean(v) for k, v in o.items() if not k.startswith('_')}
        if isinstance(o, list): return [clean(v) for v in o]
        return o
    n = 0
    for f in pathlib.Path(folder).rglob('*.json'):
        d = json.loads(f.read_text(encoding='utf-8'))
        c = clean(d)
        if c != d:
            f.write_text(json.dumps(c, ensure_ascii=False, indent=1), encoding='utf-8', newline='\n'); n += 1
    return n

def run(*args):
    r = subprocess.run([str(x) for x in args], capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=600, creationflags=0x08000000)
    bad = [l for l in (r.stdout + r.stderr).splitlines() if re.search(r'SCRIPT ERROR|Parse Error|export.*fail|Cannot export|ERROR: .*(preset|template)', l, re.I)]
    if r.returncode or bad: sys.exit('没有做成：\n' + '\n'.join(bad or (r.stdout + r.stderr).splitlines()[-15:]))

with tempfile.TemporaryDirectory(prefix='office-pack-') as t:
    t = pathlib.Path(t); game, app = t / 'game', t / BOX / 'app'
    shutil.copytree(ROOT / 'game', game, ignore=shutil.ignore_patterns('editor', 'shader_cache', '*.tmp'))
    p = (game / 'project.godot').read_text(encoding='utf-8')
    p = p.replace(f'config/name="{NAME}"\n', f'config/name="{SHOWN}"\nconfig/version="{VERSION}"\nconfig/icon="res://icon.png"\nconfig/windows_native_icon="res://icon.ico"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="{FOLDER}"\n')
    assert 'use_custom_user_dir' in p
    (game / 'project.godot').write_text(p, encoding='utf-8', newline='\n')
    (game / 'export_presets.cfg').write_text((pack / 'export_presets.cfg').read_text(encoding='utf-8').replace('@TEMPLATE@', TEMPLATE).replace('@VERSION@', VERSION).replace('动物工友会', SHOWN), encoding='utf-8', newline='\n')
    shutil.copy(pack / 'icon.png', game / 'icon.png')
    shutil.copy(pack / 'icon.ico', game / 'icon.ico')                               # exe 的图标：16–256 各尺寸单独画过的 .ico（2026-12-30 logo 方案 D）
    print(f'去掉开发备注：{strip_notes(game / "data")} 个数据文件', flush=True)
    (app / 'backend').mkdir(parents=True)
    exe = t / BOX / f'{SHOWN}.exe'
    print('导入……', flush=True); run(GODOT, '--headless', '--import', '--path', game)
    print('导出……', flush=True); run(GODOT, '--headless', '--path', game, '--export-release', 'Windows', exe)
    # 后台：只要运行用得到的
    for f in sorted((ROOT / 'backend').iterdir()):
        if f.is_file() and f.suffix in ('.js', '.ps1', '.json') and f.name not in ('bye.js', 'package-lock.json', 'phone.json', 'push.json', 'remotes.json', 'settings.json', 'tools.json') and not f.name.startswith('state'): shutil.copy(f, app / 'backend' / f.name)
    shutil.copytree(ROOT / 'backend/adapters', app / 'backend/adapters')
    shutil.copytree(ROOT / 'backend/vendor', app / 'backend/vendor')
    shutil.copytree(ROOT / 'backend/node_modules/ws', app / 'backend/node_modules/ws')
    shutil.copytree(ROOT / 'web', app / 'web')                                    # 手机遥控的网页
    pj = app / 'backend/package.json'; import json; d = json.loads(pj.read_text(encoding='utf-8')); d.get('dependencies', {}).pop('opencode-ai', None); pj.write_text(json.dumps(d, ensure_ascii=False, indent=1), encoding='utf-8')
    shutil.copytree(ROOT / 'game/data', app / 'game/data', ignore=shutil.ignore_patterns('*.import', '*.uid'))
    strip_notes(app / 'game/data')
    shutil.copy(NODE, app / 'node.exe')
    if EN: (app / 'default_lang.txt').write_text('en', encoding='utf-8')          # 英文包：没选过语言时先用英文（Lang._pick 读它）
    lic = t / BOX / 'licenses'; shutil.copytree(pack / 'licenses', lic)
    run(GODOT, '--headless', '--script', pack / 'licenses.gd', '--', lic / 'Godot.txt')
    shutil.copy(ROOT / 'backend/node_modules/ws/LICENSE', lic / 'ws.txt'); shutil.copy(ROOT / 'game/assets/music/CREDITS.md', lic / ('music_and_recordings.md' if EN else '音乐和录音.md'))
    for f in ('LICENSE', 'THIRD_PARTY_NOTICES.md'):                              # 游戏自己的许可和第三方声明
        if (ROOT / f).exists(): shutil.copy(ROOT / f, lic / f)
    guide = (pack / ('README_en.txt' if EN else '使用说明.txt')).read_text(encoding='utf-8').replace('@VERSION@', VERSION)
    (t / BOX / ('README.txt' if EN else '使用说明.txt')).write_text(guide, encoding='utf-8-sig', newline='\r\n')
    # 有没有混进私人信息：用户名、电脑名、git 邮箱、Tailscale 地址、这台电脑上的文件夹（项目所在的上一级也算，比如 D:\work），再加 PACK_SECRET 里的词和项目根目录 .private_words 里的词（一行一个：人名、真实项目名，不能写进脚本里的）
    user = os.environ.get('USERNAME', ''); home = os.environ.get('USERPROFILE', '')
    mail = subprocess.run(['git', 'config', 'user.email'], capture_output=True, text=True, cwd=ROOT).stdout.strip() if shutil.which('git') else ''
    ts = re.findall(r'\b100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d{1,3}\.\d{1,3}\b', subprocess.run(['ipconfig'], capture_output=True, text=True, errors='replace').stdout) if os.name == 'nt' else []
    # 这台电脑在 Tailscale 里的名字（开发版手机遥控的 https 证书上的那个，2026-12-29）：整个名字和 tailnet 那一段都不能进包
    tsx = os.path.join(os.environ.get('ProgramFiles', r'C:\Program Files'), 'Tailscale', 'tailscale.exe')
    if os.path.exists(tsx):
        try:
            dns = json.loads(subprocess.run([tsx, 'status', '--json'], capture_output=True, text=True, timeout=15, creationflags=0x08000000).stdout).get('Self', {}).get('DNSName', '').rstrip('.')
            ts += [dns, *dns.split('.')[1:2]] if dns else []
        except Exception: pass
    words = [w for w in {user, home, os.environ.get('COMPUTERNAME', ''), mail, mail.split('@')[0].split('+')[-1], *ts,
                         str(ROOT), ROOT.as_posix(), str(ROOT).replace('\\', '\\\\'), str(ROOT.parent), ROOT.parent.as_posix(), str(ROOT.parent).replace('\\', '\\\\'),
                         *os.environ.get('PACK_SECRET', '').split(','),
                         *(l.strip() for l in ((ROOT / '.private_words').read_text(encoding='utf-8').splitlines() if (ROOT / '.private_words').exists() else []) if not l.startswith('#'))} if len(w) > 3]
    # 对话编号（36 位）：Claude Code、Codex 的对话都用这种；下面几个是程序里本来就有的固定 GUID（Windows 接口、WebSocket 协议、测试里的假编号）
    known = {'bcc18b79-ba16-442f-80c4-8a59c30c463b', '258eafa5-e914-47da-95ca-c5ab0dc85b11', '11111111-2222-3333-4444-555555555555'}
    uuid = re.compile(rb'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b')
    # 老板自己决定公开的名字（项目根目录 .public_words，一行一个，比如署名用的 GitHub 用户名，2026-12-30）：查之前先从内容里去掉，免得它里面碰巧带着用户名之类被拦
    public = [l.strip().lower().encode() for l in ((ROOT / '.public_words').read_text(encoding='utf-8').splitlines() if (ROOT / '.public_words').exists() else []) if l.strip() and not l.startswith('#')]
    leak = []
    for f in [*(t / BOX).rglob('*'), *game.rglob('*')]:          # 导出后脚本是压缩的，所以源文件也查一遍
        if f.is_file() and f.name != 'node.exe':
            b = f.read_bytes().lower()
            for x in public:
                b = b.replace(x, b'').replace(x.decode().encode('utf-16-le'), b'')
            leak += [f'{f.relative_to(t)}：{w}' for w in words if (len(w) >= 6 or f.suffix != '.exe') and (w.lower().encode() in b or w.lower().encode('utf-16-le') in b)]      # exe 有一百多兆，短词会碰巧对上；里面的脚本已经在 game 源文件里查过了
            if f.suffix in ('.js', '.json', '.gd', '.txt', '.md', '.html', '.css', '.cfg', '.ps1', '.tscn', '.gdshader'):
                leak += [f'{f.relative_to(t)}：对话编号 {u.decode()}' for u in set(uuid.findall(b)) if u.decode() not in known]
            if f.suffix in ('.js', '.json', '.txt', '.md', '.cfg', '.ps1', '.pem') and b'-----begin' in b and b'private key' in b:
                leak.append(f'{f.relative_to(t)}：里面有私钥')
            if f.suffix in ('.crt', '.pem', '.key') or f.name in ('state.json', 'phone.json', 'push.json', 'machine.key', 'remotes.json', 'settings.json', 'tools.json') or '存档' in f.parts or any(p in ('.claude', '.codex') for p in f.parts):
                leak.append(f'{f.relative_to(t)}：不该进包的文件')
    if leak: sys.exit('里面有私人信息，没有打包：\n' + '\n'.join(leak))
    files = sorted(f for f in (t / BOX).rglob('*') if f.is_file()); size = sum(f.stat().st_size for f in files)
    if a.test:
        dst = out / BOX
        if dst.exists(): shutil.rmtree(dst)
        shutil.copytree(t / BOX, dst); print(f'摊开在 {dst}，{size / 1e6:.0f} MB')
    else:
        z = out / f'{BOX}-{VERSION}.zip'
        with zipfile.ZipFile(z, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as o:
            for f in files: o.write(f, f.relative_to(t).as_posix())
        print(f'{z}，{z.stat().st_size / 1e6:.0f} MB，解开后 {size / 1e6:.0f} MB，{len(files)} 个文件')
