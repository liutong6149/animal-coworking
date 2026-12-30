"""做一个 Mac 测试版（不签名，只给自己试）。   python tools/pack_mac.py [--out 文件夹] [--test]
在 Windows 上导出：Godot 4.7.2 的 macOS 模板（通用二进制，Apple 芯片和 Intel 都能跑）+ Mac 版 Node（官网的 darwin-arm64、darwin-x64 各一份）
+ 后台、手机网页、game/data，都放进 Animal Coworking.app/Contents/Resources/app（host.gd 在那里找）。打成 release/AnimalCoworking-mac-版本.zip。
- 后台和 Node 是先塞进一份 macOS 模板的副本里，让 Godot 导出时一起拷进 .app、一起做 ad-hoc 签名（Godot 自带；Apple 芯片上没签名的程序跑不起来）。
  导出以后再往 .app 里加东西会让签名对不上，所以不那样做。
- 模板没装就从 Godot 官网（GitHub Releases）下载整包，Node 没下就从 nodejs.org 下载，都放在 .dl/mac（新建的空文件夹），按官方给的校验值核对；
  macOS 模板装进 Godot 默认的模板文件夹（自包含版是 Godot 旁边 editor_data/export_templates/4.7.2.stable）。
- 和 pack.py 一样：先抄一份到临时文件夹再导出，不动原来的项目；最后检查里面有没有混进这台电脑的私人信息。
--test 只摊开成文件夹，不压缩。"""
import argparse, hashlib, io, json, os, pathlib, re, shutil, stat, subprocess, sys, tarfile, tempfile, urllib.request, zipfile
ROOT = pathlib.Path(__file__).resolve().parent.parent
PACK = pathlib.Path(__file__).resolve().parent / 'pack'
GODOT = os.environ.get('GODOT', 'E:/Godot/Godot_v4.7.2-stable_win64_console.exe')
GODOT_VER = '4.7.2'
_src = (ROOT / 'tools/pack.py').read_text(encoding='utf-8')
_m = re.search(r"VERSION, NAME, FOLDER = '([^']+)', '([^']+)', '([^']+)'", _src)
if _m:
    VERSION, NAME, FOLDER = _m.groups()            # 和 Windows 版同一个版本号、存档文件夹
else:                                              # pack.py 改了写法：版本号单独找，名字、文件夹用一样的默认值
    _v = re.search(r"VERSION\s*=\s*'([^']+)'", _src)
    if not _v: sys.exit('pack.py 里找不到版本号')
    VERSION, NAME, FOLDER = _v.group(1), '动物工友会', 'AnimalOffice'
APP = 'Animal Coworking'                           # .app 的名字（英文名），中文名是 动物工友会
OUT_NAME = 'AnimalCoworking-mac'
DL = ROOT / '.dl' / 'mac'
TPZ = f'Godot_v{GODOT_VER}-stable_export_templates.tpz'
TPZ_URL = f'https://github.com/godotengine/godot/releases/download/{GODOT_VER}-stable/{TPZ}'
SUMS_URL = f'https://github.com/godotengine/godot/releases/download/{GODOT_VER}-stable/SHA512-SUMS.txt'
ap = argparse.ArgumentParser(); ap.add_argument('--out', default=str(ROOT / 'release')); ap.add_argument('--test', action='store_true'); a = ap.parse_args()
out = pathlib.Path(a.out).resolve(); out.mkdir(parents=True, exist_ok=True)


def say(*x): print(*x, flush=True)


def fetch(url, dst):
    """下载到 dst（先写 .part，下完再改名）"""
    if dst.exists(): return dst
    dst.parent.mkdir(parents=True, exist_ok=True)
    part = dst.with_name(dst.name + '.part')
    say(f'下载 {url}')
    req = urllib.request.Request(url, headers={'User-Agent': 'animal-coworking-pack'})
    with urllib.request.urlopen(req, timeout=120) as r, open(part, 'wb') as f:
        shutil.copyfileobj(r, f, 1 << 20)
    part.replace(dst)
    return dst


def digest(f, algo):
    h = hashlib.new(algo)
    with open(f, 'rb') as x:
        for b in iter(lambda: x.read(1 << 20), b''): h.update(b)
    return h.hexdigest()


