class_name Grail
extends Node3D

signal reached_goal
signal died
signal health_changed(hp: float, max_hp: int)

var cx: int = GridUtil.COLS / 2
var max_hp: int = 5
var hp: float = 0.0   # 소수 HP — 물 익사 점진 드레인이 바를 부드럽게 깎게 한다(적 피격은 1.0씩).
var _invincible: float = 0.0
var _body: Node3D            # bob/무적 깜빡임 대상 (마차 전체)
var _wheels: Array[Node3D] = []
var _wheel_spin_sign: float = 1.0   # the glb cart pivot is rotated PI, so the local +x roll is inverted (-1).
var _grail_glow: StandardMaterial3D
var _grail_light: OmniLight3D

const FORWARD_SPEED: float = GridUtil.TILE_SIZE / 1.5  # 0.667 u/s

# z 위치에서 파생되는 현재 행
func get_cz() -> int:
	return GridUtil.clamp_row(roundi(position.z / GridUtil.TILE_SIZE))

func _ready() -> void:
	hp = max_hp
	_build_visual()
	position = GridUtil.cell_to_world(cx, get_cz(), 0.0)
	health_changed.emit(hp, max_hp)

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m

func _build_visual() -> void:
	# Grail wagon visual priority: (1) procedural glb cart -> (2) billboard sprite -> (3) primitive assembly.
	_body = Node3D.new()
	add_child(_body)

	# (1) Procedural grail wagon glb (build_cart_glb.gd). The model faces -Z -> rotate the pivot by PI
	# so the open back (grail) faces the camera (-z), matching the cart.png mockup framing.
	var cart := CharacterMesh.build("res://scripts/glbs/cart.glb", 1.7, [])
	if not cart.is_empty():
		var pivot: Node3D = cart["pivot"]
		pivot.rotation.y = PI
		_body.add_child(pivot)
		_wheel_spin_sign = -1.0   # the PI rotation maps local +x to world -x -> flip the sign for forward roll.
		var model: Node3D = cart["model"]

		# Collect the 4 wheels (WheelFL/FR/BL/BR). find_children returns Array[Node] -> cast to Node3D.
		for w in model.find_children("Wheel*", "Node3D", true, false):
			if w is Node3D:
				_wheels.append(w as Node3D)

		# Glowing gold grail: duplicate the mesh material, rebind via material_override, and use it as the pulse target.
		var cup := model.find_child("GrailCup", true, false)
		if cup is MeshInstance3D:
			var cup_mi := cup as MeshInstance3D
			var base_mat := cup_mi.get_active_material(0)
			if base_mat is StandardMaterial3D:
				_grail_glow = (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				cup_mi.material_override = _grail_glow
			# Soft point light at the grail. The headless dummy renderer can't create OmniLight RIDs
			# and would raise render errors in smoke tests, so skip it there. Attached to the grail node to follow rotation/scale.
			if DisplayServer.get_name() != "headless":
				_grail_light = OmniLight3D.new()
				_grail_light.light_color = Color(1.0, 0.82, 0.35)
				_grail_light.light_energy = 1.4
				_grail_light.omni_range = 2.4
				cup_mi.add_child(_grail_light)

		# Ground silhouette shadow: child of self (root) -> stays grounded regardless of bob/invincibility blink.
		add_child(CharacterMesh.make_blob_shadow(0.62))
		return

	# (2) Billboard sprite (if present), else the primitive fallback below.
	var sprite := CharacterMesh.build_billboard("res://scripts/gen/props/cart.png", 1.7)
	if sprite != null:
		_body.add_child(sprite)
		# 성배가 금빛으로 은은히 맥동한다 — 호위의 초점. Headless dummy renderer는
		# OmniLight RID를 만들지 못해 스모크 테스트에서 렌더링 에러를 내므로 건너뛴다.
		if DisplayServer.get_name() != "headless":
			_grail_light = OmniLight3D.new()
			_grail_light.position = Vector3(0.12, 1.0, 0)
			_grail_light.light_color = Color(1.0, 0.82, 0.35)
			_grail_light.light_energy = 1.4
			_grail_light.omni_range = 2.4
			_body.add_child(_grail_light)
		# 바닥 실루엣 그림자: self(루트) 자식 → bob/무적깜빡임과 무관하게 접지를 유지.
		var shadow := CharacterMesh.make_sprite_shadow(sprite.texture, 1.7)
		if shadow != null:
			add_child(shadow)
		return

	# 바닥 짐칸 판자.
	var bed := MeshInstance3D.new()
	var bedbox := BoxMesh.new()
	bedbox.size = Vector3(0.95, 0.18, 1.25)
	bed.mesh = bedbox
	bed.material_override = _mat(Color(0.50, 0.34, 0.20))
	bed.position = Vector3(0, 0.30, 0)
	_body.add_child(bed)

	# 측면 판자 2장 + 앞/뒤 보드.
	var plank_mat := _mat(Color(0.58, 0.40, 0.23))
	for sx in [-0.5, 0.5]:
		var side := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.06, 0.28, 1.2)
		side.mesh = sbox
		side.material_override = plank_mat
		side.position = Vector3(sx, 0.44, 0)
		_body.add_child(side)
	for sz in [-0.62, 0.62]:
		var endb := MeshInstance3D.new()
		var ebox := BoxMesh.new()
		ebox.size = Vector3(0.95, 0.30, 0.06)
		endb.mesh = ebox
		endb.material_override = plank_mat
		endb.position = Vector3(0, 0.45, sz)
		_body.add_child(endb)

	# 짐칸 화물(나무 상자).
	var cargo := MeshInstance3D.new()
	var cargob := BoxMesh.new()
	cargob.size = Vector3(0.4, 0.3, 0.4)
	cargo.mesh = cargob
	cargo.material_override = _mat(Color(0.66, 0.55, 0.34))
	cargo.position = Vector3(-0.16, 0.58, -0.18)
	_body.add_child(cargo)

	# 천막 캐노피(원기둥 눕힘) + 후프 살 3개.
	var canopy := MeshInstance3D.new()
	var ccyl := CylinderMesh.new()
	ccyl.top_radius = 0.5
	ccyl.bottom_radius = 0.5
	ccyl.height = 1.15
	canopy.mesh = ccyl
	canopy.material_override = _mat(Color(0.94, 0.91, 0.82))
	canopy.rotation_degrees = Vector3(90, 0, 0)
	canopy.position = Vector3(0, 0.78, 0)
	_body.add_child(canopy)
	var hoop_mat := _mat(Color(0.78, 0.75, 0.66))
	for hz in [-0.45, 0.0, 0.45]:
		var hoop := MeshInstance3D.new()
		var ht := TorusMesh.new()
		ht.inner_radius = 0.48
		ht.outer_radius = 0.54
		hoop.mesh = ht
		hoop.material_override = hoop_mat
		hoop.rotation_degrees = Vector3(0, 0, 90)
		hoop.position = Vector3(0, 0.78, hz)
		_body.add_child(hoop)

	# 바퀴 4개 (허브+살). 축이 x → z로 90° 회전. 전진 시 _wheels 굴림.
	var wheel_mat := _mat(Color(0.22, 0.16, 0.10))
	var hub_mat := _mat(Color(0.46, 0.34, 0.20))
	for wx in [-0.5, 0.5]:
		for wz in [-0.45, 0.45]:
			var wheel := Node3D.new()
			wheel.position = Vector3(wx, 0.22, wz)
			_body.add_child(wheel)
			_wheels.append(wheel)
			var tire := MeshInstance3D.new()
			var wcyl := CylinderMesh.new()
			wcyl.top_radius = 0.22
			wcyl.bottom_radius = 0.22
			wcyl.height = 0.1
			tire.mesh = wcyl
			tire.material_override = wheel_mat
			tire.rotation_degrees = Vector3(0, 0, 90)
			wheel.add_child(tire)
			var hub := MeshInstance3D.new()
			var hcyl := CylinderMesh.new()
			hcyl.top_radius = 0.07
			hcyl.bottom_radius = 0.07
			hcyl.height = 0.12
			hub.mesh = hcyl
			hub.material_override = hub_mat
			hub.rotation_degrees = Vector3(0, 0, 90)
			wheel.add_child(hub)
			for s in 3:
				var spoke := MeshInstance3D.new()
				var sb := BoxMesh.new()
				sb.size = Vector3(0.04, 0.38, 0.04)
				spoke.mesh = sb
				spoke.material_override = hub_mat
				spoke.rotation = Vector3(deg_to_rad(60.0 * float(s)), 0, 0)
				wheel.add_child(spoke)

	# 상단 성배 받침 + 발광 금색 성배.
	var pedestal := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = 0.14
	pcyl.bottom_radius = 0.18
	pcyl.height = 0.12
	pedestal.mesh = pcyl
	pedestal.material_override = _mat(Color(0.62, 0.50, 0.24))
	pedestal.position = Vector3(0, 1.34, 0)
	_body.add_child(pedestal)

	var grail := MeshInstance3D.new()
	var gcup := CylinderMesh.new()
	gcup.top_radius = 0.2
	gcup.bottom_radius = 0.08
	gcup.height = 0.32
	grail.mesh = gcup
	_grail_glow = StandardMaterial3D.new()
	_grail_glow.albedo_color = Color(1, 0.84, 0)
	_grail_glow.emission_enabled = true
	_grail_glow.emission = Color(1, 0.7, 0)
	_grail_glow.emission_energy_multiplier = 1.8
	grail.material_override = _grail_glow
	grail.position = Vector3(0, 1.56, 0)
	_body.add_child(grail)

	# 프리미티브 마차 접지 그림자(self 루트 자식 → bob과 무관). 폭 넓은 마차라 큰 타원 blob.
	add_child(CharacterMesh.make_blob_shadow(0.62))

