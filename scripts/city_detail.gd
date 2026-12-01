extends Node
## 城市细化：路缘、人行道砖、车道线、井盖、路灯/信号灯、楼面窗框、雨棚招牌、屋顶设备。
## 全部是程序化网格 + MultiMesh，不改 city.gd 的街区和地标。
## 画质：最高/高 = 全套；标准 = 减窗、减天线；低 = 只留路缘、砖面、边线和稀疏路灯。
## 窗和灯的自发光读全局 tod_lamp，T 键切换白天/日落/夜晚时不用重建。

const CELL := 90.0
const BLOCK := 66.0
const GATE_Z := 112.0

const TOON := preload("res://shaders/toon.gdshader")
const PROP := preload("res://shaders/city_prop.gdshader")
const GLOW := preload("res://shaders/window_glow.gdshader")
const ASPHALT := preload("res://shaders/asphalt.gdshader")
const PAVING := preload("res://shaders/paving.gdshader")

const SHOP_WORDS := ["拉面", "书店", "咖啡", "面包", "五金", "理发", "花店", "杂货",
	"药房", "茶馆", "照相", "汽水"]

var _gfx: Node
var _root: Node3D
var _seen := -999
var _level := 2
var _rng := RandomNumberGenerator.new()
var _xf: Dictionary = {}
var _cols: Dictionary = {}
var _labels := 0
var _font_res: Font
var _box_mesh: BoxMesh
var _cyl_mesh: CylinderMesh
var _sph_mesh: SphereMesh
var _curb_mesh: ArrayMesh
var _prop_mat: ShaderMaterial
var _glow_mat: ShaderMaterial
var _pave_mat: ShaderMaterial
var _asphalt_mat: ShaderMaterial
var _curb_mat: ShaderMaterial


func dress(gfx: Node) -> void:
	_gfx = gfx
	if not is_in_group("city_detail"):
		add_to_group("city_detail")
	var preset := 0
	if gfx != null and "preset" in gfx:
		preset = int(gfx.preset)
	_seen = preset
	_rebuild()


func on_quality(preset: int) -> void:
	if preset == _seen:
		return
	_seen = preset
	_rebuild()


func _process(_delta: float) -> void:
	# F4 改画质时卸掉道具。不改 graphics.gd，避免和画质分支冲突。
	if _gfx == null or not ("preset" in _gfx):
		return
	var preset := int(_gfx.preset)
	if preset == _seen:
		return
	_seen = preset
	_rebuild()


func _rebuild() -> void:
	_level = 0 if _seen >= 3 else (1 if _seen == 2 else 2)
	if _root != null:
		_root.free()
		_root = null
	_root = Node3D.new()
	_root.name = "Dressing"
	add_child(_root)
	_xf.clear()
	_cols.clear()
	_labels = 0
	_rng.seed = 90210
	_road_surface()
	_curbs_and_walks()
	_lanes()
	_manholes()
	_crossings()
	_streetlights()
	var buildings := _buildings()
	_flush()
	_hide_plain_lamps()
	print("CITYDETAIL level=%d buildings=%d box=%d glass=%d cyl=%d curb=%d" % [
		_level, buildings, _count("box"), _count("glass"), _count("cyl"), _count("curb")])


func _count(key: String) -> int:
	if not _xf.has(key):
		return 0
	return (_xf[key] as Array).size()


# ---------- 路面 ----------

func _road_surface() -> void:
	# 单独铺一层柏油，盖住车道，不改 city.gd 里那块大地板的合批。
	# 顶面约 y=0.012。原车道线顶在 0.07，白线仍盖在柏油上面。
	if _asphalt_mat == null:
		_asphalt_mat = ShaderMaterial.new()
		_asphalt_mat.shader = ASPHALT
	_asphalt_mat.set_shader_parameter("detail", 0.25 if _level == 0 else 1.0)
	var y := 0.006
	var h := 0.012
	var width := 23.2
	var extent := 4.0 * CELL + 36.0
	for r in range(-4, 5):
		var p := float(r) * CELL
		_push("road", Transform3D(Basis.from_scale(Vector3(width, h, extent * 2.0)), Vector3(p, y, 0.0)), Color.WHITE)
	var edges: Array[float] = []
	for r in range(-4, 5):
		edges.append(float(r) * CELL)
	for r in range(-4, 5):
		var pz := float(r) * CELL
		var prev := -extent
		for edge in edges:
			var a := prev
			var b := edge - width * 0.5
			if b - a > 1.5:
				_push("road", Transform3D(Basis.from_scale(Vector3(b - a, h, width)), Vector3((a + b) * 0.5, y, pz)), Color.WHITE)
			prev = edge + width * 0.5
		if extent - prev > 1.5:
			_push("road", Transform3D(Basis.from_scale(Vector3(extent - prev, h, width)), Vector3((prev + extent) * 0.5, y, pz)), Color.WHITE)


