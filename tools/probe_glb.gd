extends SceneTree
## 探针：加载 assets/kenney 下所有 GLB，打印包围盒尺寸与网格数。
## 用法：Godot --headless --path . --script tools/probe_glb.gd


func _initialize() -> void:
	var dirs := ["res://assets/kenney/commercial", "res://assets/kenney/suburban"]
	var rows: Array[String] = []
	for d in dirs:
		var da := DirAccess.open(d)
		if da == null:
			print("MISS ", d)
			continue
		var files: Array[String] = []
		for f in da.get_files():
			if f.ends_with(".glb"):
				files.append(f)
		files.sort()
		for f in files:
			var ps: PackedScene = load(d + "/" + f)
			if ps == null:
				print("LOADFAIL ", f)
				continue
			var n := ps.instantiate()
			var aabb := AABB()
			var first := true
			var meshes := 0
			var verts := 0
			for mi in _all_meshes(n):
				meshes += 1
				verts += mi.mesh.get_faces().size() / 3
				var b: AABB = mi.get_aabb()
				if first:
					aabb = b
					first = false
				else:
					aabb = aabb.merge(b)
			rows.append("%-40s size=(%.2f, %.2f, %.2f) meshes=%d verts=%d" % [
				f, aabb.size.x, aabb.size.y, aabb.size.z, meshes, verts])
			n.free()
	print("\n".join(rows))
	quit()


func _all_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(_all_meshes(c))
	return out
