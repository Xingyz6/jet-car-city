extends Node3D
## 程序化生成城市：街区、日式小楼、公园、海、地标高塔、高架桥、车道线。

const TOON := preload("res://shaders/toon.gdshader")
const TOON_TEX := preload("res://shaders/toon_tex.gdshader")
const MARBLE := preload("res://shaders/marble.gdshader")
const LANDMARK := preload("res://shaders/landmark.gdshader")

const CELL := 90.0
const ROAD := 24.0
const BLOCK := 66.0

const C_ROAD := Color("9aa2a8")
const C_SIDE := Color("ded5c2")
const C_WATER := Color("79c3e8")
const C_SAND := Color("f0dfb8")
const C_GRASS := Color("a8d18a")
const C_TRUNK := Color("9a7a5c")
const C_MARK := Color("fdfcf5")

const WALLS := [
	Color("f7ead6"), Color("f9d7c0"), Color("cfe6f2"), Color("f6cad6"),
	Color("e2f0d3"), Color("fdf1c4"), Color("ded7f0"), Color("f6f6f4"),
	Color("e8e3da"), Color("ffe6cc"), Color("d9ecf5"), Color("fbe3cf"),
]
const ROOFS := [
	Color("7e8fa8"), Color("d08b6a"), Color("8aa08a"), Color("9c8ab0"),
	Color("b5654f"), Color("6f7f97"),
]
const CROWNS := [Color("86c26a"), Color("6fb35c"), Color("9ccf74"), Color("7bb862")]

var mats: Dictionary = {}
# 按颜色合批，最后一口气生成 MultiMesh（把上千个独立 Mesh 压到几十个 draw call）
const BATCH_CELL := 300.0
var batch_box: Dictionary = {}
var batch_cone: Dictionary = {}
var batch_sphere: Dictionary = {}
var batch_trunk: Dictionary = {}
var marble_batch: Dictionary = {}
var mmat: ShaderMaterial

# ---------------- Kenney 城市素材（CC0 · www.kenney.nl）----------------
# 低模建筑自带窗户/门/屋顶细节；用三阶卡通 + 图集贴图，和程序化部分同一套光照。
# 尺度：实测 building-a 高 1.29 单位 ≈ 4 层楼，所以 1 单位 ≈ 10 米。
## 「繁华世界」牌坊位置（主大陆第一个路口北侧），行道树要让开立柱
const GATE_Z := 112.0
const GATE_X := 20.5

const K_COMM := "res://assets/kenney/commercial/"
const K_SUB := "res://assets/kenney/suburban/"
const K_UNIT := 10.0

const K_OFFICE := ["building-a", "building-b", "building-c", "building-d", "building-e",
	"building-f", "building-g", "building-h", "building-i", "building-j", "building-k",
	"building-l"]
const K_TOWER := ["building-skyscraper-a", "building-skyscraper-b", "building-skyscraper-c",
	"building-skyscraper-d", "building-skyscraper-e", "building-m", "building-n"]
const K_HOUSE := ["building-type-a", "building-type-b", "building-type-c", "building-type-d",
	"building-type-e", "building-type-f", "building-type-g", "building-type-h",
	"building-type-i", "building-type-j", "building-type-k", "building-type-l",
	"building-type-m", "building-type-n", "building-type-o", "building-type-p",
	"building-type-q", "building-type-r", "building-type-s", "building-type-t",
	"building-type-u"]

const SHOP_WORDS := ["拉面", "书店", "咖啡", "面包", "五金", "理发", "花店", "杂货",
	"药房", "茶馆", "修车", "玩具", "电器", "照相"]

var kmat: Dictionary = {}    # "comm"/"sub" -> ShaderMaterial（两套图集不同）
var kmesh: Dictionary = {}   # glb 路径 -> {mesh, aabb}
var tree_batch: Dictionary = {}  # 模型名 -> [Transform3D]
var font_cache: Font


var _emit_mats: Array = []
var _lod_nodes: Array[Node] = []


func build() -> void:
	add_to_group("landmark_host")
	_init_kenney()
	_ground()
	_water()
	for ix in range(-4, 4):
		for iz in range(-4, 4):
			_block(ix, iz)
	_markings()
	_crosswalks()
	_lamps()
	_clouds()
	_hills()
	_tower()
	_overpass()
	_skydeck()
	_cathedral()
	_wtc()
	_oriental()
	_triumph_arch()
	_accent_lights()
	_flush_batches()
	_flush_trees()
	var gfx := get_parent().get_node_or_null("Graphics")
	if gfx != null:
		apply_landmark_style(int(gfx.tod), int(gfx.preset))


func _init_kenney() -> void:
	mmat = ShaderMaterial.new()
	mmat.shader = MARBLE
	mmat.set_shader_parameter("marble_tex", load("res://assets/tex/marble.png"))
	mmat.set_shader_parameter("scale", 0.018)
	for p in [["comm", K_COMM], ["sub", K_SUB]]:
		var m := ShaderMaterial.new()
		m.shader = TOON_TEX
		m.set_shader_parameter("albedo_tex", load(p[1] + "Textures/colormap.png"))
		kmat[p[0]] = m


func _bkey(col: Color, pos: Vector3) -> String:
	# 按 180m 空间格子分块，保证视锥剔除还能生效
	var cx := int(floor(pos.x / BATCH_CELL))
	var cz := int(floor(pos.z / BATCH_CELL))
	return "%s|%d|%d" % [col.to_html(), cx, cz]


func _flush_batches() -> void:
	var unit := _unit_box()
	for key in batch_box:
		_multimesh(unit, batch_box[key][1], batch_box[key][0], true)
	if not batch_cone.is_empty():
		var cone := CylinderMesh.new()
		cone.top_radius = 0.02
		cone.bottom_radius = 1.0
		cone.height = 1.0
		cone.radial_segments = 4
		cone.rings = 1
		for key in batch_cone:
			_multimesh(cone, batch_cone[key][1], batch_cone[key][0], true)
	if not batch_sphere.is_empty():
		var sph := SphereMesh.new()
		sph.radius = 1.0
		sph.height = 2.0
		sph.radial_segments = 14
		sph.rings = 7
		for key in batch_sphere:
			_multimesh(sph, batch_sphere[key][1], batch_sphere[key][0], true)
	for key in marble_batch:
		_multimesh(unit, marble_batch[key], Color.WHITE, true, mmat)
	if not batch_trunk.is_empty():
		var tk := CylinderMesh.new()
		tk.top_radius = 0.62
		tk.bottom_radius = 1.0
		tk.height = 1.0
		tk.radial_segments = 7
		for key in batch_trunk:
			_multimesh(tk, batch_trunk[key][1], batch_trunk[key][0], true)


func _mat(c: Color) -> ShaderMaterial:
	var key := c.to_html()
	if mats.has(key):
		return mats[key]
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("albedo_color", c.srgb_to_linear())
	# 整片地面就是马路：略低的粗糙度，让 SSR 在湿沥青上带一点天光
	if c == C_ROAD:
		m.set_shader_parameter("roughness", 0.48)
		m.set_shader_parameter("metallic", 0.06)
	mats[key] = m
	return m


func _box(size: Vector3, pos: Vector3, col: Color, collide := true, rot_y := 0.0) -> void:
	var key := _bkey(col, pos)
	if not batch_box.has(key):
		batch_box[key] = [col, []]
	# 注意：Basis.scaled() 是按行缩放，带旋转时会剪切变形；必须用 旋转 * 缩放
	batch_box[key][1].append(Transform3D(Basis(Vector3.UP, rot_y) * Basis.from_scale(size), pos))
	if collide:
		var sb := StaticBody3D.new()
		sb.position = pos
		sb.rotation.y = rot_y
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		add_child(sb)