def check_sum(f, sums, algo):
    """sums 是官方校验文件（“值  文件名”一行一个）"""
    want = {l.split()[-1].lstrip('*'): l.split()[0].lower() for l in sums.read_text(encoding='utf-8').splitlines() if len(l.split()) >= 2}
    if want.get(f.name) != digest(f, algo):
        sys.exit(f'{f.name} 的校验值对不上，删掉 {f} 再试')


def template_dirs():
    g = pathlib.Path(GODOT).parent
    if (g / '._sc_').exists() or (g / '_sc_').exists():                     # 自包含版：模板在 Godot 旁边
        default = g / 'editor_data' / 'export_templates' / f'{GODOT_VER}.stable'
    else:
        default = pathlib.Path(os.environ.get('APPDATA', '')) / 'Godot' / 'export_templates' / f'{GODOT_VER}.stable'
    return default, [pathlib.Path(p) for p in [os.environ.get('GODOT_MAC_TEMPLATE', ''), default / 'macos.zip', g / f'templates_{GODOT_VER}' / 'macos.zip'] if p]


def mac_template():
    default, cands = template_dirs()
    for c in cands:
        if c.is_file(): return c
    tpz = fetch(TPZ_URL, DL / TPZ)
    check_sum(tpz, fetch(SUMS_URL, DL / 'SHA512-SUMS.txt'), 'sha512')
    default.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(tpz) as z:                                         # 整包里只取 macOS 的模板和版本号
        for n, to in (('templates/macos.zip', 'macos.zip'), ('templates/version.txt', 'version.txt')):
            if not (default / to).exists():
                with z.open(n) as s, open(default / to, 'wb') as d: shutil.copyfileobj(s, d, 1 << 20)
    say(f'macOS 模板装到了 {default}')
    return default / 'macos.zip'


def node_version():
    v = subprocess.run([os.environ.get('NODE_EXE') or shutil.which('node'), '--version'], capture_output=True, text=True).stdout.strip()
    if not re.fullmatch(r'v\d+\.\d+\.\d+', v): sys.exit('没找到 Windows 版的 node（Mac 版用同一个版本）')
    return v


def mac_node(arch, ver):
    """官网的 darwin 包里只取 bin/node 和 LICENSE（不整包解开）"""
    name = f'node-{ver}-darwin-{arch}.tar.gz'
    f = fetch(f'https://nodejs.org/dist/{ver}/{name}', DL / name)
    check_sum(f, fetch(f'https://nodejs.org/dist/{ver}/SHASUMS256.txt', DL / f'SHASUMS256-{ver}.txt'), 'sha256')
    got = {}
    with tarfile.open(f, 'r:gz') as t:
        for want in ('bin/node', 'LICENSE'):
            m = t.getmember(f'node-{ver}-darwin-{arch}/{want}')
            if not m.isfile(): sys.exit(f'{name} 里的 {want} 不是普通文件')
            got[want] = t.extractfile(m).read()
    if got['bin/node'][:4] not in (b'\xcf\xfa\xed\xfe', b'\xca\xfe\xba\xbe'): sys.exit(f'{name} 里的 node 不是 Mac 程序')
    return got


def strip_notes(folder):
    """数据文件里 _ 开头的字段都是开发备注，游戏和后台都不读：进包前去掉（和 pack.py 一样）"""
    def clean(o):
        if isinstance(o, dict): return {k: clean(v) for k, v in o.items() if not k.startswith('_')}
        if isinstance(o, list): return [clean(v) for v in o]
        return o
    n = 0
    for f in pathlib.Path(folder).rglob('*.json'):
        d = json.loads(f.read_text(encoding='utf-8')); c = clean(d)
        if c != d: f.write_text(json.dumps(c, ensure_ascii=False, indent=1), encoding='utf-8', newline='\n'); n += 1
    return n


def run(*args):
    r = subprocess.run([str(x) for x in args], capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=1800, creationflags=0x08000000)
    bad = [l for l in (r.stdout + r.stderr).splitlines() if re.search(r'SCRIPT ERROR|Parse Error|export.*fail|Cannot export|ERROR: .*(preset|template|codesign|sign)', l, re.I)]
    if r.returncode or bad: sys.exit('没有做成：\n' + '\n'.join(bad or (r.stdout + r.stderr).splitlines()[-20:]))
    return r.stdout + r.stderr


