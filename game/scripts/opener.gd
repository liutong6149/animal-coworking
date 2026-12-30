class_name Opener
extends RefCounted
## 用电脑上的程序打开员工做的文件，在游戏外面弹窗。只开看一眼不会出事的几种：
## PDF、图片、视频交给默认程序；文字和代码只用编辑器打开，绝不"运行"（在 Windows 里双击 .py、.js 是会执行的）。
const VIEW := ["pdf", "png", "jpg", "jpeg", "webp", "gif", "bmp", "mp4", "webm", "mov", "mkv"]
const EDIT := ["md", "txt", "tex", "bib", "csv", "tsv", "json", "yaml", "yml", "toml", "html", "htm", "css", "py", "js", "mjs", "ts", "tsx", "jsx", "c", "h", "cpp", "cs", "rs", "go", "java", "jl", "m", "r", "sh", "ps1", "gd", "gdshader", "lua", "sql", "ipynb"]
static var dry := false            ## 测试时只记下来，不真的打开
static var did: Array = []

## 用什么开：view 默认程序，edit 编辑器，空着就是不能开
static func way(file: String) -> String:
	var f := file.replace("\\", "/")
	# 只认本机磁盘上的普通路径：别的电脑上的（\\主机\…）、带附加流的（a.txt:b.pdf）都不要
	if Host.mac():                                 # Mac：/ 开头的本机路径（//… 是网络位置，不要）
		if not _on_disk(f) or f.length() < 3 or f.ends_with(" ") or f.ends_with("."):
			return ""
	elif f.length() < 4 or f[1] != ":" or f[2] != "/" or f.count(":") != 1 or f.ends_with(" ") or f.ends_with("."):
		return ""
	var e := f.get_extension().to_lower()
	if e == "svg":
		return "view" if _plain_svg(f) else "edit"
	return "view" if e in VIEW else "edit" if e in EDIT else ""

## SVG 会用浏览器打开，里面能藏脚本。有脚本或指向外面的，就当代码看
static func _plain_svg(f: String) -> bool:
	var a := FileAccess.open(f, FileAccess.READ)
	if a == null or a.get_length() > 8000000:
		return false
	var bad := RegEx.create_from_string("(?i)<\\s*(script|foreignObject|iframe|embed|object|handler)|<!ENTITY|<\\?xml-stylesheet|\\son\\w+\\s*=|javascript:|attributeName\\s*=\\s*[\"']?\\s*(xlink:)?href|href\\s*=\\s*[\"']?\\s*(?![\"'#\\s]|data:image/(png|jpe?g|webp|gif))")
	return bad.search(a.get_as_text()) == null

## 打开；返回要告诉玩家的话
static func open(file: String) -> String:
	var how := way(file)
	if how == "":
		return Lang.t("这种文件不能直接打开，可以点“在文件夹里显示”去找") if file.get_extension() else Lang.t("这个文件不能直接打开")
	if not FileAccess.file_exists(file):
		return Lang.t("文件已经不在了")
	var path := file if Host.mac() else file.replace("/", "\\")
	var tool := "" if how == "view" else _editor()
	if dry:
		did.append([how, path])
	elif Host.mac() and how == "edit":             # Mac：有 VS Code 用它的 code 命令，没有就用系统的文本编辑器（open -t），都只是打开、不运行
		OS.unset_environment("ELECTRON_RUN_AS_NODE")
		if (OS.create_process(tool, [path]) if tool else OS.create_process("/usr/bin/open", ["-t", path])) <= 0:
			return Lang.t("没能打开")
	elif how == "view":
		if OS.shell_open(path) != OK:
			return Lang.t("没能打开")
	else:
		OS.unset_environment("ELECTRON_RUN_AS_NODE")          # 带着它启动 VS Code，会变成运行这个文件
		if OS.create_process(tool, [path]) <= 0:
			return Lang.t("没能打开")
	return Lang.t("正在打开 %s") % file.get_file() + (Lang.t("（网页先按代码看）") if file.get_extension().to_lower() in ["html", "htm"] else "")