func _cyl(radius_top: float, radius_bottom: float, height: float, pos: Vector3,
		col: Color, segments := 24, collide := false, rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius_top
	cm.bottom_radius = radius_bottom
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(col)
	mi.position = pos
	mi.rotation.y = rot_y
	add_child(mi)
	if collide:
		var sb := StaticBody3D.new()
		sb.position = pos
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = maxf(radius_top, radius_bottom)
		sh.height = height
		cs.shape = sh
		sb.add_child(cs)
		add_child(sb)
	return mi


func _sphere(radius: float, pos: Vector3, col: Color, squash := 1.0) -> void:
	var key := _bkey(col, pos)
	if not batch_sphere.has(key):
		batch_sphere[key] = [col, []]
	batch_sphere[key][1].append(
		Transform3D(Basis().scaled(Vector3(radius, radius * squash, radius)), pos))


func _ground() -> void:
	_box(Vector3(2200, 1.2, 1380), Vector3(0, -0.6, -330), C_ROAD, true)


func _water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(2600, 1240)
	plane.subdivide_width = 96
	plane.subdivide_depth = 48
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	# 沙滩在 z≈363，水面从沙滩外侧开始，避免和地面抢同一高度
	mi.position = Vector3(0, 0.16, 1005)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_box(Vector3(2600, 0.12, 16), Vector3(0, 0.02, 360), C_SAND, false)


func _multimesh(mesh: Mesh, xforms: Array, col: Color, shadows := false,
		mat: Material = null) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat if mat != null else _mat(col)
	mmi.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	add_child(mmi)


func _crosswalks() -> void:
	var xf: Array[Transform3D] = []
	var y := 0.05
	for a in range(-3, 4):
		for b in range(-3, 4):
			var px := a * CELL
			var pz := b * CELL
			var i := -5
			while i <= 5:
				var o: float = i * 2.2
				xf.append(Transform3D(Basis().scaled(Vector3(1.0, 0.06, 6.0)), Vector3(px + o, y, pz - 14.0)))
				xf.append(Transform3D(Basis().scaled(Vector3(1.0, 0.06, 6.0)), Vector3(px + o, y, pz + 14.0)))
				xf.append(Transform3D(Basis().scaled(Vector3(6.0, 0.06, 1.0)), Vector3(px - 14.0, y, pz + o)))
				xf.append(Transform3D(Basis().scaled(Vector3(6.0, 0.06, 1.0)), Vector3(px + 14.0, y, pz + o)))
				i += 1
	_multimesh(_unit_box(), xf, Color("f6f2e6"))


func _unit_box() -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	return bm


func _lamps() -> void:
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	for k in range(-4, 5):
		var p := k * CELL
		var t := -350.0
		while t < 350.0:
			for s in [-1.0, 1.0]:
				poles.append(Transform3D(Basis(), Vector3(p + s * 11.5, 3.0, t)))
				heads.append(Transform3D(Basis(), Vector3(p + s * 11.5, 6.15, t)))
				poles.append(Transform3D(Basis(), Vector3(t, 3.0, p + s * 11.5)))
				heads.append(Transform3D(Basis(), Vector3(t, 6.15, p + s * 11.5)))
			t += 42.0

	var pole := CylinderMesh.new()
	pole.top_radius = 0.09
	pole.bottom_radius = 0.12
	pole.height = 6.0
	pole.radial_segments = 6
	_multimesh(pole, poles, Color("6d7a85"))

	var head := SphereMesh.new()
	head.radius = 0.34
	head.height = 0.6
	head.radial_segments = 8
	head.rings = 5
	var lamp := ShaderMaterial.new()
	lamp.shader = TOON
	lamp.set_shader_parameter("albedo_color", Color("fff6d2").srgb_to_linear())
	lamp.set_shader_parameter("emission", Vector3(1.0, 0.9, 0.62))
	lamp.set_shader_parameter("emission_energy", 1.0)
	lamp.set_shader_parameter("roughness", 0.28)
	_multimesh(head, heads, Color("fff6d2"), false, lamp)


var cloud_mm: MultiMesh
var cloud_xf: Array = []
const CLOUD_WIND := 7.0   # 云朵漂移速度 m/s


func _process(delta: float) -> void:
	if cloud_mm == null:
		return
	var drift := CLOUD_WIND * delta
	for i in cloud_xf.size():
		var t: Transform3D = cloud_xf[i]
		var p := t.origin
		p.x += drift
		if p.x > 680.0:
			p.x -= 1360.0
		t.origin = p
		cloud_xf[i] = t
		cloud_mm.set_instance_transform(i, t)


func _clouds() -> void:
	var xf: Array[Transform3D] = []
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 6
	for c in 16:
		var cx := randf_range(-650.0, 650.0)
		var cz := randf_range(-600.0, 800.0)
		var cy := randf_range(90.0, 150.0) if c % 2 == 0 else randf_range(230.0, 380.0)
		var n := randi_range(3, 6)
		for j in n:
			var r := randf_range(9.0, 19.0)
			var b := Basis().scaled(Vector3(r * 1.7, r * 0.7, r))
			xf.append(Transform3D(b, Vector3(
				cx + (j - n * 0.5) * r * 1.1,
				cy + randf_range(-3.0, 3.0),
				cz + randf_range(-8.0, 8.0))))
	# 云单独一个 MultiMesh，每帧更新实例位置做漂移
	cloud_xf = xf
	cloud_mm = MultiMesh.new()
	cloud_mm.transform_format = MultiMesh.TRANSFORM_3D
	cloud_mm.mesh = sphere
	cloud_mm.instance_count = xf.size()
	for i in xf.size():
		cloud_mm.set_instance_transform(i, xf[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = cloud_mm
	mi.material_override = _mat(Color("ffffff"))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _markings() -> void:
	# 所有车道线合成一个 MultiMesh，一次绘制
	var xforms: Array[Transform3D] = []
	var y := 0.04
	var z := -352.0
	while z < 352.0:
		for k in range(-4, 5):
			var p := k * CELL
			xforms.append(Transform3D(Basis().scaled(Vector3(0.5, 0.06, 6.0)), Vector3(p, y, z)))
			xforms.append(Transform3D(Basis().scaled(Vector3(6.0, 0.06, 0.5)), Vector3(z, y, p)))
		z += 13.0

	_multimesh(_unit_box(), xforms, C_MARK)


func _block(ix: int, iz: int) -> void:
	var cx := ix * CELL + CELL * 0.5
	var cz := iz * CELL + CELL * 0.5

	# 观景塔街区：留空铺广场
	if absf(cx - TOWER_X) < 1.0 and absf(cz - TOWER_Z) < 1.0:
		_box(Vector3(BLOCK, 0.16, BLOCK), Vector3(cx, 0.08, cz), Color("dcd8cf"), false)
		return
	# 世贸中心街区：留空做广场
	if cx > -350.0 and cx < -50.0 and cz > 125.0 and cz < 365.0:
		_box(Vector3(BLOCK, 0.16, BLOCK), Vector3(cx, 0.08, cz), Color("cfd2d4"), false)
		return
	# 东方明珠街区：留空
	if cx > -60.0 and cx < 160.0 and cz > 160.0 and cz < 365.0:
		_box(Vector3(BLOCK, 0.16, BLOCK), Vector3(cx, 0.08, cz), Color("d5d2cb"), false)
		return
	# 圣母院街区：留空做石质广场
	if cx > 115.0 and cx < 295.0 and cz > 115.0 and cz < 345.0:
		_box(Vector3(BLOCK, 0.16, BLOCK), Vector3(cx, 0.08, cz), Color("ddd5c2"), false)
		return
	var dist := Vector2(cx, cz).length()
	var downtown := clampf(1.0 - dist / 520.0, 0.1, 1.0)

	# 人行道（薄板，不参与碰撞，避免挡住车）
	_box(Vector3(BLOCK, 0.12, BLOCK), Vector3(cx, 0.06, cz), C_SIDE, false)
	_street_trees(cx, cz)

	if randf() < 0.13:
		_park(cx, cz)
	elif randf() < 0.07:
		_plaza(cx, cz)
	elif randf() < 0.06:
		_vacant_lot(cx, cz)
	else:
		_buildings(cx, cz, downtown)


func _buildings(cx: float, cz: float, downtown: float) -> void:
	var count := randi_range(2, 3) if downtown > 0.55 else randi_range(3, 4)
	if count == 1:
		_building(cx, cz, randf_range(30.0, 46.0), downtown)
		return
	var off := 15.5
	var spots := [Vector2(-off, -off), Vector2(off, -off), Vector2(-off, off), Vector2(off, off)]
	spots.shuffle()
	for i in count:
		_building(cx + spots[i].x + randf_range(-2, 2),
				cz + spots[i].y + randf_range(-2, 2),
				randf_range(14.0, 23.0), downtown)


func _building(x: float, z: float, w: float, downtown: float) -> void:
	if _in_gate_zone(x, z, w * 0.5):
		return
	# Kenney 低模：房子/店面来自郊区包，写字楼/摩天楼来自商业包
	# Kenney 房子只有正立面有门窗（背面是白墙），所以让正立面对着马路
	var rot := atan2(_outward(x, z).x, _outward(x, z).z)
	# 白墙乘一层淡彩，保留贴图细节又能和城市调色板统一
	var tint: Color = Color(1, 1, 1).lerp(WALLS.pick_random(), 0.32)
	tint = tint * Color(randf_range(0.96, 1.04), randf_range(0.96, 1.03), randf_range(0.96, 1.04))
	var is_house := randf() > downtown * 0.72
	if is_house:
		var path := K_SUB + String(K_HOUSE.pick_random()) + ".glb"
		var got := _kplace(path, "sub", Vector3(x, 0.0, z), w * randf_range(0.9, 1.02),
				randf_range(0.95, 1.2), rot, tint)
		if got.size() > 0 and randf() < 0.7:
			_shopfront(x, z, got, rot)
		return
	var tall := downtown > 0.45 and randf() < 0.5
	if tall:
		var path := K_COMM + String(K_TOWER.pick_random()) + ".glb"
		var k := _kmesh(path)
		var sc := w / maxf(maxf(k.aabb.size.x, k.aabb.size.z), 0.001)
		var h_target := 30.0 + downtown * randf_range(0.0, 96.0)
		var h_mul := clampf(h_target / maxf(k.aabb.size.y * sc, 1.0), 0.85, 2.4)
		var got := _kplace(path, "comm", Vector3(x, 0.0, z), w, h_mul, rot, tint)
		if got.size() > 0 and randf() < 0.18:
			_billboard(x, z, got["h"], got["w"], got["d"])
	else:
		var path2 := K_COMM + String(K_OFFICE.pick_random()) + ".glb"
		var got2 := _kplace(path2, "comm", Vector3(x, 0.0, z), w, randf_range(0.9, 1.15), rot, tint)
		if got2.size() > 0 and randf() < 0.08:
			_billboard(x, z, got2["h"], got2["w"], got2["d"])


# ---------- Kenney 模型工具 ----------

func _kmesh(path: String) -> Dictionary:
	if kmesh.has(path):
		return kmesh[path]
	var d := {"mesh": null, "aabb": AABB()}
	var ps: PackedScene = load(path)
	if ps != null:
		var n := ps.instantiate()
		var mi := _find_mi(n)
		if mi != null:
			d["mesh"] = mi.mesh
			d["aabb"] = mi.get_aabb()
		n.free()
	kmesh[path] = d
	return d


func _find_mi(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n as MeshInstance3D
	for c in n.get_children():
		var r := _find_mi(c)
		if r != null:
			return r
	return null


## 摆一栋 Kenney 模型（原点在底面中心），返回实际占地尺寸 {w,d,h}
func _kplace(path: String, pack: String, pos: Vector3, width: float, h_mul: float,
		rot_y: float, tint: Color, collide := true) -> Dictionary:
	var k := _kmesh(path)
	var aabb: AABB = k.aabb
	if k.mesh == null or aabb.size.y <= 0.0:
		return {}
	var sc := width / maxf(maxf(aabb.size.x, aabb.size.z), 0.001)
	var mi := MeshInstance3D.new()
	mi.mesh = k.mesh
	mi.material_override = kmat[pack]
	mi.set_instance_shader_parameter("tint", tint)
	mi.scale = Vector3(sc, sc * h_mul, sc)
	mi.position = pos
	mi.rotation.y = rot_y
	add_child(mi)
	var fx := aabb.size.x * sc
	var fz := aabb.size.z * sc
	var fh := aabb.size.y * sc * h_mul
	if collide:
		var sb := StaticBody3D.new()
		sb.position = pos + Vector3(0, fh * 0.5, 0)
		sb.rotation.y = rot_y
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(fx, fh, fz)
		cs.shape = sh
		sb.add_child(cs)
		add_child(sb)
	return {"w": fx, "d": fz, "h": fh}


## 朝马路的方向（最近的路边），返回水平单位向量
func _outward(x: float, z: float) -> Vector3:
	var cx: float = floor(x / CELL) * CELL + CELL * 0.5
	var cz: float = floor(z / CELL) * CELL + CELL * 0.5
	if absf(x - cx) > absf(z - cz):
		return Vector3(signf(x - cx), 0.0, 0.0)
	return Vector3(0.0, 0.0, signf(z - cz))


## 店面：招牌 + 偶尔的遮阳棚/摊位
func _shopfront(x: float, z: float, got: Dictionary, rot: float) -> void:
	var out := _outward(x, z)
	var half: float = got["w"] * 0.5 if absf(out.x) > 0.5 else got["d"] * 0.5
	var base: Vector3 = Vector3(x, 0.0, z) + out * (half + 0.12)
	var yaw := atan2(out.x, out.z)
	var col: Color = ["d05353", "e08b3a", "3574a8", "4f8f4a", "a3508f", "b8952c"].pick_random()
	var word := String(SHOP_WORDS.pick_random())

	# 招牌：彩色底板 + 白字
	var board_w := clampf(word.length() * 1.55 + 1.6, 3.0, 7.2)
	var board_y := 5.0
	var board_pos := base + Vector3(0, board_y, 0)
	_box(Vector3(board_w, 1.3, 0.3), board_pos, col, false, yaw)
	_box(Vector3(board_w + 0.24, 0.16, 0.36), board_pos + Vector3(0, 0.72, 0), Color("fbf7ef"), false, yaw)
	var lb := Label3D.new()
	lb.text = word
	lb.font = _font()
	lb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	lb.font_size = 96
	lb.pixel_size = 0.0085
	lb.outline_size = 12
	lb.outline_modulate = col.darkened(0.55)
	lb.modulate = Color("fffdf8")
	lb.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lb.vertical_alignment = VerticalAlignment.VERTICAL_ALIGNMENT_CENTER
	lb.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
	lb.shaded = true
	lb.double_sided = false
	lb.position = board_pos + out * 0.19
	lb.rotation.y = yaw
	add_child(lb)

	# 遮阳棚：商业包的 detail-awning 缩成一片棚，贴在门头
	if randf() < 0.55:
		var path := K_COMM + ("detail-awning-wide" if randf() < 0.5 else "detail-awning") + ".glb"
		var k := _kmesh(path)
		var aw: float = got["w"] * 0.55
		var s: float = aw / maxf(k.aabb.size.x, 0.001)
		var mi := MeshInstance3D.new()
		mi.mesh = k.mesh
		mi.material_override = kmat["comm"]
		mi.set_instance_shader_parameter("tint", Color(1, 1, 1))
		mi.scale = Vector3(s, s * 0.42, s * 0.75)
		mi.position = base + Vector3(0, 2.6, 0) + out * 0.4
		mi.rotation.y = yaw
		add_child(mi)

	# 人行道上的小摊（遮阳伞）与棚子
	if randf() < 0.3:
		_kprop("comm", "detail-parasol-a" if randf() < 0.5 else "detail-parasol-b",
				base + out * 2.6, 2.6, 0.95, randf() * TAU)
	if randf() < 0.18:
		_kprop("comm", "detail-awning-wide", base + out * 3.4 + Vector3(0, 0, 0), 4.6, 0.55, yaw)


## 摆一个道具（路边小物件），按目标宽度缩放
func _kprop(pack: String, name: String, pos: Vector3, width: float, h_scale: float,
		rot_y: float) -> void:
	var k := _kmesh(K_COMM + name + ".glb")
	if k.mesh == null:
		return
	var s := width / maxf(maxf(k.aabb.size.x, k.aabb.size.z), 0.001)
	var mi := MeshInstance3D.new()
	mi.mesh = k.mesh
	mi.material_override = kmat[pack]
	mi.scale = Vector3(s, s * h_scale, s)
	mi.position = Vector3(pos.x, 0.06, pos.z)
	mi.rotation.y = rot_y
	add_child(mi)


## 楼顶广告牌（高楼/写字楼少数几个）
func _billboard(x: float, z: float, h: float, w: float, d: float) -> void:
	var out := _outward(x, z)
	var yaw := atan2(out.x, out.z)
	var half: float = w * 0.5 if absf(out.x) > 0.5 else d * 0.5
	var base := Vector3(x, h, z) + out * (half - 1.5)
	var pw := 16.0
	var ph := 7.0
	var col: Color = ["2f6fa8", "c2453f", "3f7f52", "6b4fa0", "b8802a"].pick_random()
	var cy := ph * 0.5 + 2.4
	# 背面是灰色金属结构，正面才贴彩色画面（从背面看不该是块彩板）
	_box(Vector3(pw, ph, 0.5), base + Vector3(0, cy, 0), Color("b7b4ac"), false, yaw)
	_box(Vector3(pw - 0.7, ph - 0.7, 0.16), base + Vector3(0, cy, 0) + out * 0.3, col, false, yaw)
	_box(Vector3(pw + 0.5, 0.3, 0.8), base + Vector3(0, 2.2, 0), Color("d8d2c6"), false, yaw)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.36, 2.6, 0.36), base + out * -0.5 + Vector3(s * (pw * 0.5 - 1.2), 1.3, 0),
				Color("8b8b86"), false, yaw)
	var lb := Label3D.new()
	var words := ["喷气小汽车", "SPARK", "夜之城", "拉面大王", "天空巴士", "汽水"]
	lb.text = String(words.pick_random())
	lb.font = _font()
	lb.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	lb.font_size = 128
	lb.pixel_size = 0.0092
	lb.outline_size = 0
	lb.modulate = Color("fffdf5")
	lb.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	lb.vertical_alignment = VerticalAlignment.VERTICAL_ALIGNMENT_CENTER
	lb.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
	lb.shaded = true
	lb.double_sided = false
	lb.position = base + Vector3(0, cy, 0) + out * 0.42
	lb.rotation.y = yaw
	add_child(lb)


const CJK_FONT := preload("res://assets/fonts/DroidSansFallback.ttf")


const INSCRIPTION := preload("res://assets/tex/fanhuashijie.png")


func _inscription(pos: Vector3, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(11.2, 2.55)
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = INSCRIPTION
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.4
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = yaw
	add_child(mi)


func _font() -> Font:
	# 系统字体在无 PingFang / 雅黑的机器上会把「华」的笔画吃成「化」。
	# 打包一份带完整简体字形的字体，牌坊题字和店招都走它。
	if font_cache == null:
		font_cache = CJK_FONT
	return font_cache


func _roof(x: float, z: float, w: float, d: float, h: float) -> void:
	var rh := randf_range(2.6, 4.2)
	var col: Color = ROOFS.pick_random()
	var key := _bkey(col, Vector3(x, 0.0, z))
	if not batch_cone.has(key):
		batch_cone[key] = [col, []]
	var b := Basis(Vector3.UP, deg_to_rad(45.0)).scaled(Vector3(w * 0.76, rh, w * 0.76 * (d / w)))
	batch_cone[key][1].append(Transform3D(b, Vector3(x, h + rh * 0.5, z)))


func _park(cx: float, cz: float) -> void:
	_box(Vector3(BLOCK, 0.3, BLOCK), Vector3(cx, 0.15, cz), C_GRASS, false)
	if randf() < 0.35:
		_cyl(7.0, 7.0, 0.24, Vector3(cx, 0.3, cz), C_WATER, 24, false)
	for i in randi_range(8, 16):
		var px := cx + randf_range(-BLOCK * 0.42, BLOCK * 0.42)
		var pz := cz + randf_range(-BLOCK * 0.42, BLOCK * 0.42)
		if Vector2(px - cx, pz - cz).length() < 11.0:
			continue
		_tree(px, pz, randf_range(0.8, 1.35))


func _vacant_lot(cx: float, cz: float) -> void:
	# 大雄他们的空地：碎石地 + 水泥管 + 秋千
	_box(Vector3(BLOCK, 0.22, BLOCK), Vector3(cx, 0.11, cz), Color("d8c8a6"), false)
	for i in 3:
		var px: float = cx - 13.0 + i * 7.5
		var pz: float = cz + randf_range(-10.0, 10.0)
		var mi := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 1.25
		tm.bottom_radius = 1.25
		tm.height = 4.2
		tm.radial_segments = 20
		mi.mesh = tm
		mi.material_override = _mat(Color("cdc8bb"))
		mi.position = Vector3(px, 1.3, pz)
		mi.rotation.x = deg_to_rad(90.0)
		add_child(mi)

	# 秋千
	var bar_y := 3.0
	for s in [-1.0, 1.0]:
		var px2: float = cx + s * 2.2
		_box(Vector3(0.22, bar_y, 0.22), Vector3(px2 - 0.7, bar_y * 0.5, cz - 9.0), Color("b7c0c6"), false)
		_box(Vector3(0.22, bar_y, 0.22), Vector3(px2 + 0.7, bar_y * 0.5, cz - 9.0), Color("b7c0c6"), false)
	_box(Vector3(5.6, 0.24, 0.24), Vector3(cx, bar_y, cz - 9.0), Color("b7c0c6"), false)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.08, 1.8, 0.08), Vector3(cx + s * 0.9, bar_y - 0.9, cz - 9.0), Color("8f979e"), false)
	_box(Vector3(2.2, 0.16, 0.6), Vector3(cx, bar_y - 1.8, cz - 9.0), Color("d9a066"), false)

	# 空地边的矮墙
	for s in [-1.0, 1.0]:
		_box(Vector3(BLOCK, 1.1, 0.4), Vector3(cx, 0.55, cz + s * BLOCK * 0.45), Color("cfc6b4"), false)
		_box(Vector3(0.4, 1.1, BLOCK), Vector3(cx + s * BLOCK * 0.45, 0.55, cz), Color("cfc6b4"), false)


func _hills() -> void:
	for i in 12:
		var a := TAU * i / 12.0 + randf_range(-0.2, 0.2)
		var d := randf_range(760.0, 1050.0)
		_sphere(randf_range(90.0, 170.0), Vector3(cos(a) * d, -45.0, sin(a) * d),
				Color("a9c49a").lerp(Color("8fb08c"), randf()), 0.55)


func _plaza(cx: float, cz: float) -> void:
	_box(Vector3(BLOCK, 0.16, BLOCK), Vector3(cx, 0.08, cz), Color("f2ece0"), false)
	_cyl(9.0, 9.0, 0.6, Vector3(cx, 0.4, cz), Color("dfe7ec"), 20, false)
	for i in 4:
		var a := TAU * i / 4.0
		_tree(cx + cos(a) * 22.0, cz + sin(a) * 22.0, 1.1)


func _tree(x: float, z: float, s: float) -> void:
	# Kenney 低模树（tree-large 高 0.77 单位 ≈ 7.7 米），批量合成 MultiMesh
	var nm: String = "tree-large" if randf() < 0.62 else "tree-small"
	if not tree_batch.has(nm):
		tree_batch[nm] = []
	var k := 8.0 * s
	tree_batch[nm].append(Transform3D(
		Basis(Vector3.UP, randf() * TAU) * Basis.from_scale(Vector3(k, k, k)),
		Vector3(x, 0.06, z)))


func _flush_trees() -> void:
	for nm in tree_batch:
		var k := _kmesh(K_SUB + String(nm) + ".glb")
		if k.mesh == null:
			continue
		_multimesh(k.mesh, tree_batch[nm], Color.WHITE, true, kmat["sub"])


## 凯旋门占位区：这里的房子/树要让开，否则会跟门墩穿模
func _in_gate_zone(x: float, z: float, pad := 0.0) -> bool:
	return absf(z - GATE_Z) < 11.0 + pad and absf(x) < 27.0 + pad


func _near_gate(x: float, z: float) -> bool:
	return _in_gate_zone(x, z, 0.0)


## 沿街区四边种行道树
func _street_trees(cx: float, cz: float) -> void:
	var half := BLOCK * 0.5 - 3.2
	var t := -half + 3.0
	while t < half - 2.0:
		for s in [-1.0, 1.0]:
			if randf() < 0.8:
				_tree(cx + s * half, cz + t, randf_range(0.6, 0.82))
			if randf() < 0.8:
				_tree(cx + t, cz + s * half, randf_range(0.6, 0.82))
		t += 15.0


## 观景塔：原来盖在 (0,0) 正中十字路口上（塔基半径 16m 把四条车道全堵死），
## 现在在旁边街区的中心 (TOWER_X, TOWER_Z)。街区半宽 33m，塔基半径 17m，离车道边还有约 16m。
const TOWER_X := 45.0
const TOWER_Z := -45.0


func _blocks_lane(x: float, z: float, pad := 1.6) -> bool:
	# 道路网格落在 CELL 的整数倍上，半宽 ROAD/2。柱子落在车道里就别放。
	var margin := ROAD * 0.5 + pad
	var nx: float = round(x / CELL) * CELL
	var nz: float = round(z / CELL) * CELL
	return absf(x - nx) < margin or absf(z - nz) < margin


func _tower() -> void:
	var cx := TOWER_X
	var cz := TOWER_Z
	var cream := Color("f4ecdd")
	var blue := Color("a9c9dd")
	var ring := Color("f6f2e6")

	_cyl(16.0, 17.0, 1.2, Vector3(cx, 0.6, cz), Color("e6e2d8"), 32, false)
	_cyl(14.0, 15.0, 20.0, Vector3(cx, 10.6, cz), cream, 32, true)
	_cyl(10.5, 11.5, 26.0, Vector3(cx, 33.6, cz), blue, 32, true)
	_cyl(7.0, 8.2, 26.0, Vector3(cx, 59.6, cz), cream, 32, true)
	# 顶部观景台（可以飞上去降落）
	_cyl(13.0, 13.0, 1.8, Vector3(cx, 74.0, cz), ring, 32, true)
	_cyl(12.4, 12.4, 1.4, Vector3(cx, 75.6, cz), Color("ffffff"), 32, true)
	for i in 16:
		var a := TAU * i / 16.0
		_cyl(0.35, 0.35, 2.2, Vector3(cx + cos(a) * 12.5, 76.4, cz + sin(a) * 12.5),
				Color("7e8fa8"), 6, false)
	_cyl(1.0, 1.6, 22.0, Vector3(cx, 87.0, cz), ring, 12, true)
	_sphere(2.2, Vector3(cx, 99.0, cz), Color("e2604f"), 1.0)


func _toon_ify(root: Node) -> void:
	# 把导入模型自带的 PBR 材质换成城里统一的卡通材质（保留原色）
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var src = mesh.surface_get_material(s)
			if src is BaseMaterial3D:
				var m := ShaderMaterial.new()
				m.shader = TOON
				m.set_shader_parameter("albedo_color", (src as BaseMaterial3D).albedo_color.srgb_to_linear())
				mi.set_surface_override_material(s, m)


## 地标保留 glTF 的金属/粗糙度/自发光，不套卡通。自发光强度跟 T 的昼夜走，
## 名字以 Detail 开头的网格在「低」画质下隐藏。
func _remember_emit(mat: StandardMaterial3D) -> void:
	if mat == null or not mat.emission_enabled:
		return
	for e in _emit_mats:
		if e[0] == mat:
			return
	_emit_mats.append([mat, mat.emission_energy_multiplier])


func _landmark_mat(src: StandardMaterial3D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = LANDMARK
	m.set_shader_parameter("albedo_color", src.albedo_color)
	m.set_shader_parameter("roughness", src.roughness)
	m.set_shader_parameter("metallic", src.metallic)
	if src.albedo_texture != null:
		m.set_shader_parameter("albedo_tex", src.albedo_texture)
		m.set_shader_parameter("use_albedo_tex", true)
	if src.normal_enabled and src.normal_texture != null:
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("use_normal_tex", true)
		m.set_shader_parameter("normal_depth", src.normal_scale)
	var energy := 0.0
	if src.emission_enabled:
		energy = src.emission_energy_multiplier
		m.set_shader_parameter("emission", src.emission)
	m.set_shader_parameter("emission_energy", energy)
	return m


func _dress_landmark(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var n: Node = mi
		while n != null and n != root.get_parent():
			if str(n.name).begins_with("Detail"):
				if not _lod_nodes.has(n):
					_lod_nodes.append(n)
				break
			n = n.get_parent()
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var src = mesh.surface_get_material(s)
			if src is StandardMaterial3D:
				mi.set_surface_override_material(s, _landmark_mat(src as StandardMaterial3D))


func apply_landmark_style(tod_id: int, preset_id: int) -> void:
	var mul: float = [0.16, 0.72, 1.45][clampi(int(tod_id), 0, 2)]
	for e in _emit_mats:
		var mat: StandardMaterial3D = e[0]
		if is_instance_valid(mat):
			mat.emission_energy_multiplier = float(e[1]) * mul
	var show := int(preset_id) < 3
	for n in _lod_nodes:
		if is_instance_valid(n):
			n.visible = show


func _pbr(color: Color, rough: float, metal: float, emission := Color(0, 0, 0), energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = energy
		_remember_emit(m)
	return m


func _deco_box(parent: Node, size: Vector3, pos: Vector3, material: Material, rot_y := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = pos
	mi.rotation.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _deco_cyl(parent: Node, r: float, h: float, pos: Vector3, material: Material, rot := Vector3.ZERO, seg := 18) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = seg
	mi.mesh = cm
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _lod_node(node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	add_child(n)
	_lod_nodes.append(n)
	return n


## 150m 观景塔的线脚、窗带和螺旋灯带。全部无碰撞，车道和坡道形状不动。
func _dress_skydeck(cx: float, cz: float, helix_r: float, y0: float, y1: float, trunk_base: float, trunk_h: float) -> void:
	var metal := _pbr(Color("d5dde3"), 0.2, 0.9)
	var glass_e := _pbr(Color("b7dff2"), 0.06, 0.2, Color("d8f4ff"), 2.2)
	var warm := _pbr(Color("ffe0b0"), 0.32, 0.0, Color("ffc27a"), 3.0)
	var lod := _lod_node("DetailSkydeck")
	for i in 12:
		var a := TAU * float(i) / 12.0
		_deco_box(lod, Vector3(0.65, trunk_h - 6.0, 0.65),
				Vector3(cx + cos(a) * 27.2, trunk_base + trunk_h * 0.5, cz + sin(a) * 27.2), metal)
	for k in 5:
		var gy := trunk_base + 12.0 + k * (trunk_h / 6.0)
		var t := clampf((gy - trunk_base) / trunk_h, 0.0, 1.0)
		var rad := lerpf(26.8, 23.0, t)
		for i in 18:
			var a2 := TAU * float(i) / 18.0
			_deco_box(lod, Vector3(4.6, 0.42, 0.5),
					Vector3(cx + cos(a2) * rad, gy, cz + sin(a2) * rad), metal, a2 + PI * 0.5)
	for level in 5:
		var wy := 40.0 + level * 20.0
		var t2 := clampf((wy - trunk_base) / trunk_h, 0.0, 1.0)
		var wr := lerpf(26.0, 22.0, t2) + 0.7
		for i in 10:
			var a3 := TAU * float(i) / 10.0 + 0.15
			_deco_box(self, Vector3(3.6, 5.0, 0.35),
					Vector3(cx + cos(a3) * wr, wy, cz + sin(a3) * wr), glass_e, PI * 0.5 - a3)
	for i in 24:
		var a4 := TAU * float(i) / 24.0
		_deco_box(self, Vector3(2.4, 0.22, 0.4),
				Vector3(cx + cos(a4) * 50.5, y1 + 0.4, cz + sin(a4) * 50.5), warm, a4)
	for i in 32:
		var t3 := (float(i) + 0.5) / 32.0
		var a5 := PI * 1.5 + TAU * t3
		var py: float = y0 + (y1 - y0) * float(_ease_profile(t3)[0]) + 0.7
		_deco_box(self, Vector3(1.5, 0.2, 0.36),
				Vector3(cx + cos(a5) * (helix_r + 7.5), py, cz + sin(a5) * (helix_r + 7.5)), warm, a5)
	for i in 4:
		var a6 := TAU * float(i) / 4.0 + PI * 0.25
		var a7 := a6 + TAU * 0.25
		var p1 := Vector3(cx + cos(a6) * 30.0, y1 + 9.2, cz + sin(a6) * 30.0)
		var p2 := Vector3(cx + cos(a7) * 30.0, y1 + 9.2, cz + sin(a7) * 30.0)
		var mid := (p1 + p2) * 0.5
		_deco_box(lod, Vector3(0.4, 0.4, p1.distance_to(p2)), mid, metal, atan2(p2.x - p1.x, p2.z - p1.z))


## 坡道纵向渐变：两端斜率为 0（平滑接平桥/台面），中段线性
func _ease_profile(t: float) -> Array:
	var sig := 0.1
	var raw: float
	var raw_d: float
	if t <= sig:
		raw = t * t / (2.0 * sig)
		raw_d = t / sig
	elif t >= 1.0 - sig:
		var d := 1.0 - t
		raw = 0.85 + (sig * sig - d * d) / (2.0 * sig)
		raw_d = d / sig
	else:
		raw = sig * 0.5 + (t - sig)
		raw_d = 1.0
	var total := 0.9
	return [raw / total, raw_d / total]


func _skydeck() -> void:
	# 150m 高观景台，建在中间大路最北端；高架从北端接一条平桥过来，再绕塔螺旋爬升
	var deck := Color("d5d9dc")
	var pillar := Color("c9cdd1")
	var rail := Color("b6bcc1")
	var glass := Color("a8d8ef")
	var cx := 0.0
	var cz := -380.0
	var helix_r := 60.0
	var y0 := 16.8      # 与高架桥面接平（这是带面顶面的高度）
	var y1 := 150.6     # 与观景台面接平
	var seg := 24

	# 螺旋入口在塔的正南（切线朝东），所以平桥沿 z=conn_z 由西向东正对入口冲进去
	var conn_z := cz - 60.0
	var arc_r := 40.0
	var arc_c := Vector3(-180.0 + arc_r, 16.8, conn_z + arc_r)

	# 平桥：从圆弧东端一直到螺旋入口
	_box(Vector3(140, 1.6, 18), Vector3(-70, 16.0, conn_z), deck, true)
	for x in [-120.0, -70.0, -20.0]:
		for side in [-7.2, 7.2]:
			_box(Vector3(2.0, 16.0, 2.0), Vector3(x, 8.0, conn_z + side), pillar, true)
	for side in [-9.3, 9.3]:
		_box(Vector3(140, 1.1, 0.6), Vector3(-70, 17.35, conn_z + side), rail, true)

	# 90° 圆弧转弯：南北向的桥 → 东西向的平桥（半径 40 的连续曲面）
	var arc_pts: Array = []
	for i in 41:
		var th := PI + PI * 0.5 * float(i) / 40.0
		var pp := Vector3(arc_c.x + cos(th) * arc_r, 16.8, arc_c.z + sin(th) * arc_r)
		arc_pts.append([pp, Vector3(-sin(th), 0.0, cos(th))])
	_ribbon(arc_pts, 18.0, deck, 1.6)

	# 塔身从 17m 起。原来整根圆柱（半径 26m）坐在 x=0 的路面上，
	# 把南北向四车道堵死；现在车道从柱列之间穿过去，塔身悬在头顶。
	var trunk_base := 17.0
	var trunk_top := 150.6
	var trunk_h := trunk_top - trunk_base
	_cyl(22.0, 26.0, trunk_h, Vector3(cx, trunk_base + trunk_h * 0.5, cz), pillar, 26, true)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var px := cx + cos(a) * 22.0
		var pz := cz + sin(a) * 22.0
		if _blocks_lane(px, pz, 2.0):
			continue
		_box(Vector3(3.0, trunk_base, 3.0), Vector3(px, trunk_base * 0.5, pz), pillar, true)

	# 螺旋坡道：沿参数曲线生成的连续曲面（不是一串方块，没有任何折角）
	# 首尾各 10% 做斜率渐入/渐出：入口从 0° 起坡、上台面时也是 0°，两头都不会有折角
	var n := 240
	var pts: Array = []
	for i in n + 1:
		var t := float(i) / float(n)
		var a := PI * 1.5 + TAU * t
		var prof := _ease_profile(t)
		var p := Vector3(cx + cos(a) * helix_r, y0 + (y1 - y0) * prof[0], cz + sin(a) * helix_r)
		var tan := Vector3(-sin(a), 0.0, cos(a)) * (helix_r * TAU / float(n)) \
			+ Vector3(0.0, (y1 - y0) * float(prof[1]) / float(n), 0.0)
		pts.append([p, tan])
	_ribbon(pts, 13.0, deck, 1.4)
	# 支撑柱：立在坡道内侧边缘下方，柱顶停在坡道底面以下——
	# 原来柱子立在坡道中线上、柱顶正好是路面，等于在车道中间砌了一堵墙
	for k in [0.2, 0.36, 0.52, 0.68, 0.84]:
		var a := PI * 1.5 + TAU * float(k)
		var hy: float = y0 + (y1 - y0) * float(_ease_profile(float(k))[0])
		var col_h: float = maxf(hy - 1.0, 1.5)
		var col_x := cx + cos(a) * (helix_r - 6.0)
		var col_z := cz + sin(a) * (helix_r - 6.0)
		if _blocks_lane(col_x, col_z, 1.8):
			continue
		_box(Vector3(2.4, col_h, 2.4), Vector3(col_x, col_h * 0.5, col_z), pillar, true)

	# 台面
	_cyl(52.0, 54.0, 1.2, Vector3(cx, y1 - 0.6, cz), deck, 40, true)
	# 不设围栏：观景台要的是开阔视野
	# 观景廊：四根柱子撑一个环形顶棚，比一堆散条干净
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		_box(Vector3(1.6, 9.0, 1.6), Vector3(cx + cos(a) * 30.0, y1 + 4.5, cz + sin(a) * 30.0), pillar, true)
	for i in 16:
		var a := TAU * float(i) / 16.0
		_box(Vector3(13.4, 0.7, 2.4), Vector3(cx + cos(a) * 31.0, y1 + 10.0, cz + sin(a) * 31.0), glass, false, a + PI * 0.5)
	# 螺旋出口接台面的短桥（西侧）
	_box(Vector3(13.0, 1.2, 14.0), Vector3(cx, y1 - 0.6, cz - 56.0), deck, true)
	_dress_skydeck(cx, cz, helix_r, y0, y1, trunk_base, trunk_h)


func _cathedral() -> void:
	var scene = load("res://assets/notredame.glb")
	if scene == null:
		push_warning("圣母院模型没导入")
		return
	var cd: Node3D = scene.instantiate()
	cd.name = "NotreDame"
	cd.position = Vector3(200.0, 0.2, 210.0)
	add_child(cd)
	_dress_landmark(cd)

	# 石质广场
	_box(Vector3(170, 0.3, 250), Vector3(200, 0.15, 240), Color("ddd5c2"), false)
	# 广场四周矮护栏
	for i in 12:
		var px := 128.0 + i * 13.0
		if px > 272.0:
			continue
		_box(Vector3(9.0, 1.0, 0.4), Vector3(px, 0.5, 176.0), Color("cfc6b2"), false)

	# 主要体块碰撞（模型局部坐标：门面在 z=0，中殿向 +Z 延伸）
	var boxes := [
		[Vector3(41, 45, 9), Vector3(0, 22.5, 4.5)],
		[Vector3(13, 20, 13), Vector3(13.5, 55, 4.5)],
		[Vector3(13, 20, 13), Vector3(-13.5, 55, 4.5)],
		[Vector3(30, 33, 69), Vector3(0, 16.5, 43.5)],
		[Vector3(48, 33, 20), Vector3(0, 16.5, 85.0)],
		[Vector3(30, 11, 69), Vector3(0, 38.0, 43.5)],
	]
	for b in boxes:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = b[0]
		cs.shape = sh
		sb.add_child(cs)
		sb.position = b[1]
		cd.add_child(sb)

	var apse := StaticBody3D.new()
	var acs := CollisionShape3D.new()
	var ash := CylinderShape3D.new()
	ash.radius = 15.0
	ash.height = 30.0
	acs.shape = ash
	apse.add_child(acs)
	apse.position = Vector3(0, 15.0, 100.0)
	cd.add_child(apse)
	# 西立面洗墙灯：跟 T 的昼夜一起变亮，照亮门洞和石灰岩，不占碰撞
	for sx in [-13.5, 0.0, 13.5]:
		var spot := SpotLight3D.new()
		spot.name = "FacadeWash"
		spot.position = Vector3(200.0 + sx, 3.2, 192.0)
		spot.rotation = Vector3(deg_to_rad(-42.0), PI, 0.0)
		spot.light_color = Color(1.0, 0.86, 0.68)
		spot.light_energy = 2.4
		spot.spot_range = 42.0
		spot.spot_angle = deg_to_rad(34.0)
		spot.shadow_enabled = false
		spot.light_indirect_energy = 1.2
		spot.add_to_group("accent_light")
		spot.set_meta("base_energy", 2.4)
		add_child(spot)


func _wtc() -> void:
	var scene = load("res://assets/wtc.glb")
	if scene == null:
		push_warning("世贸中心模型没导入")
		return
	var wtc: Node3D = scene.instantiate()
	wtc.name = "WTC"
	wtc.position = Vector3(-200.0, 0.0, 260.0)
	add_child(wtc)
	_dress_landmark(wtc)

	# 整片石质广场（盖住原来的马路格子，免得像一片空地）
	_box(Vector3(300, 0.34, 238), Vector3(-200, 0.17, 245), Color("c9ccd0"), false)
	# 广场四周行道树
	for i in range(7):
		var tx := -330.0 + i * 44.0
		_tree(tx, 132.0, randf_range(0.9, 1.3))
		_tree(tx, 355.0, randf_range(0.9, 1.3))
	for i in range(4):
		var tz := 170.0 + i * 48.0
		_tree(-345.0, tz, randf_range(0.9, 1.3))
		_tree(-55.0, tz, randf_range(0.9, 1.3))

	# 局部坐标碰撞：双塔 + 裙楼 + 广场平台
	var boxes := [
		[Vector3(63.4, 417.0, 63.4), Vector3(-48.0, 208.5, 0.0)],
		[Vector3(63.4, 417.0, 63.4), Vector3(48.0, 208.5, 0.0)],
		[Vector3(230.0, 1.2, 140.0), Vector3(0.0, 0.6, -10.0)],
	]
	for b in boxes:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = b[0]
		cs.shape = sh
		sb.add_child(cs)
		sb.position = b[1]
		wtc.add_child(sb)


func _oriental() -> void:
	var scene = load("res://assets/oriental.glb")
	if scene == null:
		push_warning("东方明珠模型没导入")
		return
	var tp: Node3D = scene.instantiate()
	tp.name = "OrientalPearl"
	tp.position = Vector3(45.0, 0.0, 285.0)
	add_child(tp)
	_dress_landmark(tp)

	# 广场
	_box(Vector3(210, 0.32, 190), Vector3(50, 0.16, 265), Color("d5d2cb"), false)
	# 塔基座碰撞
	var pod := StaticBody3D.new()
	var pcs := CollisionShape3D.new()
	var psh := CylinderShape3D.new()
	psh.radius = 42.0
	psh.height = 26.0
	pcs.shape = psh
	pod.add_child(pcs)
	pod.position = Vector3(0, 13.0, 0)
	tp.add_child(pod)
	# 两个大球体碰撞（可以停在上面）
	for s in [[28.0, 62.0], [20.5, 263.0]]:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = s[0]
		cs.shape = sh
		sb.add_child(cs)
		sb.position = Vector3(0, s[1], 0)
		tp.add_child(sb)


## 主大陆第一个十字路口上的「繁华世界」凯旋门（大理石，拱门正对南北向大路）。
## 门立在第一个路口（z=90）以北 10m 的街区人行道上（z=112）：整座门都在人行道范围，
## 横向马路（z=78..102）和纵向车道（x=-12..12）都不占，门洞净宽 26m 够双向四车道通过。
func _triumph_arch() -> void:
	var gz := GATE_Z
	var clear := 13.0        # 门洞半宽（= 车行道 24m 再留 2m）
	var spring := 8.0        # 起拱高度
	var pier_w := 10.0
	var depth := 14.0
	var total_w := (clear + pier_w) * 2.0
	var apex := spring + clear      # 拱顶 23
	var attic_h := 6.0
	var attic_top := apex + attic_h
	var px := clear + pier_w * 0.5
	for s in [-1.0, 1.0]:
		_mbox(Vector3(pier_w + 1.6, 1.0, depth + 1.4), Vector3(s * px, 0.5, gz))
		_mbox(Vector3(pier_w, apex + 1.0, depth), Vector3(s * px, (apex + 1.0) * 0.5, gz))
		for f in [-1.0, 1.0]:
			# 立面竖缝壁柱
			_mbox(Vector3(2.4, apex - 2.0, 0.8),
					Vector3(s * (px + 3.2), (apex - 1.0) * 0.5 + 0.4, gz + f * (depth * 0.5 + 0.2)))
			_mbox(Vector3(2.4, apex - 2.0, 0.8),
					Vector3(s * (px - 3.2), (apex - 1.0) * 0.5 + 0.4, gz + f * (depth * 0.5 + 0.2)))
			# 浮雕板
			_mbox(Vector3(4.2, 6.4, 0.6), Vector3(s * px, 11.0, gz + f * (depth * 0.5 + 0.5)),
					Basis(), false)
	# 墩柱水平砌缝（细出一线，卡通光照下就是一道石缝）
	for s5 in [-1.0, 1.0]:
		for k in [5.5, 9.5, 13.5, 17.5]:
			_mbox(Vector3(pier_w - 0.5, 0.26, depth + 0.35),
					Vector3(s5 * px, k, gz), Basis(), false)
	# 拱心石
	_mbox(Vector3(3.4, 3.8, depth + 1.1), Vector3(0, spring + clear + 0.6, gz), Basis(), false)
	# 拱券楔形石
	var seg := 18
	var ring_r := clear + 1.4
	var seg_len := PI * ring_r / float(seg) * 1.14
	for i in seg:
		var a := PI * float(i) / float(seg) + PI * 0.5 / float(seg)
		_mbox(Vector3(seg_len, 2.8, depth + 0.5),
				Vector3(cos(a) * ring_r, spring + sin(a) * ring_r, gz),
				Basis(Vector3.BACK, a + PI * 0.5))
	# 拱肩填角
	for s2 in [-1.0, 1.0]:
		_mbox(Vector3(pier_w + 4.0, 3.4, depth), Vector3(s2 * (clear + 4.0), apex - 1.7, gz))
	_mbox(Vector3(clear * 2.0, 2.6, depth), Vector3(0, apex - 1.3, gz))
	# 檐口 + 齿饰
	_mbox(Vector3(total_w + 2.0, 1.3, depth + 1.8), Vector3(0, apex + 0.65, gz), Basis(), false)
	_mbox(Vector3(total_w + 2.0, 1.3, depth + 1.8), Vector3(0, attic_top - 0.65, gz), Basis(), false)
	var dent := int(total_w / 1.6)
	for i in dent:
		var dx := -total_w * 0.5 + 0.8 + i * 1.6
		_mbox(Vector3(0.7, 0.55, depth + 2.0), Vector3(dx, apex + 1.6, gz), Basis(), false)
	# 阁楼（题字层）
	_mbox(Vector3(total_w, attic_h, depth), Vector3(0, apex + attic_h * 0.5, gz))
	_mbox(Vector3(total_w - 2.5, 1.0, depth - 2.5), Vector3(0, attic_top + 0.5, gz), Basis(), false)
	# 顶部四角小墩
	for s3 in [-1.0, 1.0]:
		for f3 in [-1.0, 1.0]:
			_mbox(Vector3(2.6, 1.4, 2.6),
					Vector3(s3 * (total_w * 0.5 - 2.4), attic_top + 0.7, gz + f3 * (depth * 0.5 - 1.8)),
					Basis(), false)
	# 题字夹在上下檐口之间，并探出檐口，避免「华」的上半被石梁挡住
	var text_y := apex + 2.55
	var text_z := depth * 0.5 + 1.15
	_inscription(Vector3(0, text_y, gz + text_z), 0.0)
	_inscription(Vector3(0, text_y, gz - text_z), PI)
	# 题字石框（无碰撞），框在字的外面
	var frame_y := text_y
	var frame_w := 12.4
	var frame_h := 3.15
	for f5 in [-1.0, 1.0]:
		var zf: float = gz + float(f5) * (depth * 0.5 + 0.42)
		_mbox(Vector3(frame_w, 0.28, 0.32), Vector3(0, frame_y + frame_h * 0.5, zf), Basis(), false)
		_mbox(Vector3(frame_w, 0.28, 0.32), Vector3(0, frame_y - frame_h * 0.5, zf), Basis(), false)
		_mbox(Vector3(0.28, frame_h, 0.32), Vector3(-frame_w * 0.5, frame_y, zf), Basis(), false)
		_mbox(Vector3(0.28, frame_h, 0.32), Vector3(frame_w * 0.5, frame_y, zf), Basis(), false)
	# 拱腹一道内唇线脚，贴在券石内侧，不缩进 26m 门洞的碰撞
	var lip_r := clear + 0.55
	var lip_n := 14
	var lip_len := PI * lip_r / float(lip_n) * 1.05
	for i2 in lip_n:
		var a2 := PI * float(i2) / float(lip_n) + PI * 0.5 / float(lip_n)
		_mbox(Vector3(lip_len, 0.62, depth - 1.4),
				Vector3(cos(a2) * lip_r, spring + sin(a2) * lip_r, gz),
				Basis(Vector3.BACK, a2 + PI * 0.5), false)
	# 檐口圆珠
	for i3 in range(0, dent, 2):
		var dx3 := -total_w * 0.5 + 0.8 + i3 * 1.6
		_sphere(0.32, Vector3(dx3, apex + 2.25, gz + depth * 0.5 + 1.05), Color("f4ecdc"))
		_sphere(0.32, Vector3(dx3, apex + 2.25, gz - depth * 0.5 - 1.05), Color("f4ecdc"))
	# 墩柱圆雕与拱心石圆花（低画质隐藏）；洗墙灯常开，跟昼夜走
	var bronze := _pbr(Color("c4a36a"), 0.28, 0.92)
	var wash := _pbr(Color("3a2c1c"), 0.45, 0.0, Color("ffc98a"), 2.6)
	var lod := _lod_node("DetailArch")
	for s6 in [-1.0, 1.0]:
		for f6 in [-1.0, 1.0]:
			var face_z: float = gz + float(f6) * (depth * 0.5 + 0.78)
			for hy in [7.4, 14.8]:
				_deco_cyl(lod, 1.5, 0.38, Vector3(s6 * px, hy, face_z), bronze, Vector3(PI * 0.5, 0, 0))
				_deco_cyl(lod, 0.48, 0.52, Vector3(s6 * px, hy, face_z + f6 * 0.08), bronze, Vector3(PI * 0.5, 0, 0), 10)
	_deco_cyl(lod, 1.2, 0.46, Vector3(0, spring + clear + 0.7, gz + depth * 0.5 + 0.72), bronze, Vector3(PI * 0.5, 0, 0))
	_deco_cyl(lod, 1.2, 0.46, Vector3(0, spring + clear + 0.7, gz - depth * 0.5 - 0.72), bronze, Vector3(PI * 0.5, 0, 0))
	for s7 in [-1.0, 1.0]:
		for f7 in [-1.0, 1.0]:
			_deco_box(self, Vector3(4.6, 0.26, 0.34),
					Vector3(s7 * px, 1.4, gz + f7 * (depth * 0.5 + 0.66)), wash)
	_deco_box(self, Vector3(total_w - 8.0, 0.2, 0.26),
			Vector3(0, apex + 1.42, gz + depth * 0.5 + 0.58), wash)
	_deco_box(self, Vector3(total_w - 8.0, 0.2, 0.26),
			Vector3(0, apex + 1.42, gz - depth * 0.5 - 0.58), wash)


## 大理石方盒：进独立批次（三平面石材贴图），可带旋转（拱券用）
func _mbox(size: Vector3, pos: Vector3, rot := Basis(), collide := true) -> void:
	var key := _bkey(Color.WHITE, pos)
	if not marble_batch.has(key):
		marble_batch[key] = []
	marble_batch[key].append(Transform3D(rot * Basis.from_scale(size), pos))
	if collide:
		var sb := StaticBody3D.new()
		sb.transform = Transform3D(rot, pos)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		add_child(sb)


func _tilt_box(size: Vector3, pos: Vector3, col: Color, rot_x: float, collide := true) -> void:
	# 绕 X 轴倾斜的方块（坡道用），同样进批次
	var key := _bkey(col, pos)
	if not batch_box.has(key):
		batch_box[key] = [col, []]
	var tf := Transform3D(Basis(Vector3.RIGHT, rot_x) * Basis.from_scale(size), pos)
	batch_box[key][1].append(tf)
	if collide:
		var sb := StaticBody3D.new()
		sb.position = pos
		sb.rotation.x = rot_x
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		add_child(sb)


## 沿参数曲线生成连续的坡道带面（顶面 + 两侧 + 底面），并配三角网碰撞。
## 比"一串倾斜方块"平滑：没有折角坎，车开上去不会有 24 次颠簸。
func _ribbon(points: Array, width: float, col: Color, thickness := 1.2) -> void:
	if points.size() < 2:
		return
	var half := width * 0.5
	var tl: Array = []
	var tr: Array = []
	var bl: Array = []
	var br: Array = []
	for pt in points:
		var p: Vector3 = pt[0]
		var t: Vector3 = (pt[1] as Vector3).normalized()
		var side := t.cross(Vector3.UP).normalized() * half
		tl.append(p + side)
		tr.append(p - side)
		bl.append(p + side - Vector3(0, thickness, 0))
		br.append(p - side - Vector3(0, thickness, 0))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for i in points.size() - 1:
		# 顶面
		st.add_vertex(tl[i]); st.add_vertex(tr[i]); st.add_vertex(tr[i + 1])
		st.add_vertex(tl[i]); st.add_vertex(tr[i + 1]); st.add_vertex(tl[i + 1])
		faces.append(tl[i]); faces.append(tr[i]); faces.append(tr[i + 1])
		faces.append(tl[i]); faces.append(tr[i + 1]); faces.append(tl[i + 1])
		# 底面
		st.add_vertex(bl[i]); st.add_vertex(br[i + 1]); st.add_vertex(br[i])
		st.add_vertex(bl[i]); st.add_vertex(bl[i + 1]); st.add_vertex(br[i + 1])
		# 两侧
		st.add_vertex(tl[i]); st.add_vertex(tl[i + 1]); st.add_vertex(bl[i + 1])
		st.add_vertex(tl[i]); st.add_vertex(bl[i + 1]); st.add_vertex(bl[i])
		st.add_vertex(tr[i]); st.add_vertex(br[i]); st.add_vertex(br[i + 1])
		st.add_vertex(tr[i]); st.add_vertex(br[i + 1]); st.add_vertex(tr[i + 1])
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat(col)
	add_child(mi)

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	cs.shape = shape
	sb.add_child(cs)
	add_child(sb)


func _xform_box(size: Vector3, tf: Transform3D, col: Color, collide := true) -> void:
	var key := _bkey(col, tf.origin)
	if not batch_box.has(key):
		batch_box[key] = [col, []]
	batch_box[key][1].append(Transform3D(tf.basis * Basis.from_scale(size), tf.origin))
	if collide:
		var sb := StaticBody3D.new()
		sb.transform = Transform3D(tf.basis.orthonormalized(), tf.origin)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		add_child(sb)


func _accent_lights() -> void:
	_omni(Vector3(0, 18, GATE_Z), Color(1.0, 0.78, 0.48), 2.2, 32.0)
	_omni(Vector3(200, 24, 185), Color(1.0, 0.84, 0.6), 1.8, 40.0)
	_omni(Vector3(-200, 14, 190), Color(0.7, 0.84, 1.0), 2.0, 46.0)
	_omni(Vector3(45, 55, 285), Color(1.0, 0.5, 0.38), 2.4, 38.0)
	_omni(Vector3(0, 158, -380), Color(1.0, 0.94, 0.78), 1.6, 36.0)


func _omni(pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	l.light_volumetric_fog_energy = 0.9
	l.light_indirect_energy = 1.1
	l.add_to_group("accent_light")
	l.set_meta("base_energy", energy)
	add_child(l)


func _overpass() -> void:
	var deck := Color("d5d9dc")
	var pillar := Color("c9cdd1")
	var rail := Color("b6bcc1")
	var x := -180.0
	var y_top := 16.0
	var half := 0.8
	var z_south := 70.0
	var z_north := -400.0
	var run := 78.0  # 坡道水平长度
	var angle := atan((y_top + half) / run)

	# 主桥面
	_box(Vector3(18, half * 2.0, z_south - z_north), Vector3(x, y_top, (z_south + z_north) * 0.5), deck, true)

	# 南北两端上坡：低端刚好贴地（坡面从 y=0 起），高端与桥面对齐
	for s in [1.0]:
		var sf: float = s
		var base_z: float = z_south if sf > 0.0 else z_north
		var cz: float = base_z + sf * run * 0.5
		var cy: float = (y_top - half) * 0.5
		var length: float = run / cos(angle) + 2.0
		_tilt_box(Vector3(18, half * 2.0, length), Vector3(x, cy, cz), deck, sf * angle)

	# 桥面护栏
	for side in [-9.3, 9.3]:
		_box(Vector3(0.6, 1.1, z_south - z_north), Vector3(x + side, y_top + 1.35, (z_south + z_north) * 0.5), rail, true)

	# 柱子只在桥面下方，且落在街区中线（k*90+45），不挡任何车道
	for i in range(-5, 5):
		var p := i * CELL + CELL * 0.5
		if p < z_north or p > z_south:
			continue
		_box(Vector3(2.2, y_top, 2.2), Vector3(x + 7.0, y_top * 0.5, p), pillar, true)
		_box(Vector3(2.2, y_top, 2.2), Vector3(x - 7.0, y_top * 0.5, p), pillar, true)