func _process(delta: float) -> void:
	# 위아래 bob
	_body.position.y = sin(Time.get_ticks_msec() / 300.0) * 0.05

	# Wheel roll (from forward speed). The glb cart's PI pivot rotation flips the roll axis, so invert the sign.
	var spin := FORWARD_SPEED / 0.22 * delta * _wheel_spin_sign
	for w in _wheels:
		w.rotate_x(spin)

	# 성배 은은한 맥동. Headless에서는 렌더 리소스 갱신이 필요 없고 dummy renderer 에러를 낸다.
	if DisplayServer.get_name() != "headless":
		if _grail_glow != null:
			_grail_glow.emission_energy_multiplier = 1.6 + sin(Time.get_ticks_msec() / 250.0) * 0.4
		if _grail_light != null:
			_grail_light.light_energy = 1.4 + sin(Time.get_ticks_msec() / 250.0) * 0.4

	# 무적 깜빡임
	if _invincible > 0.0:
		_invincible -= delta
		_body.visible = fposmod(Time.get_ticks_msec() / 100.0, 2.0) < 1.0
	else:
		_body.visible = true

	var goal_z := (GridUtil.ROWS - 1) * GridUtil.TILE_SIZE
	if position.z >= goal_z:
		reached_goal.emit()
		set_process(false)
		return
	position += Vector3(0, 0, FORWARD_SPEED * delta)

# End-of-game (win/lose) freeze: if _process stops mid invincibility-blink the wagon could freeze while invisible,
# so clean up the blink state (force _body visible) and disable processing. Called by GameManager._freeze_actors.
func freeze() -> void:
	_invincible = 0.0
	if _body != null:
		_body.visible = true
	set_process(false)

func is_invincible() -> bool:
	return _invincible > 0.0

func take_damage() -> bool:
	# 적 피격: 1.0포인트 깎고 1초 무적. 실제로 피해를 입혔으면 true, 무적이라 무시했으면 false.
	if _invincible > 0.0:
		return false
	hp = maxf(0.0, hp - 1.0)
	_invincible = 1.0
	health_changed.emit(hp, max_hp)
	if hp <= 0.0:
		died.emit()
	return true

# 물 익사 점진 피해(무적과 무관, 매 프레임 amount만큼 부드럽게 깎임). 실제로 깎였으면 true.
func drain(amount: float) -> bool:
	if hp <= 0.0 or amount <= 0.0:
		return false
	hp = maxf(0.0, hp - amount)
	health_changed.emit(hp, max_hp)
	if hp <= 0.0:
		died.emit()
	return true