PRESET = '''[preset.0]

name="macOS"
platform="macOS"
runnable=true
export_filter="all_resources"
include_filter="*.json"
exclude_filter=""
export_path=""
script_export_mode=2

[preset.0.options]

export/distribution_type=1
binary_format/architecture="universal"
custom_template/debug=""
custom_template/release="@TEMPLATE@"
debug/export_console_wrapper=0
application/icon="res://icon_mac.png"
application/bundle_identifier="org.animalcoworking.game"
application/signature=""
application/app_category="Games"
application/short_version="@VERSION@"
application/version="@VERSION@"
application/copyright=""
application/min_macos_version_x86_64="10.15"
application/min_macos_version_arm64="11.00"
display/high_res=true
codesign/codesign=1
codesign/identity=""
codesign/certificate_file=""
codesign/certificate_password=""
codesign/entitlements/custom_file=""
notarization/notarization=0
texture_format/s3tc_bptc=true
texture_format/etc2_astc=true
'''

with tempfile.TemporaryDirectory(prefix='office-mac-') as t:
    t = pathlib.Path(t); game, app = t / 'game', t / 'payload'
    tmpl = mac_template(); ver = node_version()
    say(f'macOS 模板：{tmpl}；Node：{ver}')
    nodes = {arch: mac_node(arch, ver) for arch in ('arm64', 'x64')}
    # 1) 游戏：和 pack.py 一样改 project.godot（版本、图标、存档文件夹名）
    shutil.copytree(ROOT / 'game', game, ignore=shutil.ignore_patterns('editor', 'shader_cache', '*.tmp'))
    p = (game / 'project.godot').read_text(encoding='utf-8')
    p = p.replace(f'config/name="{NAME}"\n', f'config/name="{NAME}"\nconfig/version="{VERSION}"\nconfig/icon="res://icon.png"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="{FOLDER}"\n')
    assert 'use_custom_user_dir' in p
    etc = 'textures/vram_compression/import_etc2_astc=true\n'                # Apple 芯片要 ETC2/ASTC 的贴图（只改临时副本，Windows 版不受影响）
    p = p.replace('[rendering]\n', '[rendering]\n\n' + etc, 1) if '[rendering]\n' in p else p + '\n[rendering]\n\n' + etc
    (game / 'project.godot').write_text(p, encoding='utf-8', newline='\n')
    shutil.copy(PACK / 'icon.png', game / 'icon.png')
    shutil.copy(PACK / 'icon_mac.png', game / 'icon_mac.png')                       # .icns 从它生成：苹果网格（824 圆角方形放在 1024 里，2026-12-30）
    say(f'去掉开发备注：{strip_notes(game / "data")} 个数据文件')
    # 2) 要放进 .app/Contents/Resources/app 的：后台（只要运行用得到的）、手机网页、game/data、两份 node
    (app / 'backend').mkdir(parents=True)
    for f in sorted((ROOT / 'backend').iterdir()):
        if f.is_file() and f.suffix in ('.js', '.json') and f.name not in ('bye.js', 'package-lock.json', 'phone.json', 'remotes.json', 'settings.json', 'tools.json') and not f.name.startswith('state'): shutil.copy(f, app / 'backend' / f.name)
    shutil.copytree(ROOT / 'backend/adapters', app / 'backend/adapters')
    shutil.copytree(ROOT / 'backend/vendor', app / 'backend/vendor')
    shutil.copytree(ROOT / 'backend/node_modules/ws', app / 'backend/node_modules/ws')
    shutil.copytree(ROOT / 'web', app / 'web')
    pj = app / 'backend/package.json'; d = json.loads(pj.read_text(encoding='utf-8')); d.get('dependencies', {}).pop('opencode-ai', None); pj.write_text(json.dumps(d, ensure_ascii=False, indent=1), encoding='utf-8')
    shutil.copytree(ROOT / 'game/data', app / 'game/data', ignore=shutil.ignore_patterns('*.import', '*.uid'))
    strip_notes(app / 'game/data')
    for arch, n in nodes.items():
        (app / f'node-{arch}').mkdir(); (app / f'node-{arch}' / 'node').write_bytes(n['bin/node'])
    # 3) 塞进模板副本：macos_template.app/Contents/Resources/app/…，node 带可执行权限
    aug = template_dirs()[0] / 'macos_with_app.zip'                       # 放在 Godot 自己的模板文件夹（路径里没有用户名），导出完就删
    aug.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(tmpl) as src, zipfile.ZipFile(aug, 'w', zipfile.ZIP_DEFLATED, compresslevel=1) as dst:
        for i in src.infolist(): dst.writestr(i, src.read(i.filename))
        for f in sorted(app.rglob('*')):
            if f.is_file():
                zi = zipfile.ZipInfo('macos_template.app/Contents/Resources/app/' + f.relative_to(app).as_posix(), (2026, 12, 29, 0, 0, 0))
                zi.external_attr = ((0o100755 if f.name == 'node' else 0o100644) << 16); zi.create_system = 3; zi.compress_type = zipfile.ZIP_DEFLATED
                dst.writestr(zi, f.read_bytes())
    (game / 'export_presets.cfg').write_text(PRESET.replace('@TEMPLATE@', aug.as_posix()).replace('@VERSION@', VERSION), encoding='utf-8', newline='\n')
    # 4) 导出（Godot 自带 ad-hoc 签名，把塞进去的文件也算进签名里）
    say('导入……'); run(GODOT, '--headless', '--import', '--path', game)
    exported = t / 'export' / f'{APP}.zip'; exported.parent.mkdir()
    say('导出……')
    try:
        run(GODOT, '--headless', '--path', game, '--export-release', 'macOS', exported)
    finally:
        aug.unlink(missing_ok=True)
    (game / 'export_presets.cfg').unlink()                                 # 不进包（下面再核对一遍 .pck 里没有它）
    # 5) 摊开：核对东西都在、node 能执行、签过名；再加使用说明和许可
    top = t / OUT_NAME; top.mkdir()
    modes = {}
    with zipfile.ZipFile(exported) as z:
        for i in z.infolist():
            name = i.filename
            if '..' in pathlib.PurePosixPath(name).parts or name.startswith('/'): sys.exit(f'导出的包里有奇怪的路径：{name}')
            first, _, rest = name.partition('/')
            if first.endswith('.app'):                                     # Godot 按项目名（动物工友会.app）起名；换成英文名。签名只管 Contents 里面，改外层文件夹名不影响
                name = f'{APP}.app/{rest}'
            modes[name] = (i.external_attr >> 16) & 0o777
            if name.endswith('/'): (top / name).mkdir(parents=True, exist_ok=True); continue
            (top / name).parent.mkdir(parents=True, exist_ok=True); (top / name).write_bytes(z.read(i))
    base = f'{APP}.app/Contents'
    need = [f'{base}/Resources/app/{x}' for x in ('node-arm64/node', 'node-x64/node', 'backend/server.js', 'web/index.html', 'game/data/layouts/starship.json')] + [f'{base}/Info.plist', f'{base}/_CodeSignature/CodeResources']
    miss = [n for n in need if not (top / n).is_file()]
    if miss: sys.exit('导出的 .app 里少了：\n' + '\n'.join(miss) + '\n导出的包里是这些（前 20 个）：\n' + '\n'.join(sorted(modes)[:20]) + f'\n……共 {len(modes)} 个；带 Resources/app 的 {sum("Resources/app" in n for n in modes)} 个')
    exe = [n for n in modes if n.startswith(f'{base}/MacOS/') and not n.endswith('/')]
    say(f'主程序：{exe}；node 权限：{oct(modes.get(need[0], 0))} / {oct(modes.get(need[1], 0))}')
    lic = top / 'licenses'; shutil.copytree(PACK / 'licenses', lic)
    run(GODOT, '--headless', '--script', PACK / 'licenses.gd', '--', lic / 'Godot.txt')
    (lic / 'Node.txt').write_bytes(nodes['arm64']['LICENSE'])                  # 和包里这份 Node 一起的许可
    shutil.copy(ROOT / 'backend/node_modules/ws/LICENSE', lic / 'ws.txt'); shutil.copy(ROOT / 'game/assets/music/CREDITS.md', lic / '音乐和录音.md')
    for f in ('LICENSE', 'THIRD_PARTY_NOTICES.md'):
        if (ROOT / f).exists(): shutil.copy(ROOT / f, lic / f)
    (top / '使用说明.txt').write_text((PACK / '使用说明_mac.txt').read_text(encoding='utf-8').replace('@VERSION@', VERSION), encoding='utf-8', newline='\n')
    # 6) 私人信息检查（和 pack.py 同一套）
    user = os.environ.get('USERNAME', ''); home = os.environ.get('USERPROFILE', '')
    mail = subprocess.run(['git', 'config', 'user.email'], capture_output=True, text=True, cwd=ROOT).stdout.strip() if shutil.which('git') else ''
    ts = re.findall(r'\b100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.\d{1,3}\.\d{1,3}\b', subprocess.run(['ipconfig'], capture_output=True, text=True, errors='replace').stdout) if os.name == 'nt' else []
    words = [w for w in {user, home, os.environ.get('COMPUTERNAME', ''), mail, mail.split('@')[0].split('+')[-1], *ts,
                         str(ROOT), ROOT.as_posix(), str(ROOT).replace('\\', '\\\\'), str(ROOT.parent), ROOT.parent.as_posix(), str(ROOT.parent).replace('\\', '\\\\'),
                         *os.environ.get('PACK_SECRET', '').split(','),
                         *(l.strip() for l in ((ROOT / '.private_words').read_text(encoding='utf-8').splitlines() if (ROOT / '.private_words').exists() else []) if not l.startswith('#'))} if len(w) > 3]
    known = {'bcc18b79-ba16-442f-80c4-8a59c30c463b', '258eafa5-e914-47da-95ca-c5ab0dc85b11', '11111111-2222-3333-4444-555555555555'}
    uuid = re.compile(rb'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b')
    # 老板自己决定公开的名字（项目根目录 .public_words，一行一个，比如署名用的 GitHub 用户名，2026-12-30）：查之前先从内容里去掉，免得它里面碰巧带着用户名之类被拦
    public = [l.strip().lower().encode() for l in ((ROOT / '.public_words').read_text(encoding='utf-8').splitlines() if (ROOT / '.public_words').exists() else []) if l.strip() and not l.startswith('#')]
    leak = []
    for f in [*top.rglob('*'), *game.rglob('*')]:                          # 导出后脚本是压缩的，所以源文件也查一遍
        if not f.is_file() or (f.name == 'node' and f.parent.name.startswith('node-')): continue      # 官网原样的 node
        big = f.parent.name == 'MacOS' or f.suffix == '.pck'
        b = f.read_bytes().lower()
        for x in public:
            b = b.replace(x, b'').replace(x.decode().encode('utf-16-le'), b'')
        if f.suffix == '.pck' and (b'custom_template/release' in b or b'macos_with_app' in b):
            leak.append(f'{f.relative_to(t)}：导出设置混进了包里')
        leak += [f'{f.relative_to(t)}：{w}' for w in words if (len(w) >= 6 or not big) and (w.lower().encode() in b or w.lower().encode('utf-16-le') in b)]
        if f.suffix in ('.js', '.json', '.gd', '.txt', '.md', '.html', '.css', '.cfg', '.tscn', '.gdshader', '.plist'):
            leak += [f'{f.relative_to(t)}：对话编号 {u.decode()}' for u in set(uuid.findall(b)) if u.decode() not in known]
        if f.name in ('state.json', 'phone.json', 'machine.key', 'remotes.json', 'settings.json', 'tools.json') or '存档' in f.parts or any(x in ('.claude', '.codex') for x in f.parts):
            leak.append(f'{f.relative_to(t)}：不该进包的文件')
    if leak: sys.exit('里面有私人信息，没有打包：\n' + '\n'.join(leak))
    files = sorted(f for f in top.rglob('*') if f.is_file()); size = sum(f.stat().st_size for f in files)
    if a.test:
        dst = out / OUT_NAME
        if dst.exists(): shutil.rmtree(dst)
        shutil.copytree(top, dst); say(f'摊开在 {dst}，{size / 1e6:.0f} MB')
    else:
        z = out / f'{OUT_NAME}-{VERSION}.zip'
        with zipfile.ZipFile(z, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as o:
            for f in files:                                                     # 权限照导出时的（主程序、node 要能执行）
                rel = f.relative_to(top).as_posix(); zi = zipfile.ZipInfo(f'{OUT_NAME}/{rel}', (2026, 12, 29, 0, 0, 0))
                mode = modes.get(rel, 0) or 0o644
                if rel.endswith('/node') or rel.startswith(f'{base}/MacOS/'): mode |= 0o755
                zi.external_attr = ((stat.S_IFREG | mode) << 16); zi.create_system = 3; zi.compress_type = zipfile.ZIP_DEFLATED
                o.writestr(zi, f.read_bytes())
        say(f'{z}，{z.stat().st_size / 1e6:.0f} MB，解开后 {size / 1e6:.0f} MB，{len(files)} 个文件')