## 只认本机磁盘上的普通位置（X:/…）：网络位置（\\主机\…，打开会去连那台电脑）、带附加流的都不要
static func _on_disk(f: String) -> bool:
	if Host.mac():                                 # Mac：/ 开头的本机路径；//… 是网络位置，带冒号的不要
		return f.begins_with("/") and not f.begins_with("//") and not ":" in f
	return f.length() >= 3 and f[1] == ":" and f[2] == "/" and f.count(":") == 1 and not f.begins_with("//")

## 对话里点了指向文件夹的链接：在资源管理器里打开它（2026-12-28 用户要的）
static func explore(dir: String) -> String:
	var d := dir.replace("\\", "/").trim_suffix("/")
	if not _on_disk(d + "/"):
		return Lang.t("这个位置不在这台电脑的磁盘上，打不开")
	if not DirAccess.dir_exists_absolute(d):
		return Lang.t("文件夹已经不在了")
	var name := d.get_file() if d.get_file() != "" else d
	if dry:
		did.append(["explore", d])
	elif OS.shell_open((d + "/") if Host.mac() else (d.replace("/", "\\") + "\\")) != OK:
		return Lang.t("没能打开")
	return (Lang.t("在访达里打开了 %s") if Host.mac() else Lang.t("在资源管理器里打开了 %s")) % name

## 对话里点了指向“游戏里显示不了”的文件的链接：打开它所在的文件夹、选中它，不运行它（2026-12-28 用户要的）
static func reveal(file: String) -> String:
	var f := file.replace("\\", "/")
	if not _on_disk(f):
		return Lang.t("这个位置不在这台电脑的磁盘上，打不开")
	if not FileAccess.file_exists(f):
		return Lang.t("文件已经不在了")
	if dry:
		did.append(["reveal", f])
	else:
		OS.shell_show_in_file_manager(f if Host.mac() else f.replace("/", "\\"), true)
	return Lang.t("%s 在游戏里显示不了，打开了它所在的文件夹") % f.get_file()

## 在 VS Code 里打开员工的文件夹：Claude Code 插件的对话列表里能看到 ta 的对话
## away：在别处上班的，写着怎么连过去（ssh-remote+主机、wsl+名字），由 VS Code 自己的远程插件去连
static func folder(dir: String, away := "") -> String:
	var code := _editor()
	if not (code.ends_with("/bin/code") if Host.mac() else code.ends_with("Code.exe")):
		return Lang.t("这台电脑上没有找到 VS Code")
	if away:
		var at := dir
		if at.length() > 2 and at[1] == ":":      # 那边是 Windows（C:\Users\<用户名>\…）：VS Code 要的是 /C:/Users/<用户名>/…（2026-12-29）
			at = "/" + at.replace("\\", "/")
		var uri := "vscode-remote://%s%s" % [away, at.uri_encode().replace("%2F", "/")]
		if dry:
			did.append(["away", uri])
			return Lang.t("在 VS Code 里打开那边的文件夹")
		OS.unset_environment("ELECTRON_RUN_AS_NODE")
		if OS.create_process(code, ["--new-window", "--folder-uri", uri]) <= 0:
			return Lang.t("没能打开")
		return Lang.t("在 VS Code 里打开了那边的文件夹（要装官方的 Remote - SSH 或 WSL 插件）")
	if not DirAccess.dir_exists_absolute(dir):
		return Lang.t("文件夹已经不在了")
	if dry:
		did.append(["folder", dir])
		return Lang.t("在 VS Code 里打开 ta 的文件夹")
	OS.unset_environment("ELECTRON_RUN_AS_NODE")
	if OS.create_process(code, ["--new-window", dir if Host.mac() else dir.replace("/", "\\")]) <= 0:
		return Lang.t("没能打开")
	return Lang.t("在 VS Code 里打开了 ta 的文件夹：点 Claude 图标，在对话列表里就能看到")

