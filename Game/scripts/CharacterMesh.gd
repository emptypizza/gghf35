class_name CharacterMesh

# glbs/ 의 복셀 캐릭터(Node3D 루트 + 다수 MeshInstance3D + AnimationPlayer)를
# "타일 기준 캐릭터"로 정규화해서 재사용한다. 각 glb의 native 크기가 제각각이라
# (Warrior/Healer/Wizard/Crow/Boogeyman) target_height에 맞춰 균일 스케일한다.
#
# build()가 돌려주는 구조(2단):
#   pivot(Node3D, scale=1) ─ glb 루트(model, scale=target/native, Idle 재생)
# 부모(Player/Enemy/GameManager)는 pivot에만 hop·squash·회전을 건다(base scale=ONE).
# glb 루트(model)에 직접 스케일을 거는 건 기존 Test Ch.glb(scale 0.03)에서 검증된 방식.
#
# native 높이는 헤드리스로 Idle 포즈를 정착시킨 뒤 실측한 값(_measure_glb.gd).
# bind 포즈(T-pose)는 팔이 벌어져 더 크므로 런타임 AABB 자동측정 대신 이 실측값을 쓴다.
# 발(footY)은 모든 모델에서 원점에 거의 붙어 있어(±0.7 native) 별도 보정이 필요 없다.

# 깊이 미기록 blend 빌보드의 그리기 순서(Crossy Road식 레이어링): 값이 클수록 위에 그려진다.
# 주인공은 통나무에 올라타므로 늘 통나무 위에, 발밑 그림자는 둘보다 아래에 그려진다.
# 주인공을 실제 깊이로 가려야 하는 것(나무·마차·포탈·적 스프라이트)은 ALPHA_CUT_OPAQUE_PREPASS로
# 깊이를 기록하므로, 이 우선순위가 아니라 깊이 테스트가 가림을 결정한다.
const PRIORITY_PLAYER := 2
const PRIORITY_LOG := 0
const PRIORITY_SHADOW := -1

const NATIVE_HEIGHT := {
	"res://scripts/glbs/Warrior 01.glb": 48.2,
	"res://scripts/glbs/Wizard 01.glb": 48.2,
	"res://assets/Gatpa.glb": 44.04,
	"res://scripts/glbs/Boogeyman 01.glb": 113.1,
	"res://scripts/Test Ch.glb": 41.3,
	"res://scripts/glbs/goblin.glb": 0.96,  # 절차 복셀(build_goblin_glb.gd), export 시 AABB 실측.
	"res://scripts/glbs/slime.glb": 0.72,   # 절차 복셀 주먹밥 슬라임(build_slime_glb.gd), export 시 AABB 실측.
	"res://scripts/glbs/slime_salmon.glb": 1.04,  # 연어 토핑 변형(같은 빌더; slime.glb 자리에 스왑 가능).
	"res://scripts/glbs/cart.glb": 1.59,    # procedural grail wagon (build_cart_glb.gd); AABB measured at export.
	"res://scripts/glbs/Healer 01.glb": 48.43,  # hero healer (measured at settled Idle pose; same rig scale as Warrior/Wizard).
	"res://scripts/glbs/hero_voxel.glb": 1.15,  # procedural voxel hero swordsman (build_hero_glb.gd); AABB measured at export.
}
const FALLBACK_NATIVE_H := 45.0
const DEFAULT_IDLE := ["Idle", "Idle01", "Idle02"]

# 한낮 태양이 진행하는 방향(light travel). 빌보드 실루엣 그림자가 어느 쪽으로 늘어질지 결정한다.
# 기본값은 GameManager의 태양 회전(-52,-40,0)에서 유도한 근사. _build_environment가 실제
# 라이트 노드 기준으로 set_sun_direction()으로 정밀 갱신한다(모든 렌더러에서 그림자 방향 일치).
static var sun_dir := Vector3(0.396, -0.788, -0.472).normalized()

static func set_sun_direction(direction: Vector3) -> void:
	if direction.length_squared() > 0.0001:
		sun_dir = direction.normalized()

# glb PackedScene 캐시 + 스레드 프리로드(load() 메인 스레드 히칭 제거).
# 큰 캐릭터 glb(영웅 87~94MB·Boogeyman 24MB)를 첫 탭/첫 스폰 때 동기 load하면 게임 도중 프레임이
# 크게 튄다(Android 실기기 가시적 스톨). warm()이 씬 로드 때 백그라운드 스레드 로드를 걸어 두고,
# build()가 완료본을 받아 instantiate만 한다. 모든 호출은 메인 스레드(_ready·HUD 시그널)에서만
# 일어나므로 두 Dictionary는 별도 락이 필요 없다.
static var _cache: Dictionary = {}       # glb_path -> PackedScene(로드 완료본)
static var _requested: Dictionary = {}   # glb_path -> true(스레드 요청 발행됨)
static var _load_failed: Dictionary = {} # glb_path -> true (load attempted and failed; memoized)