func _hide_plain_lamps() -> void:
	var city := get_parent()
	if city == null:
		return
	for c in city.get_children():
		if c == self or not (c is MultiMeshInstance3D):
			continue
		var mm: MultiMesh = (c as MultiMeshInstance3D).multimesh
		if mm == null or mm.instance_count < 80:
			continue
		var mesh := mm.mesh
		if mesh is CylinderMesh:
			var cy := mesh as CylinderMesh
			if cy.height > 5.4 and cy.height < 6.6 and cy.top_radius < 0.2:
				(c as Node3D).visible = false
		elif mesh is SphereMesh:
			var sp := mesh as SphereMesh
			if sp.radius > 0.2 and sp.radius < 0.5:
				(c as Node3D).visible = false


func _curbs_and_walks() -> void:
	if _pave_mat == null:
		_pave_mat = ShaderMaterial.new()
		_pave_mat.shader = PAVING
	_pave_mat.set_shader_parameter("detail", 0.15 if _level == 0 else 1.0)
	var seg := 3.0
	var n := int((BLOCK - 1.5) / seg)
	var span := float(n) * seg
	for ix in range(-4, 4):
		for iz in range(-4, 4):
			var cx := ix * CELL + CELL * 0.5
			var cz := iz * CELL + CELL * 0.5
			if not _landmark(cx, cz):
				var s := BLOCK - 0.9
				_push("pave", Transform3D(Basis.from_scale(Vector3(s, 0.025, s)), Vector3(cx, 0.138, cz)), Color.WHITE)
			var x0 := cx - span * 0.5 + seg * 0.5
			var z0 := cz - span * 0.5 + seg * 0.5
			for i in n:
				var x := x0 + float(i) * seg
				var z := z0 + float(i) * seg
				_curb_piece(Vector3(x, 0.0, cz + BLOCK * 0.5), seg, 0)
				_curb_piece(Vector3(x, 0.0, cz - BLOCK * 0.5), seg, 1)
				_curb_piece(Vector3(cx + BLOCK * 0.5, 0.0, z), seg, 2)
				_curb_piece(Vector3(cx - BLOCK * 0.5, 0.0, z), seg, 3)


func _curb_piece(at: Vector3, seg: float, side: int) -> void:
	# side: 0 北（路在 +Z）、1 南、2 东、3 西。低画质用方盒子代替斜切。
	if _level == 0:
		var center := at
		var size := Vector3(seg * 0.96, 0.15, 0.30)
		match side:
			0:
				center.z += 0.04
			1:
				center.z -= 0.04
			2:
				center.x += 0.04
				size = Vector3(0.30, 0.15, seg * 0.96)
			3:
				center.x -= 0.04
				size = Vector3(0.30, 0.15, seg * 0.96)
		center.y = 0.09
		_push("box", Transform3D(Basis.from_scale(size), center), _rgba("e7e0d4", 0.0))
		return
	var b := Basis()
	match side:
		0:
			b = Basis(Vector3(seg, 0, 0), Vector3.UP, Vector3(0, 0, 1))
		1:
			b = Basis(Vector3(-seg, 0, 0), Vector3.UP, Vector3(0, 0, -1))
		2:
			b = Basis(Vector3(0, 0, -seg), Vector3.UP, Vector3(1, 0, 0))
		3:
			b = Basis(Vector3(0, 0, seg), Vector3.UP, Vector3(-1, 0, 0))
	_push("curb", Transform3D(b, at), Color.WHITE)


