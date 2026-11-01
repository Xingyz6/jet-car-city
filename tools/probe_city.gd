extends SceneTree
## 探针：只跑城市生成，统计节点类型/数量，检查招牌与 Kenney 模型有没有真的生成。
## 用法：Godot --headless --path . --script tools/probe_city.gd


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed(int(a.substr(7)))
	var c := Node3D.new()
	c.set_script(load("res://scripts/city.gd"))
	root.add_child(c)
	c.build()
	print("城市生成耗时 %d ms" % (Time.get_ticks_msec() - t0))
	var mi := 0
	var label := 0
	var bodies := 0
	var mm := 0
	var tris := 0
	for n in _walk(c):
		if n is MeshInstance3D:
			mi += 1
			var m: Mesh = (n as MeshInstance3D).mesh
			if m is ArrayMesh:
				for s in m.get_surface_count():
					tris += m.surface_get_array_len(s) / 3
		elif n is Label3D:
			label += 1
		elif n is StaticBody3D:
			bodies += 1
		elif n is MultiMeshInstance3D:
			mm += 1
	print("MeshInstance=%d MultiMesh=%d Label3D=%d StaticBody=%d 三角≈%d 子节点=%d" % [
		mi, mm, label, bodies, tris, c.get_child_count()])
	var shown := 0
	for n in _walk(c):
		if n is Label3D and shown < 60:
			print("  招牌 '%s' 位置=(%.0f, %.1f, %.0f) rot_y=%.0f°" % [
				(n as Label3D).text, n.position.x, n.position.y,
				n.position.z, rad_to_deg((n as Label3D).rotation.y)])
			shown += 1
	c.free()
	quit()


func _walk(n: Node) -> Array[Node]:
	var out: Array[Node] = [n]
	for ch in n.get_children():
		out.append_array(_walk(ch))
	return out