# True when the glb at path can ACTUALLY be loaded — not merely present on disk.
# ResourceLoader.exists() stays true while the imported artifact is missing or
# corrupt (the committed .import sidecar is enough), so callers that must predict
# a build() fallback — e.g. Log matching the player's billboard branch — need a
# real load attempt. Successful loads land in _cache (shared with build(), so the
# later real consumer pays nothing extra); failures are memoized so a broken
# asset is not re-loaded once per caller.
static func scene_loadable(glb_path: String) -> bool:
	if _cache.has(glb_path):
		return true
	if _load_failed.has(glb_path):
		return false
	if not ResourceLoader.exists(glb_path) or _resolve_scene(glb_path) == null:
		_load_failed[glb_path] = true
		return false
	return true

# 씬 로드 시 호출: paths의 glb를 백그라운드 스레드 로드로 예열한다.
# 이미 캐시됐거나 요청 중이거나 디스크에 없는 경로는 건너뛴다(툴/헤드리스에서도 안전).
static func warm(paths: Array) -> void:
	for p in paths:
		var path := String(p)
		if path.is_empty() or _cache.has(path) or _requested.has(path):
			continue
		if not ResourceLoader.exists(path):
			continue
		if ResourceLoader.load_threaded_request(path) == OK:
			_requested[path] = true

# build()의 PackedScene 확보 순서:
#   ① 캐시 히트 → 즉시 반환
#   ② warm()이 스레드 요청을 걸어 뒀으면 결과 수령
#        READY면 즉시, IN_PROGRESS면 여기서 완료까지 블록되지만 warm의 head start 덕에 보통 짧다
#        (트레이드오프: 예열 직후 바로 쓰면 잠깐 대기할 수 있으나, 콜드 load() 풀 블록보다 짧다)
#   ③ 요청이 없었거나(예열 안 한 툴/테스트) 스레드 로드 실패 → 동기 load 폴백(기존 경로 보존)
# 어떤 경로로 얻었든 결과는 항상 캐시한다.
static func _resolve_scene(glb_path: String) -> PackedScene:
	if _cache.has(glb_path):
		return _cache[glb_path]
	if _requested.has(glb_path):
		var status := ResourceLoader.load_threaded_get_status(glb_path)
		# On web (single-threaded wasm, thread_support=false) a blocking
		# load_threaded_get on an in-progress request can stall or hang the page:
		# collect only finished requests there and fall through to the direct
		# synchronous load() below otherwise.
		var collectable := status == ResourceLoader.THREAD_LOAD_LOADED \
			or (status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not OS.has_feature("web"))
		if collectable:
			var res = ResourceLoader.load_threaded_get(glb_path)  # IN_PROGRESS면 완료까지 블록.
			_requested.erase(glb_path)  # 요청 슬롯 소비됨 → 이후엔 캐시가 진실.
			if res is PackedScene:
				_cache[glb_path] = res
				return res
	var packed = load(glb_path)  # 폴백: 예열 안 됨/스레드 실패. 툴·테스트 경로 보존.
	if packed is PackedScene:
		_cache[glb_path] = packed
		return packed
	return null

# 실패 시 {} 반환 → 호출부가 스프라이트/프리미티브로 폴백.
static func build(glb_path: String, target_height: float, idle_names: Array = DEFAULT_IDLE) -> Dictionary:
	if not ResourceLoader.exists(glb_path):
		return {}
	var packed := _resolve_scene(glb_path)
	if packed == null:
		return {}
	var inst = packed.instantiate()
	if inst == null or not (inst is Node3D):
		return {}
	var model: Node3D = inst
	var native: float = NATIVE_HEIGHT.get(glb_path, FALLBACK_NATIVE_H)
	model.scale = Vector3.ONE * (target_height / maxf(native, 0.01))
	var pivot := Node3D.new()
	pivot.add_child(model)
	var ap := _find_anim(model)
	if ap != null:
		play_loop(ap, idle_names)
	return {"pivot": pivot, "anim": ap, "model": model}

