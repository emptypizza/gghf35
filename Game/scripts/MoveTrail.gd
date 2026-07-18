class_name MoveTrail
extends Node3D

# Visual-only trail ("one-stroke") painting the grid cells the hero voluntarily hopped
# across in translucent cyan (move-guide tone). While the stroke keeps growing, every
# stamped cell stays at full alpha. A short input gap after the last stamp ends the
# stroke; the finished stroke is held briefly, then wiped in PAINT order — the
# first-painted cell vanishes first and the last-painted cell last, like a tail chasing
# the hero (flipped from the earlier rewind after playtest feedback). Each cell runs its
# own short staggered fade (timings and rationale in GameConfig.TRAIL_FADE_*). Re-input
# during the wipe keeps the surviving (still visible) cells — snapped back to full
# alpha — and continues the stroke; fully vanished cells stay gone (they leave the DoT
# set, see has_visited; their slots are reclaimed by the compaction on the next stamp).
# Same lifecycle as MoveGuide (GameManager creates -> attach -> freed on restart) but
# driven by the Player.hopped signal (knockback/splash/log drift bypass try_hop and emit
# nothing = voluntary moves only). Renders one flat quad per cell into a single MultiMesh
# -> 1 draw call; per-instance colors carry the per-cell fade, and per frame only the
# cells inside the moving fade window are rewritten. That is O(window) for typical
# strokes; past ~13 cells the span cap compresses stagger intervals, so the window (and
# per-frame CPU color writes) grows toward ~0.37×stroke — bounded by the 570-cell board.
# Public API: attach(player), stamp_cell(cx, cz), clear(), visited_count(),
#             visible_count(), has_visited(cx, cz), cell_alpha(cx, cz),
#             set_visible_enabled(enabled).

const STAMP_Y := 0.04            # 잔디 top(0) 위, 강가 데칼(mud 0.02/foam 0.015) 위, 꽃 0.06·잔풀 0.08 아래
const QUAD_SIZE := 0.88          # 1.0 미만이라 칸 사이 여백 → 연속 리본이 아니라 밟은 칸 스탬프로 읽힘
const TRAIL_COLOR := Color(0.30, 0.82, 0.92, 0.5)  # 이동 가이드 톤의 청록(a = 알파)
const IDLE_SECONDS := 0.35       # 연속 hop 간격(~0.12s)의 약 3배: 크루즈는 유지하고 실제 정지만 감지
const HOLD_SECONDS := 0.15       # 완성된 한 획을 최대 알파로 잠깐 보여주는 시간
const FADE_START_SECONDS := IDLE_SECONDS + HOLD_SECONDS

var _player: Player
var _mm: MultiMesh
var _material: StandardMaterial3D
var _slot_of: PackedInt32Array   # 셀 인덱스 -> MultiMesh 슬롯(-1 = 없음)
var _cell_of: PackedInt32Array   # slot -> cell index (inverse of _slot_of; slot order IS paint order)
var _alpha_of: PackedFloat32Array  # slot -> alpha multiplier shadow. The MultiMesh instance
                                   # color is write-only in practice: the headless dummy
                                   # renderer does not round-trip get_instance_color, so
                                   # logic/tests read this array instead of the renderer.
var _count := 0                  # slots used this stroke (= next free slot). Live range is [_head, _count).
var _head := 0                   # first live slot — the wipe retires slots from the FRONT (paint order), so
                                 # vanished cells form a prefix. Non-zero only while a wipe runs: the next
                                 # stamp compacts the live range back to slot 0 (no slot leak across wipes).
var _idle := 0.0                 # 마지막 스탬프 후 경과 초(무입력 타이머). 스탬프마다 0으로 리셋.
var _enabled := true
var _fading := false             # true while the paint-order wipe is running
var _fade_base := 0              # _head captured when the wipe began — anchors per-slot fade start times
var _fade_len := 0               # live stroke length captured when the wipe began (fixes the stagger cadence)
var _dim_to := 0                 # one past the highest dimmed slot — recovery restores [_head, _dim_to)

func _ready() -> void:
	_build()

