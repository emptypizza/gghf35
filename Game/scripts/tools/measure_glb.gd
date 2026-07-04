extends SceneTree

# 생성된 glb의 native 높이(로컬 AABB y범위)를 실측해 출력한다.
# CharacterMesh.NATIVE_HEIGHT에 등록할 값을 얻기 위한 도구.
# sam_3_3d 등 정적 메시는 Idle 포즈가 없으므로 instantiate 직후 AABB가 곧 native 높이.
#
# 사용:
#   /opt/homebrew/bin/godot --headless --path Game -s res://scripts/tools/measure_glb.gd -- res://scripts/glbs/goblin.glb
#   (인자 생략 시 glbs/ 폴더의 모든 .glb 측정)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var paths: Array = []
	if args.is_empty():
		var dir := DirAccess.open("res://scripts/glbs")
		if dir != null:
			for f in dir.get_files():
				if f.to_lower().ends_with(".glb"):
					paths.append("res://scripts/glbs/" + f)
	else:
		paths = args
	for p in paths:
		_measure(p)
	quit()

func _measure(path: String) -> void:
	if not ResourceLoader.exists(path):
		print("[measure] MISSING: ", path)
		return
	var packed = load(path)
	if packed == null:
		print("[measure] LOAD FAIL: ", path)
		return
	var inst = packed.instantiate()
	if inst == null:
		print("[measure] INSTANTIATE FAIL: ", path)
		return
	var aabb := _collect_aabb(inst, Transform3D.IDENTITY)
	if aabb.size == Vector3.ZERO:
		print("[measure] NO MESH: ", path)
	else:
		var h := aabb.size.y
		var footy := aabb.position.y
		print("[measure] %s  height=%.2f  footY=%.2f  size=(%.2f,%.2f,%.2f)" % [path, h, footy, aabb.size.x, aabb.size.y, aabb.size.z])
	inst.free()

# 모든 MeshInstance3D의 메시 AABB를 부모 변환까지 누적해 하나의 AABB로 합친다.
func _collect_aabb(node: Node, xform: Transform3D) -> AABB:
	var acc := AABB()
	var has := false
	var local := xform
	if node is Node3D:
		local = xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var box := mi.mesh.get_aabb()
			var world := local * box
			acc = world
			has = true
	for c in node.get_children():
		var child := _collect_aabb(c, local)
		if child.size != Vector3.ZERO:
			if has:
				acc = acc.merge(child)
			else:
				acc = child
				has = true
	return acc