# 투명 PNG prop을 카메라를 향하는 빌보드 Sprite3D로 만든다(나무/통나무/마차/포탈).
# world_size = 목표 크기(월드 유닛). fit="height"=높이 기준, "width"=너비 기준 스케일.
# 밑면이 바닥(y=0)에 닿도록 position.y 자동 설정(호출부가 덮어쓸 수 있음).
# 텍스처 없으면 null 반환 → 호출부가 프리미티브로 폴백.
static func build_billboard(tex_path: String, world_size: float, fit: String = "height") -> Sprite3D:
	if DisplayServer.get_name() == "headless":
		return null
	var tex := _load_billboard_texture(tex_path)
	if tex == null:
		return null
	var s := Sprite3D.new()
	s.texture = tex
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.transparent = true
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	var denom := float(tex.get_height()) if fit == "height" else float(tex.get_width())
	s.pixel_size = world_size / maxf(denom, 1.0)
	s.position.y = float(tex.get_height()) * s.pixel_size * 0.5
	return s

# 빌보드 텍스처 로드. 1순위: 임포트된 리소스(익스포트 빌드·에디터 정상 경로).
# 2순위: 아직 임포트 안 된 dev/headless 체크아웃에서 원본 PNG를 디스크에서 직접 읽는다
# → 주인공(은빛 도토) 등 빌보드가 import 전에도 항상 뜨고 glb로 폴백하지 않는다.
# (익스포트 빌드에선 항상 1순위가 잡히므로 2순위 코드는 실행되지 않는다.)
static func _load_billboard_texture(tex_path: String) -> Texture2D:
	if ResourceLoader.exists(tex_path):
		var res = load(tex_path)
		if res is Texture2D:
			return res
	var img := Image.new()
	if img.load(tex_path) == OK:
		return ImageTexture.create_from_image(img)
	return null

# 발밑 블롭 그림자용 부드러운 원형 알파 텍스처(1회 생성·캐시). 빌보드 캐릭터는 실제 그림자를
# 안 드리우므로 접지감을 위해 바닥에 깔 반투명 검은 원판을 만든다.
static var _blob_tex: Texture2D

static func _blob_texture() -> Texture2D:
	if _blob_tex != null:
		return _blob_tex
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length() / c  # 0(중심)~~1.41(모서리)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a  # 가장자리 부드럽게
			img.set_pixel(x, y, Color(0, 0, 0, a * 0.62))  # 밝은 잔디 위에서도 또렷이 읽히게.
	_blob_tex = ImageTexture.create_from_image(img)
	return _blob_tex

# 발밑 블롭 그림자(바닥에 평평히 눕는 반투명 검은 원판). radius=월드 반경.
# 호출부가 캐릭터의 루트(hop/scale 안 받는 노드)에 add_child 해야 그림자가 바닥에 머문다.
static func make_blob_shadow(radius: float = 0.42) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if DisplayServer.get_name() == "headless":
		return mi
	var q := PlaneMesh.new()      # PlaneMesh 기본 법선 +Y → 바닥에 평평. size=(폭 X, 길이 Z).
	q.size = Vector2(radius * 2.0, radius * 2.6)  # 태양 방향으로 길쭉하게(원근감 + 몸통 밑 가림 방지).
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = _blob_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED  # 바닥 데칼이라 깊이 미기록(z-fight 방지).
	mi.material_override = m
	# 실루엣 그림자(make_sprite_shadow)와 같은 태양 수평 방향으로 드리운다 → glb(Boogeyman 등)도
	# 몸통 바로 밑에 숨지 않고 옆으로 그림자가 읽혀, 스프라이트 적과 그림자 연출이 일관된다.
	var h := Vector3(sun_dir.x, 0.0, sun_dir.z)
	if h.length_squared() < 0.0001:
		h = Vector3(0.4, 0.0, -0.5)
	h = h.normalized()
	mi.rotation = Vector3(0.0, atan2(h.x, h.z), 0.0)  # 긴 축(local +Z)을 태양 수평 방향에 정렬(평면은 바닥 유지).
	mi.position = h * (radius * 0.7) + Vector3(0.0, 0.03, 0.0)  # 발밑에서 태양 진행 방향으로 살짝 빼 가림 방지.
	return mi