func _lanes() -> void:
	var y := 0.055
	for k in range(-4, 4):
		var a0 := k * CELL + 17.5
		var a1 := (k + 1) * CELL - 17.5
		var mid := (a0 + a1) * 0.5
		var length := a1 - a0
		for r in range(-4, 5):
			var p := r * CELL
			_mark(Vector3(p - 10.6, y, mid), Vector3(0.15, 0.028, length))
			_mark(Vector3(p + 10.6, y, mid), Vector3(0.15, 0.028, length))
			_mark(Vector3(mid, y, p - 10.6), Vector3(length, 0.028, 0.15))
			_mark(Vector3(mid, y, p + 10.6), Vector3(length, 0.028, 0.15))
			if _level < 1:
				continue
			var t := a0 + 1.4
			while t < a1 - 1.0:
				for off in [3.5, -3.5]:
					_mark(Vector3(p + off, y, t), Vector3(0.12, 0.024, 2.4))
					_mark(Vector3(t, y, p + off), Vector3(2.4, 0.024, 0.12))
				if _level == 2:
					for off2 in [7.1, -7.1]:
						_mark(Vector3(p + off2, y, t), Vector3(0.11, 0.022, 2.2))
						_mark(Vector3(t, y, p + off2), Vector3(2.2, 0.022, 0.11))
				t += 8.0


func _manholes() -> void:
	if _level < 1:
		return
	var t := -328.0
	while t < 340.0:
		if not _near_cross(t, 14.0):
			for r in range(-4, 5):
				var p := r * CELL
				if not _in_gate(p + 4.7, t):
					_manhole(Vector3(p + 4.7, 0.028, t))
				if not _in_gate(t, p - 4.7):
					_manhole(Vector3(t, 0.028, p - 4.7))
		t += 54.0


func _manhole(at: Vector3) -> void:
	var iron := _rgba("6a7076", 0.0)
	var dark := _rgba("3e444a", 0.0)
	_cyl(at, 1.12, 0.045, iron)
	_cyl(at + Vector3(0, 0.02, 0), 0.78, 0.02, dark)
	_mark_colored(at + Vector3(0, 0.034, 0), Vector3(0.62, 0.012, 0.06), dark)
	_mark_colored(at + Vector3(0, 0.034, 0), Vector3(0.06, 0.012, 0.62), dark)


func _crossings() -> void:
	var y := 0.058
	var lim := 4
	for a in range(-lim, lim + 1):
		for b in range(-lim, lim + 1):
			var px := a * CELL
			var pz := b * CELL
			if _in_gate(px, pz) and absf(px) < 8.0:
				continue
			for s in [-1.0, 1.0]:
				_mark(Vector3(px, y, pz + s * 11.05), Vector3(15.5, 0.026, 0.14))
				_mark(Vector3(px, y, pz + s * 17.15), Vector3(15.5, 0.026, 0.14))
				_mark(Vector3(px + s * 11.05, y, pz), Vector3(0.14, 0.026, 15.5))
				_mark(Vector3(px + s * 17.15, y, pz), Vector3(0.14, 0.026, 15.5))
				_mark(Vector3(px, y + 0.004, pz + s * 19.3), Vector3(13.0, 0.03, 0.4))
				_mark(Vector3(px + s * 19.3, y + 0.004, pz), Vector3(0.4, 0.03, 13.0))
			if _level == 2:
				_tactile(px, pz)
	_signals()


func _tactile(px: float, pz: float) -> void:
	var yel := _rgba("d2b15c", 0.0)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(px + sx * 13.15, 0.168, pz + sz * 13.15)
			if _in_gate(c.x, c.z):
				continue
			for i in 3:
				for j in 3:
					var p := c + Vector3(sx * (float(i) - 1.0) * 0.26, 0.0, sz * (float(j) - 1.0) * 0.26)
					_push("box", Transform3D(Basis.from_scale(Vector3(0.14, 0.04, 0.14)), p), yel)


func _signals() -> void:
	if _level < 1:
		return
	var lim := 3 if _level == 2 else 1
	for a in range(-lim, lim + 1):
		for b in range(-lim, lim + 1):
			var px := float(a) * CELL
			var pz := float(b) * CELL
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var corner := Vector3(px + sx * 13.45, 0.0, pz + sz * 13.45)
					if _in_gate(corner.x, corner.z):
						continue
					_signal(corner, Vector3(-sx, 0.0, -sz).normalized())