## 开一个终端，在 ta 的文件夹里接着 ta 的 Claude Code 对话（游戏外也能看、能接着聊）。
## session 是对话编号（只认这种格式，免得混进别的命令）；config 是另一个存对话的文件夹（CLAUDE_CONFIG_DIR）
static func terminal(dir: String, session: String, config := "") -> String:
	if not RegEx.create_from_string("^[0-9a-f-]{36}$").search(session):
		return Lang.t("ta 还没有对话：先给 ta 派一件活")
	if not DirAccess.dir_exists_absolute(dir) or "\"" in dir or "\"" in config:
		return Lang.t("文件夹已经不在了")
	if Host.mac():                                 # Mac：叫“终端”开一个窗口跑这一行（路径里不许有引号、反斜杠，免得拼坏命令）
		if _quoted(dir) or _quoted(config):
			return Lang.t("文件夹已经不在了")
		var cmd := "cd '%s' && %sclaude --resume %s" % [dir, ("CLAUDE_CONFIG_DIR='%s' " % config) if config else "", session]
		if dry:
			did.append(["terminal", cmd])
		elif not _mac_terminal(cmd):
			return Lang.t("没能打开终端")
		return Lang.t("在新开的终端里接着 ta 的对话。终端开着时，游戏里给 ta 派活会另开一条分支，不和那边一起写")
	var line := "cd /d \"%s\" && %sclaude --resume %s" % [dir.replace("/", "\\"), ("set \"CLAUDE_CONFIG_DIR=%s\" && " % config.replace("/", "\\")) if config else "", session]
	if dry:
		did.append(["terminal", line])
	elif OS.create_process("cmd.exe", ["/k", line], true) <= 0:
		return Lang.t("没能打开终端")
	return Lang.t("在新开的终端里接着 ta 的对话。终端开着时，游戏里给 ta 派活会另开一条分支，不和那边一起写")

## 开一个终端窗口用 ssh 连这台远程电脑：第一次连要玩家自己核对对方身份。地址由后台检查过，只有字母数字和 . - _ @
static func ssh(h: Dictionary) -> String:
	var args: PackedStringArray = ["/k", "ssh"]
	if h.get("port"):
		args.append_array(["-p", str(int(h["port"]))])
	if h.get("key"):
		args.append_array(["-i", h["key"]])
	args.append(h["host"])
	if Host.mac():                                 # Mac：同样的 ssh 命令交给“终端”，每一段用单引号包起来
		var parts := args.slice(1)
		if Array(parts).any(func(x): return _quoted(String(x))):
			return Lang.t("没能打开终端")
		var cmd := " ".join(Array(parts).map(func(x): return "'%s'" % x))
		if dry:
			did.append(["ssh", parts])
		elif not _mac_terminal(cmd):
			return Lang.t("没能打开终端")
		return Lang.t("在新开的终端里连 %s：核对身份后输入 yes；连上了就关掉那个窗口，回来点“刷新”") % h["name"]
	if dry:
		did.append(["ssh", args])
	elif OS.create_process("cmd.exe", args, true) <= 0:
		return Lang.t("没能打开终端")
	return Lang.t("在新开的终端里连 %s：核对身份后输入 yes；连上了就关掉那个窗口，回来点“刷新”") % h["name"]

static func _editor() -> String:
	if Host.mac():                                 # Mac：VS Code 自带的 code 命令（装在“应用程序”里）；没有返回空，用系统文本编辑器
		for a in ["/Applications", OS.get_environment("HOME").path_join("Applications")]:
			var f: String = a.path_join("Visual Studio Code.app/Contents/Resources/app/bin/code")
			if FileAccess.file_exists(f):
				return f
		return ""
	for p in [["LOCALAPPDATA", "Programs/Microsoft VS Code/Code.exe"], ["ProgramFiles", "Microsoft VS Code/Code.exe"]]:
		var f := OS.get_environment(p[0]).path_join(p[1])
		if OS.get_environment(p[0]) and FileAccess.file_exists(f):
			return f.replace("/", "\\")
	return OS.get_environment("SystemRoot").path_join("System32/notepad.exe").replace("/", "\\")

## Mac：拼进命令里的路径不许带引号、反斜杠（只用单引号包起来，带了就拼坏了）
static func _quoted(s: String) -> bool:
	return "'" in s or "\"" in s or s.contains(char(92))

## Mac：让“终端”开一个新窗口跑一行命令（osascript 是系统自带的）
static func _mac_terminal(cmd: String) -> bool:
	return OS.create_process("/usr/bin/osascript", ["-e", "tell application \"Terminal\" to do script \"%s\"" % cmd, "-e", "tell application \"Terminal\" to activate"]) > 0