func _build() -> void:
	var n := GridUtil.COLS * GridUtil.ROWS
	_slot_of = PackedInt32Array()
	_slot_of.resize(n)
	_slot_of.fill(-1)
	_cell_of = PackedInt32Array()
	_cell_of.resize(n)              # only slots < _count are ever read; stamp writes them first
	_alpha_of = PackedFloat32Array()
	_alpha_of.resize(n)
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # 빛 무관 안정색(MoveGuide와 동일)
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA      # 잔디가 비쳐 "칠한" 느낌
	_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_material.vertex_color_use_as_albedo = true                     # per-instance 색이 albedo를 구동
	_material.albedo_color = Color.WHITE
	var quad := PlaneMesh.new()
	quad.size = Vector2(QUAD_SIZE, QUAD_SIZE)                 # XZ 평면, 법선 +Y(지면 방향)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true                                    # ★instance_count보다 먼저(뒤에 켜면 재할당돼 색 유실)
	_mm.mesh = quad
	_mm.instance_count = n                                   # 프리할당 → 재할당 없이 성장
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.material_override = _material
	add_child(mmi)  # 유일 자식(테스트 child-count 체크). 노드 position은 원점 고정.

func attach(player: Player) -> void:
	_player = player
	# try_hop이 셀을 실제로 옮긴 자발적 이동만 신호가 온다.
	player.hopped.connect(_on_hopped)

func set_visible_enabled(enabled: bool) -> void:
	_enabled = enabled
	visible = enabled

# 자발적 hop 신호 핸들러 — 물 정책 적용. 열린 물칸(익사칸)은 스킵, 안전한 다리 칸은 칠한다.
func _on_hopped(cx: int, cz: int) -> void:
	if LaneConfig.is_drown_cell(cx, cz):
		return
	stamp_cell(cx, cz)

# 한 칸을 궤적으로 찍는다. 새 슬롯을 할당했으면 true, 이미 있는 칸(dedup)이면 false.
# 어느 경우든 무입력 타이머(_idle)를 0으로 리셋해 스트로크를 이어간다.
func stamp_cell(cx: int, cz: int) -> bool:
	if cx < 0 or cx >= GridUtil.COLS or cz < 0 or cz >= GridUtil.ROWS:
		return false
	_idle = 0.0
	_recover_from_fade()  # re-input mid-wipe: surviving cells snap back, vanished stay gone
	if _head > 0:
		_compact()  # reclaim the vanished prefix so slot order stays paint order from 0
	var idx := cz * GridUtil.COLS + cx
	if _slot_of[idx] >= 0:
		return false  # 이미 이 스트로크에 있는 칸 — 스트로크만 이어감(타이머 리셋 위에서 완료)
	var slot := _count
	_slot_of[idx] = slot
	_cell_of[slot] = idx
	_alpha_of[slot] = 1.0
	_mm.set_instance_transform(slot, Transform3D(Basis(), GridUtil.cell_to_world(cx, cz, STAMP_Y)))
	_mm.set_instance_color(slot, TRAIL_COLOR)  # 최대 알파로 스탬프 — 스트로크 도중 페이드 없음
	_count += 1
	_mm.visible_instance_count = _count
	return true

func _process(delta: float) -> void:
	if not _enabled or _count == 0:
		return
	_idle += delta
	if _idle < FADE_START_SECONDS:
		return  # stroke alive (or hold): every stamped cell already sits at full alpha
	_update_fade(_idle - FADE_START_SECONDS)

# Interval between successive cells STARTING their fade. Fixed cadence for typical
# strokes; compressed so marathon strokes still finish within the span cap (rationale on
# the constants in GameConfig).
static func fade_interval(stroke_len: int) -> float:
	if stroke_len <= 1:
		return GameConfig.TRAIL_FADE_STAGGER_SECONDS
	return minf(GameConfig.TRAIL_FADE_STAGGER_SECONDS,
		GameConfig.TRAIL_FADE_SPAN_MAX_SECONDS / float(stroke_len - 1))

# Total wipe duration for a stroke of the given length: last fade start + one cell fade.
static func fade_total_seconds(stroke_len: int) -> float:
	return fade_interval(stroke_len) * float(maxi(stroke_len, 1) - 1) \
		+ GameConfig.TRAIL_FADE_CELL_SECONDS