func _signal(pos: Vector3, toward: Vector3) -> void:
	var h := 4.55
	var pole := _rgba("4e575f", 0.0)
	var housing := _rgba("23272b", 0.0)
	_cyl(pos + Vector3(0, 0.14 + h * 0.5, 0), 0.12, h, pole)
	var side := toward.cross(Vector3.UP)
	if side.length() < 0.01:
		return
	side = side.normalized()
	var arm := pos + Vector3(0, 0.14 + h - 0.06, 0) + toward * 0.85
	_push("box", _xf3(arm, toward, Vector3.UP, side, Vector3(1.75, 0.07, 0.07)), pole)
	var head := pos + Vector3(0, 0.14 + h - 0.72, 0) + toward * 1.75
	_push("box", _xf3(head, toward, Vector3.UP, side, Vector3(0.34, 1.02, 0.36)), housing)
	var cols := [Color("d04538"), Color("e2b23a"), Color("3eae52")]
	var emits := [0.28, 0.14, 1.05]
	for i in 3:
		var lp := head + Vector3.UP * (0.32 - float(i) * 0.32) + toward * 0.2
		_sph(lp, 0.15, cols[i], emits[i])


func _streetlights() -> void:
	var step := 84.0 if _level == 0 else 40.0
	var t := -332.0
	while t < 348.0:
		if not _near_cross(t, 7.5):
			for r in range(-4, 5):
				var p := r * CELL
				for s in [-1.0, 1.0]:
					var a := Vector3(p + s * 13.2, 0.0, t)
					if not _in_gate(a.x, a.z):
						_lamp(a, Vector3(-s, 0.0, 0.0))
					var b := Vector3(t, 0.0, p + s * 13.2)
					if not _in_gate(b.x, b.z):
						_lamp(b, Vector3(0.0, 0.0, -s))
		t += step


func _lamp(pos: Vector3, toward: Vector3) -> void:
	var h := 5.65
	var foot := 0.14
	var pole := _rgba("59636c", 0.0)
	var glow := _rgba("fff3c9", 1.15)
	_cyl(pos + Vector3(0, foot + h * 0.5, 0), 0.14, h, pole)
	if _level == 0:
		_sph(pos + Vector3(0, foot + h + 0.12, 0), 0.34, glow, 1.05)
		return
	var side := toward.cross(Vector3.UP).normalized()
	var arm := pos + Vector3(0, foot + h - 0.04, 0) + toward * 0.78
	_push("box", _xf3(arm, toward, Vector3.UP, side, Vector3(1.6, 0.07, 0.08)), pole)
	var head := pos + Vector3(0, foot + h - 0.1, 0) + toward * 1.62
	_push("box", _xf3(head, toward, Vector3.UP, side, Vector3(0.7, 0.1, 0.32)), glow)
	_sph(head - Vector3.UP * 0.1, 0.14, glow, 1.2)


# ---------- 楼 ----------

func _buildings() -> int:
	var city := get_parent()
	if city == null:
		return 0
	var n := 0
	for c in city.get_children():
		if c is MeshInstance3D and _dress_building(c as MeshInstance3D):
			n += 1
	return n


