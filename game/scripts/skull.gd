class_name Skull
extends RefCounted
## 脑袋的外形：从头心往各个方向，表面有多远。手臂用它来避开脑袋，换物种、戴耳机都自动对。
const CENTER := Vector3(0, 0.165, 0)      ## 头心，相对脖子（art/scripts/animals.py 的 HC）
const A := 36
const B := 18
static var _all := {}
var _r := PackedFloat32Array()

static func of(id: String, head: Node3D) -> Skull:
	if not _all.has(id):
		var s := Skull.new()
		s._r.resize(A * (B + 1))
		s._add(head as MeshInstance3D, Transform3D.IDENTITY)
		for m: MeshInstance3D in head.find_children("*", "MeshInstance3D", true, false):
			if m.has_meta("bulky"):
				var t := Transform3D.IDENTITY
				var n: Node = m
				while n != head:
					t = (n as Node3D).transform * t
					n = n.get_parent()
				s._add(m, t)
		s._fill()
		_all[id] = s
	return _all[id]

func _add(m: MeshInstance3D, t: Transform3D) -> void:
	for i in m.mesh.get_surface_count():
		for v: Vector3 in m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var d := t * v - CENTER
			var g := _grid(d)
			var k := int(roundf(g.y)) * A + int(roundf(g.x)) % A
			_r[k] = maxf(_r[k], d.length())

## 两极整圈取同一个值；没有顶点落到的格子用旁边的
func _fill() -> void:
	for y in [0, B]:
		var big := 0.0
		for x in A:
			big = maxf(big, _r[y * A + x])
		for x in A:
			_r[y * A + x] = big
	for y in range(1, B):
		for x in A:
			if _r[y * A + x] == 0.0:
				_r[y * A + x] = maxf(_r[y * A + (x + 1) % A], _r[y * A + (x + A - 1) % A])
				if _r[y * A + x] == 0.0:
					_r[y * A + x] = _r[(y - 1) * A + x]

func _grid(d: Vector3) -> Vector2:
	return Vector2(fposmod(atan2(d.x, d.z) / TAU, 1.0) * A, acos(clampf(d.normalized().y, -1, 1)) / PI * B)

## 点（头的坐标）离脑袋表面多远；负数是在里面
func gap(p: Vector3) -> float:
	var d := p - CENTER
	var g := _grid(d)
	var x := int(g.x)
	var y := mini(int(g.y), B - 1)
	var fx := g.x - x
	var fy := g.y - y
	var r := lerpf(lerpf(_r[y * A + x % A], _r[y * A + (x + 1) % A], fx), lerpf(_r[(y + 1) * A + x % A], _r[(y + 1) * A + (x + 1) % A], fx), fy)
	return d.length() - r
