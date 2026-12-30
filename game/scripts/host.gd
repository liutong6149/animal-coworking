class_name Host
extends RefCounted
## 封装好的游戏自己把后台带起来，关游戏时请它收尾。平时开发用 tools/start.ps1，这里什么都不做。
## 放法：Windows 是 动物工友会.exe 旁边的 app 文件夹里有 node.exe、backend、game/data。存档在用户文件夹的 AnimalOffice 里。
## Mac（测试版，2026-12-29）：Animal Coworking.app/Contents/Resources/app 里有 node-arm64/node、node-x64/node、backend、game/data；存档在 ~/AnimalOffice。
const PORT := 8771                 ## 和开发版（8761）错开，两个可以同时开
const LOCK := 8770                 ## 占着它，免得同一份存档开两次
static var mine := false           ## 后台是我开的
static var twice := false          ## 已经开着一个了
static var _pid := 0
static var _tries := 0
static var _lock: TCPServer

static func mac() -> bool:
	return OS.get_name() == "macOS"

static func home() -> String:
	if OS.has_environment("OFFICE_HOME"):
		return OS.get_environment("OFFICE_HOME")
	if mac():
		return OS.get_environment("HOME").path_join("AnimalOffice")
	return OS.get_environment("USERPROFILE").replace("\\", "/").path_join("AnimalOffice")

static func boot() -> void:
	if OS.has_feature("template") and OS.get_environment("OFFICE_HOSTED") == "1":      # 读档后游戏自己重开：新进程继承了上一个游戏设的这些，但那个后台已经退了。当没有，重新带一个（用户 2026-12-29：读档重开后连不上后台）
		for k in ["OFFICE_PORT", "OFFICE_KEY", "OFFICE_HOSTED"]:
			OS.unset_environment(k)
	if not OS.has_feature("template") or OS.has_environment("OFFICE_PORT"):
		return
	_lock = TCPServer.new()
	twice = _lock.listen(LOCK, "127.0.0.1") != OK
	if twice:
		return
	DirAccess.make_dir_recursive_absolute(home())
	for x in [["OFFICE_HOME", home()], ["OFFICE_PORT", str(PORT)], ["OFFICE_KEY", Crypto.new().generate_random_bytes(16).hex_encode()], ["OFFICE_AUTO", "1"], ["OFFICE_HOSTED", "1"], ["OFFICE_PHONE_PORT", "8772"]]:      # 手机遥控：打包版用 8772，开发版（start.ps1）用 8762，同一台电脑两个能一起开（2026-12-29）
		OS.set_environment(x[0], x[1])
	if mac():
		_mac_path()
	mine = true
	tend()

## Mac 上从访达打开的程序，PATH 只有 /usr/bin:/bin:/usr/sbin:/sbin：补上常装命令行工具的地方（Homebrew、npm、Claude Code 自己的安装位置），
## 最后再加上包里带的 node，没装 node 的电脑上用 npm 装的 claude、codex（开头是 #!/usr/bin/env node）也能跑
static func _mac_path() -> void:
	var h := OS.get_environment("HOME")
	var dirs: PackedStringArray = OS.get_environment("PATH").split(":", false)
	for d in ["/opt/homebrew/bin", "/usr/local/bin", h.path_join(".local/bin"), h.path_join(".npm-global/bin"), h.path_join(".bun/bin"), h.path_join(".claude/local"), _app().path_join(_node_dir())]:
		if not d in dirs:
			dirs.append(d)
	OS.set_environment("PATH", ":".join(dirs))

## 包里带的东西在哪：Windows 是 exe 旁边的 app；Mac 是 .app/Contents/Resources/app（可执行文件在 Contents/MacOS 里）
static func _app() -> String:
	if mac():
		return OS.get_executable_path().get_base_dir().get_base_dir().path_join("Resources/app")
	return OS.get_executable_path().get_base_dir().path_join("app")

## Mac 版带了两份 node：Apple 芯片的和 Intel 的，按这台电脑挑
static func _node_dir() -> String:
	return "node-arm64" if OS.has_feature("arm64") else "node-x64"

## 后台不在了就再开一次；老是开不起来就算了
static func tend() -> void:
	if not mine or _tries >= 5 or _pid and OS.is_process_running(_pid):
		return
	_tries += 1
	var app := _app()
	if mac():
		_pid = OS.create_process(app.path_join(_node_dir()).path_join("node"), [app.path_join("backend/server.js")])
		return
	_pid = OS.create_process(app.path_join("node.exe").replace("/", "\\"), [app.path_join("backend/server.js").replace("/", "\\")])