func _dress_building(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or not (mi.material_override is ShaderMaterial):
		return false
	var mat := mi.material_override as ShaderMaterial
	var sh := mat.shader
	if sh == null or not str(sh.resource_path).ends_with("toon_tex.gdshader"):
		return false
	var ab := mi.get_aabb()
	var gt := mi.global_transform
	var bx := gt.basis.x
	var by := gt.basis.y
	var bz := gt.basis.z
	var sx := ab.size.x * bx.length()
	var sy := ab.size.y * by.length()
	var sz := ab.size.z * bz.length()
	if sy < 7.0 or sx < 5.0 or sz < 5.0 or sy > 170.0 or maxf(sx, sz) > 70.0:
		return false
	var ax := bx.normalized()
	var ay := by.normalized()
	var az := bz.normalized()
	var o: Vector3 = gt * ab.position
	var pack := _pack(mat)
	var comm := pack == "comm" or (pack == "" and sy > 18.0)
	var rough := _rng.randf_range(0.58, 0.92)
	var metal := 0.0
	if comm and sy > 24.0:
		rough = _rng.randf_range(0.26, 0.48)
		metal = _rng.randf_range(0.03, 0.09)
	elif comm:
		rough = _rng.randf_range(0.4, 0.68)
	mi.set_instance_shader_parameter("mat_rough", rough)
	mi.set_instance_shader_parameter("mat_metal", metal)
	if _level < 1:
		return true
	var trim := _rgba(["efe6d8", "ddd2c2", "c9bfb0", "e4d0b8"][_rng.randi() % 4], 0.0)
	_pilasters(o, ax, ay, az, sx, sy, sz, trim)
	_plinth(o, ax, ay, az, sx, sz)
	if sy >= 16.0:
		_cornice(o, ax, ay, az, sx, sy, sz, trim)
	if sy > 22.0:
		_belts(o, ax, ay, az, sx, sy, sz, trim)
	var shop := false
	if comm and _rng.randf() < 0.7:
		shop = true
		_shopfront(o, ax, ay, az, sx, sz)
	if comm or sy > 16.0:
		_windows(o, ax, ay, az, sx, sy, sz, shop)
	if sy > 11.0 and sy < 52.0 and _rng.randf() < (0.48 if _level == 2 else 0.22):
		_balconies(o, ax, ay, az, sx, sy, sz, trim)
	_roof(o, ax, ay, az, sx, sy, sz, comm)
	return true


func _pilasters(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sy: float, sz: float, col: Color) -> void:
	var top := sy * (0.78 if sy < 16.0 else 0.955)
	var h := top - 0.2
	if h < 2.0:
		return
	var mid := 0.2 + h * 0.5
	for sxn in [-1.0, 1.0]:
		for szn in [-1.0, 1.0]:
			var u := 0.16 if sxn < 0.0 else sx - 0.16
			var v := 0.16 if szn < 0.0 else sz - 0.16
			var p := o + ax * u + ay * mid + az * v
			p += (ax * sxn + az * szn).normalized() * 0.1
			_push("box", _xf3(p, ax, ay, az, Vector3(0.26, h, 0.26)), col)


func _plinth(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sz: float) -> void:
	var col := _rgba("6c645b", 0.0)
	var y := 0.22
	_band(o + ay * y, ax, ay, az, sx, sz, 0.4, 0.14, col)


func _cornice(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sy: float, sz: float, col: Color) -> void:
	var y := sy * (0.8 if sy < 18.0 else 0.985)
	_band(o + ay * y, ax, ay, az, sx + 0.2, sz + 0.2, 0.42, 0.22, col)


func _belts(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sy: float, sz: float, col: Color) -> void:
	var y := 9.0
	var n := 0
	var cap := 4 if _level == 2 else 2
	while y < sy - 4.0 and n < cap:
		_band(o + ay * y, ax, ay, az, sx, sz, 0.16, 0.1, col)
		y += 8.0
		n += 1


func _band(base: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sz: float, h: float, depth: float, col: Color) -> void:
	# base 在这块腰带的垂直中心、建筑局部原点那一层
	var o := base - ay * 0.0
	_push("box", _xf3(o + ax * (sx * 0.5) + az * (sz + depth * 0.35), ax, ay, az, Vector3(sx + depth, h, depth)), col)
	_push("box", _xf3(o + ax * (sx * 0.5) + az * (-depth * 0.35), -ax, ay, -az, Vector3(sx + depth, h, depth)), col)
	_push("box", _xf3(o + az * (sz * 0.5) + ax * (sx + depth * 0.35), -az, ay, ax, Vector3(sz + depth, h, depth)), col)
	_push("box", _xf3(o + az * (sz * 0.5) + ax * (-depth * 0.35), az, ay, -ax, Vector3(sz + depth, h, depth)), col)


func _shopfront(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sz: float) -> void:
	var shop_w := clampf(sx * 0.48, 3.6, 8.2)
	var normal := az
	var wall := o + ax * (sx * 0.5) + az * sz
	var col := Color(["d4534a", "e08a32", "3c74a8", "3f8f55", "c6a15a", "8a4e86"][_rng.randi() % 6])
	var glass_w := maxf(shop_w - 1.55, 2.0)
	var g := wall + ax * (-0.55) + ay * 1.85 + normal * 0.07
	_push("glass", _xf3(g, ax, ay, normal, Vector3(glass_w, 2.45, 0.05)), Color(1, 0.25, 0, 1))
	var door := wall + ax * (glass_w * 0.5 - 0.15) + ay * 1.2 + normal * 0.09
	_push("box", _xf3(door, ax, ay, normal, Vector3(1.15, 2.25, 0.07)), _rgba("2b2826", 0.0))
	var aw := wall + ay * 3.22 + normal * 0.62
	var aw_col := _rgba_color(col, 0.0)
	_push("box", _xf3(aw, ax, ay, normal, Vector3(shop_w + 0.5, 0.07, 1.2)), aw_col)
	var lip := wall + ay * 3.02 + normal * 1.16
	_push("box", _xf3(lip, ax, ay, normal, Vector3(shop_w + 0.5, 0.28, 0.055)), _rgba_color(col.darkened(0.15), 0.0))
	var sign := wall + ay * 3.82 + normal * 0.08
	var sign_w := clampf(shop_w * 0.7, 2.6, 6.2)
	_push("box", _xf3(sign, ax, ay, normal, Vector3(sign_w, 0.7, 0.1)), _rgba_color(col.darkened(0.28), 0.42))
	if _level == 2 and _labels < 26:
		_sign_label(sign + normal * 0.08, normal, String(SHOP_WORDS[_rng.randi() % SHOP_WORDS.size()]))


func _windows(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sy: float, sz: float, shop: bool) -> void:
	var step_u := 3.2 if _level == 2 else 5.0
	var step_v := 3.5 if _level == 2 else 5.4
	var cap := 36 if _level == 2 else 14
	# 每个面的 origin 是「u=0」那个角，u 轴往面内走，法线朝外。
	_window_face(o + az * sz, ax, ay, az, sx, sy, shop, step_u, step_v, cap)
	_window_face(o + ax * sx, -ax, ay, -az, sx, sy, false, step_u, step_v, cap)
	_window_face(o + ax * sx + az * sz, -az, ay, ax, sz, sy, false, step_u, step_v, cap)
	_window_face(o, az, ay, -ax, sz, sy, false, step_u, step_v, cap)


func _window_face(origin: Vector3, u_axis: Vector3, ay: Vector3, normal: Vector3, width: float, height: float, shop: bool, step_u: float, step_v: float, cap: int) -> void:
	var v0 := 4.55 if shop else 1.7
	var top := height * (0.2 if height < 18.0 else 0.055)
	var v1 := height - top
	if v1 < v0 + 1.3 or width < 3.0:
		return
	var frame := _rgba("4a5560", 0.0)
	var placed := 0
	var u := step_u * 0.55
	while u < width - 0.7 and placed < cap:
		var v := v0
		while v < v1 and placed < cap:
			var c := origin + u_axis * u + ay * v + normal * 0.055
			_push("box", _xf3(c, u_axis, ay, normal, Vector3(1.16, 1.55, 0.065)), frame)
			var on := 1.0 if _rng.randf() < 0.8 else 0.0
			_push("glass", _xf3(c + normal * 0.04, u_axis, ay, normal, Vector3(0.8, 1.16, 0.04)), Color(on, _rng.randf(), 0, 1))
			placed += 1
			v += step_v
		u += step_u


func _balconies(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sy: float, sz: float, col: Color) -> void:
	if sx < 6.0:
		return
	var nmax := 3 if _level == 2 else 1
	var y := 6.8
	var made := 0
	var rail := _rgba("d9d3c8", 0.0)
	while y < sy - 3.2 and made < nmax:
		var u := _rng.randf_range(2.1, sx - 2.1)
		var wall := o + ax * u + ay * y + az * sz
		var normal := az
		var slab := wall + normal * 0.52 + ay * 0.05
		_push("box", _xf3(slab, ax, ay, normal, Vector3(3.2, 0.11, 1.02)), col)
		var outer := slab + normal * 0.46 + ay * 0.48
		_push("box", _xf3(outer, ax, ay, normal, Vector3(3.2, 0.05, 0.05)), rail)
		for s in [-1.45, 1.45]:
			var post: Vector3 = slab + ax * float(s) + normal * 0.46 + ay * 0.28
			_push("box", _xf3(post, ax, ay, normal, Vector3(0.055, 0.58, 0.055)), rail)
		made += 1
		y += _rng.randf_range(5.8, 7.4)


func _roof(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sy: float, sz: float, comm: bool) -> void:
	if sx < 4.0 or sz < 4.0:
		return
	var inset := 1.3
	if comm or sy > 18.0:
		if _rng.randf() < 0.72:
			var c := _roof_point(o, ax, ay, az, sx, sy, sz, inset) + ay * 0.55
			_cyl(c, 1.2, 1.15, _rgba("6d8ca4", 0.0))
			_cyl(c + ay * 0.62, 1.32, 0.1, _rgba("d5dde3", 0.0))
		if _rng.randf() < 0.62:
			var c2 := _roof_point(o, ax, ay, az, sx, sy, sz, inset) + ay * 0.32
			_push("box", _xf3(c2, ax, ay, az, Vector3(1.35, 0.64, 1.0)), _rgba("b5b1a8", 0.0))
			_push("box", _xf3(c2 + ay * 0.4, ax, ay, az, Vector3(0.62, 0.14, 0.62)), _rgba("8a8680", 0.0))
		if _level == 2 and _rng.randf() < 0.5:
			_antenna(_roof_point(o, ax, ay, az, sx, sy, sz, inset) + ay * 1.5, ax, ay, az)
	elif _level == 2 and _rng.randf() < 0.55:
		var ridge := o + ax * (sx * 0.5) + az * (sz * 0.5) + ay * (sy + 1.15)
		_antenna(ridge, ax, ay, az)


func _roof_point(o: Vector3, ax: Vector3, ay: Vector3, az: Vector3, sx: float, sy: float, sz: float, inset: float) -> Vector3:
	var u := _rng.randf_range(inset, maxf(inset + 0.2, sx - inset))
	var v := _rng.randf_range(inset, maxf(inset + 0.2, sz - inset))
	return o + ax * u + ay * sy + az * v


func _antenna(c: Vector3, ax: Vector3, ay: Vector3, az: Vector3) -> void:
	var col := _rgba("3c4146", 0.0)
	_push("box", _xf3(c, ax, ay, az, Vector3(0.05, 2.8, 0.05)), col)
	_push("box", _xf3(c + ay * 0.55, ax, ay, az, Vector3(1.15, 0.035, 0.035)), col)
	_push("box", _xf3(c + ay * 0.15, ax, ay, az, Vector3(0.035, 0.035, 0.7)), col)


func _sign_label(pos: Vector3, normal: Vector3, text: String) -> void:
	var lb := Label3D.new()
	lb.text = text
	lb.font = _label_font()
	lb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	lb.font_size = 72
	lb.pixel_size = 0.009
	lb.outline_size = 10
	lb.outline_modulate = Color(0, 0, 0, 0.55)
	lb.modulate = Color("fffaf2")
	lb.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lb.shaded = true
	lb.double_sided = false
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb.position = pos
	lb.rotation.y = atan2(normal.x, normal.z)
	_root.add_child(lb)
	_labels += 1


func _label_font() -> Font:
	if _font_res == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["PingFang SC", "Hiragino Sans GB", "Noto Sans CJK SC",
			"Source Han Sans SC", "Microsoft YaHei", "SimHei"])
		sf.allow_system_fallback = true
		_font_res = sf
	return _font_res