# Paint-order wipe, driven by fade_t = seconds since the wipe began. Slot order IS paint
# order, so live slot s has wipe index w = s - _fade_base and its fade runs over
# [w*interval, w*interval + CELL]. Fully faded slots always form a PREFIX of the live
# range; a MultiMesh can only truncate from the tail, so retiring one means writing its
# color to alpha 0 (the dead prefix stays allocated until the wipe ends or the next stamp
# compacts) and dropping it from _slot_of — which is exactly the visited/DoT set
# resolve_trail consults, so fully-vanished paint never burns. Cells whose fade has not
# started keep their stamped color untouched; only the cells inside the moving window are
# rewritten each frame (O(window) for typical strokes; under the span cap the window
# scales with stroke length — see the header note).
func _update_fade(fade_t: float) -> void:
	if not _fading:
		_fading = true
		_fade_base = _head
		_fade_len = _count - _head
		_dim_to = _head
	var interval := fade_interval(_fade_len)
	# Retire fully-faded head slots (first painted dies first).
	var gone := TRAIL_COLOR
	gone.a = 0.0
	while _head < _count \
			and fade_t >= float(_head - _fade_base) * interval + GameConfig.TRAIL_FADE_CELL_SECONDS:
		_slot_of[_cell_of[_head]] = -1  # drop from the visited/DoT set
		_alpha_of[_head] = 0.0
		_mm.set_instance_color(_head, gone)
		_head += 1
	if _head >= _count:
		clear()  # whole stroke wiped — resets slots/timers/flags for the next stroke
		return
	# Update alpha only inside the active fade window, scanning forward from the head.
	var s := _head
	while s < _count:
		var local := (fade_t - float(s - _fade_base) * interval) \
			/ GameConfig.TRAIL_FADE_CELL_SECONDS
		if local <= 0.0:
			break  # later cells have not started fading — colors untouched (full alpha)
		var remaining := 1.0 - clampf(local, 0.0, 1.0)
		var mult := remaining * remaining  # quadratic ease-out, same feel as the old fade
		var color := TRAIL_COLOR
		color.a *= mult
		_alpha_of[s] = mult
		_mm.set_instance_color(s, color)
		s += 1
	_dim_to = maxi(_dim_to, s)

# Re-input during the wipe: keep the surviving (still visible) cells and snap them back to
# full alpha so the stroke visibly resumes; cells that fully vanished stay gone (the
# retire loop already dropped them). Restores exactly [_head, _dim_to) — the only slots
# the fade window ever dimmed; later slots still hold their stamped full-alpha color.
# O(dimmed cells), once per re-entry.
func _recover_from_fade() -> void:
	if not _fading:
		return
	for s in range(_head, _dim_to):
		_alpha_of[s] = 1.0
		_mm.set_instance_color(s, TRAIL_COLOR)
	_fading = false
	_fade_base = 0
	_fade_len = 0
	_dim_to = 0

# Reclaim the vanished prefix after a partial wipe: shift the live slots down to start at
# slot 0, restoring "slot order == paint order from 0" and freeing the dead prefix for
# reuse. Runs on the first stamp after a partial wipe, AFTER recovery (every live cell is
# back at full alpha), O(live stroke) — so slots can never leak across repeated wipes.
func _compact() -> void:
	var live := _count - _head
	for i in range(live):
		var idx := _cell_of[_head + i]
		var cz := floori(float(idx) / float(GridUtil.COLS))
		var cx := idx - cz * GridUtil.COLS
		_cell_of[i] = idx
		_slot_of[idx] = i
		_alpha_of[i] = 1.0
		_mm.set_instance_transform(i, Transform3D(Basis(), GridUtil.cell_to_world(cx, cz, STAMP_Y)))
		_mm.set_instance_color(i, TRAIL_COLOR)
	_count = live
	_head = 0
	_dim_to = 0
	_mm.visible_instance_count = _count

# 슬롯을 모두 반납해 다음 스트로크가 빈 상태로 시작하도록 한다.
func clear() -> void:
	_slot_of.fill(-1)
	_count = 0
	_head = 0
	_idle = 0.0
	_fading = false
	_fade_base = 0
	_fade_len = 0
	_dim_to = 0
	if _mm != null:
		_mm.visible_instance_count = 0

func visited_count() -> int:
	return _count - _head

func visible_count() -> int:
	return _mm.visible_instance_count if _mm != null else 0

func has_visited(cx: int, cz: int) -> bool:
	if cx < 0 or cx >= GridUtil.COLS or cz < 0 or cz >= GridUtil.ROWS:
		return false
	return _slot_of[cz * GridUtil.COLS + cx] >= 0

# Test/debug helper: alpha multiplier (0..1) of a painted cell relative to TRAIL_COLOR.a.
# 0.0 for cells not in the stroke (never painted or already fully vanished). Reads the
# local shadow (not the renderer — headless dummy drops instance colors, see _alpha_of).
func cell_alpha(cx: int, cz: int) -> float:
	if not has_visited(cx, cz):
		return 0.0
	return _alpha_of[_slot_of[cz * GridUtil.COLS + cx]]