# 실루엣 그림자: 캐릭터의 (빌보드)텍스처를 바닥에 눕혀 검게 투영한 평면 스프라이트.
# blob과 달리 텍스처 알파 모양 그대로라 "캐릭터 실루엣에 맞는" 그림자가 된다.
# 라이트 그림자에 의존하지 않으므로 데스크톱/모바일/헤드리스 모두에서 동일하게 그려진다.
#   tex        : 캐릭터 스프라이트 텍스처(투명 PNG)
#   world_size : 캐릭터의 월드 크기(height/width 기준, 캐릭터 빌보드와 동일 값)
#   fit        : "height"(높이 기준) | "width"
#   hframes/vframes : 스프라이트 시트면 프레임 격자(그림자도 같은 프레임을 보이게 동기화 가능)
# 호출부는 캐릭터 루트(hop/스쿼시를 안 받는 노드)에 add_child 해야 바닥에 머문다.
# 시트 그림자는 반환된 Sprite3D.frame을 캐릭터 프레임과 함께 갱신한다.
static func make_sprite_shadow(tex: Texture2D, world_size: float, fit: String = "height", hframes: int = 1, vframes: int = 1) -> Sprite3D:
	if tex == null or DisplayServer.get_name() == "headless":
		return null
	var hf := maxi(hframes, 1)
	var vf := maxi(vframes, 1)
	var s := Sprite3D.new()
	s.texture = tex
	s.hframes = hf
	s.vframes = vf
	s.shaded = false
	s.transparent = true
	s.modulate = Color(0.0, 0.0, 0.0, 0.55)  # 반투명 검정 → 텍스처 알파 모양만 남는다(또렷한 실루엣).
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	s.render_priority = PRIORITY_SHADOW  # 타일 위·캐릭터 아래(투명 정렬 안정화).
	var frame_h := float(tex.get_height()) / float(vf)
	var frame_w := float(tex.get_width()) / float(hf)
	var denom := frame_h if fit == "height" else frame_w
	s.pixel_size = world_size / maxf(denom, 1.0)

	# 태양 진행 방향의 수평 성분으로 그림자를 늘인다(머리=먼 쪽, 발=캐릭터 발밑).
	var h := Vector3(sun_dir.x, 0.0, sun_dir.z)
	if h.length_squared() < 0.0001:
		h = Vector3(0.4, 0.0, -0.5)
	h = h.normalized()
	var vert := maxf(-sun_dir.y, 0.05)
	var horiz := Vector2(sun_dir.x, sun_dir.z).length()
	var len_factor := clampf(horiz / vert, 0.45, 1.7)  # 태양이 낮을수록 길어진다.
	# 바닥에 눕히고(-90° about X) 머리(local +Y)가 h를 향하도록 yaw.
	var phi := atan2(-h.x, -h.z)
	s.rotation = Vector3(-PI / 2.0, phi, 0.0)
	s.scale = Vector3(1.0, len_factor, 1.0)  # 길이 방향만 신축(폭=실루엣 폭 유지).
	var half_len := frame_h * s.pixel_size * len_factor * 0.5
	s.position = h * half_len + Vector3(0.0, 0.04, 0.0)  # 발밑이 캐릭터 발에, 살짝 띄워 z-fight 방지.
	return s

# 루프 재생: names 중 처음 존재하는 클립을 LOOP로 재생. 없으면 첫 클립. 반환=재생한 이름.
# blend >= 0 crossfades over that many seconds (smooths Idle<->move transitions). Default -1 = engine default.
static func play_loop(ap: AnimationPlayer, names: Array, blend: float = -1.0) -> String:
	for n in names:
		if ap.has_animation(n):
			_set_loop(ap, n)
			ap.play(n, blend)
			return n
	var list := ap.get_animation_list()
	if list.size() > 0:
		_set_loop(ap, list[0])
		ap.play(list[0], blend)
		return list[0]
	return ""

static func _set_loop(ap: AnimationPlayer, anim_name: String) -> void:
	var clip := ap.get_animation(anim_name)
	if clip != null:
		clip.loop_mode = Animation.LOOP_LINEAR

# 이름이 prefixes 중 하나로 시작하는 MeshInstance3D에 단색 material_override를 입힌다.
# 복셀 캐릭터는 파츠별 메시라, 머리카락 파츠(예: Warrior의 "ha"/"hha")만 골라 색을 바꿀 수 있다.
# 반환: 색칠한 메시 수. (material_override는 텍스처를 무시한 평면색 → 깔끔한 단색)
static func recolor_parts(root: Node, prefixes: Array, color: Color) -> int:
	var n := 0
	if root is MeshInstance3D:
		var ln := root.name.to_lower()
		for p in prefixes:
			if ln.begins_with(p):
				var m := StandardMaterial3D.new()
				m.albedo_color = color
				(root as MeshInstance3D).material_override = m
				n += 1
				break
	for c in root.get_children():
		n += recolor_parts(c, prefixes, color)
	return n

static func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var r := _find_anim(c)
		if r != null:
			return r
	return null