func _pack(mat: ShaderMaterial) -> String:
	var tex = mat.get_shader_parameter("albedo_tex")
	if tex is Texture2D:
		var p := str((tex as Texture2D).resource_path)
		if p.contains("commercial"):
			return "comm"
		if p.contains("suburban"):
			return "sub"
	return ""


# ---------- 批次 ----------

func _mark(center: Vector3, size: Vector3) -> void:
	_push("box", Transform3D(Basis.from_scale(size), center), _rgba("f6f3ea", 0.0))


func _mark_colored(center: Vector3, size: Vector3, col: Color) -> void:
	_push("box", Transform3D(Basis.from_scale(size), center), col)


func _cyl(center: Vector3, diameter: float, height: float, col: Color) -> void:
	_push("cyl", Transform3D(Basis.from_scale(Vector3(diameter, height, diameter)), center), col)


func _sph(center: Vector3, diameter: float, col: Color, emit: float) -> void:
	var c := col
	c.a = emit
	_push("sph", Transform3D(Basis.from_scale(Vector3(diameter, diameter, diameter)), center), c)


func _xf3(center: Vector3, ax: Vector3, ay: Vector3, az: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(Basis(ax * size.x, ay * size.y, az * size.z), center)


func _push(bucket: String, xf: Transform3D, col: Color) -> void:
	if not _xf.has(bucket):
		_xf[bucket] = []
		_cols[bucket] = []
	(_xf[bucket] as Array).append(xf)
	(_cols[bucket] as Array).append(col)


func _flush() -> void:
	_ensure_meshes()
	for key in _xf.keys():
		var items: Array = _xf[key]
		if items.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var colored: bool = key != "curb" and key != "pave" and key != "road"
		if colored:
			mm.use_custom_data = true
		mm.mesh = _mesh_for(key)
		mm.instance_count = items.size()
		var cols: Array = _cols[key]
		for i in items.size():
			mm.set_instance_transform(i, items[i])
			if colored:
				mm.set_instance_custom_data(i, cols[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mat_for(key)
		var cast: bool = _level >= 1 and (key == "cyl" or key == "curb")
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-950, -8, -950), Vector3(1900, 240, 1900))
		_root.add_child(mmi)


func _mesh_for(key: String) -> Mesh:
	match key:
		"cyl":
			return _cyl_mesh
		"sph":
			return _sph_mesh
		"curb":
			return _curb_mesh
		_:
			return _box_mesh


func _mat_for(key: String) -> Material:
	match key:
		"glass":
			return _glow_material()
		"pave":
			return _pave_mat
		"road":
			return _asphalt_mat
		"curb":
			return _curb_material()
		_:
			return _prop_material()


func _ensure_meshes() -> void:
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
		_box_mesh.size = Vector3.ONE
	if _cyl_mesh == null:
		_cyl_mesh = CylinderMesh.new()
		_cyl_mesh.top_radius = 0.5
		_cyl_mesh.bottom_radius = 0.5
		_cyl_mesh.height = 1.0
		_cyl_mesh.radial_segments = 10
	if _sph_mesh == null:
		_sph_mesh = SphereMesh.new()
		_sph_mesh.radius = 0.5
		_sph_mesh.height = 1.0
		_sph_mesh.radial_segments = 10
		_sph_mesh.rings = 5
	if _curb_mesh == null:
		_curb_mesh = _make_curb()


func _make_curb() -> ArrayMesh:
	# 单位长度沿 X，+Z 朝向马路。截面是一条斜切路缘。
	var profile: Array[Vector2] = [
		Vector2(0.015, 0.42),
		Vector2(0.09, 0.22),
		Vector2(0.155, 0.06),
		Vector2(0.17, -0.06),
		Vector2(0.12, -0.18),
	]
	var npts := profile.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for ring in 2:
		var x := -0.5 if ring == 0 else 0.5
		for p in profile:
			verts.append(Vector3(x, p.x, p.y))
			norms.append(Vector3.UP)
	for i in npts - 1:
		var i0 := i
		var i1 := i + 1
		var i2 := npts + i
		var i3 := npts + i + 1
		idx.append(i0)
		idx.append(i2)
		idx.append(i1)
		idx.append(i2)
		idx.append(i3)
		idx.append(i1)
	var acc: Array[Vector3] = []
	acc.resize(verts.size())
	acc.fill(Vector3.ZERO)
	var t := 0
	while t < idx.size():
		var a := verts[idx[t]]
		var b := verts[idx[t + 1]]
		var c := verts[idx[t + 2]]
		var fn := (b - a).cross(c - a)
		acc[idx[t]] += fn
		acc[idx[t + 1]] += fn
		acc[idx[t + 2]] += fn
		t += 3
	for i in verts.size():
		norms[i] = acc[i].normalized() if acc[i].length() > 0.0001 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _prop_material() -> ShaderMaterial:
	if _prop_mat == null:
		_prop_mat = ShaderMaterial.new()
		_prop_mat.shader = PROP
	return _prop_mat


func _glow_material() -> ShaderMaterial:
	if _glow_mat == null:
		_glow_mat = ShaderMaterial.new()
		_glow_mat.shader = GLOW
	return _glow_mat


func _curb_material() -> ShaderMaterial:
	if _curb_mat == null:
		_curb_mat = ShaderMaterial.new()
		_curb_mat.shader = TOON
		_curb_mat.set_shader_parameter("albedo_color", Color("e6dfd2").srgb_to_linear())
		_curb_mat.set_shader_parameter("roughness", 0.84)
	return _curb_mat


func _rgba(hex: String, emit: float) -> Color:
	var c := Color(hex)
	c.a = emit
	return c


func _rgba_color(c: Color, emit: float) -> Color:
	var o := c
	o.a = emit
	return o


func _near_cross(v: float, pad: float) -> bool:
	return absf(v - round(v / CELL) * CELL) < pad


func _in_gate(x: float, z: float) -> bool:
	return absf(z - GATE_Z) < 18.0 and absf(x) < 32.0


func _landmark(cx: float, cz: float) -> bool:
	if absf(cx - 45.0) < 1.0 and absf(cz + 45.0) < 1.0:
		return true
	if cx > -350.0 and cx < -50.0 and cz > 125.0 and cz < 365.0:
		return true
	if cx > -60.0 and cx < 160.0 and cz > 160.0 and cz < 365.0:
		return true
	if cx > 115.0 and cx < 295.0 and cz > 115.0 and cz < 345.0:
		return true
	return false
