extends SceneTree
## 把 Godot 和它用到的开源部件的许可写成文本
func _init() -> void:
	var out := Engine.get_license_text() + "\n\n"
	for c in Engine.get_copyright_info():
		out += "\n== %s\n" % c["name"]
		for p in c["parts"]:
			out += "\n".join(Array(p["copyright"]).map(func(x): return "(c) " + x)) + "\n许可：" + p["license"] + "\n"
	var l := Engine.get_license_info()
	for k in l:
		out += "\n\n======== %s ========\n%s" % [k, l[k]]
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string(out)
	f.close()
	quit()
