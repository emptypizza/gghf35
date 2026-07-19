extends SceneTree

# playtest_bot.gd — automated proxy playtest driver ("bot round" for design.md §7).
# Boots the REAL Main.tscn per run, selects a stage via StageState, and drives the
# hero through the PUBLIC gesture pipeline only (Input.parse_input_event touch
# events -> Hud -> Player.apply_gesture). No teleports, no direct state pokes.
#
# Usage (headless, fixed timestep so frames == game-time/60 regardless of wall speed):
#   /opt/homebrew/bin/godot --headless --fixed-fps 60 --path Game \
#     --script res://scripts/tools/playtest_bot.gd
# Env overrides:
#   NORDIC_PT_STAGES="1,2,5,10"  (1-based stage numbers)
#   NORDIC_PT_RUNS=5             (runs per stage)
#   NORDIC_PT_TIMEOUT=3600       (frames per run before the run counts as STALL)
#
# Bot policy (simple, honest, deterministic-ish):
#   - enable semi-auto move, swipe up to cruise;
#   - when braked/stalled for more than a beat (~0.6s), swipe up again;
#   - after 2 fruitless ups since the last actual move, jink left/right
#     (parity hashed from stage/run/jink count), then go back to trying up.
# Known limits (state them wherever results are quoted): no combat micro, no
# escort/card summons, no log timing — it dunks into open water the way a novice
# does. Results are a floor/proxy, NOT a substitute for a human round.
#
# Output: one machine-readable "[playtest] ..." line per run and one
# "[playtest-agg] ..." line per stage. SaveManager data is snapshotted at session
# start and restored+committed at the end (win paths commit stage-clear/best/coins).
#
# --script caveat (see screenshot_automove.gd): never reference autoload names or
# autoload-dependent class_names at parse time — the entry script compiles before
# autoloads register. Autoloads are fetched via /root/<Name> at runtime and the
# Player/GameManager/Grail are duck-typed. GameConfig (pure statics) is safe.

const SETTLE_FRAMES := 60          # let the intro/scene settle before the first swipe
const BEAT_FRAMES := 36            # "a beat" = 0.6s of no movement before acting again
const END_GRACE_FRAMES := 115      # > DEFEAT_HOLD(1.1s) so the deferred result timer
                                   # fires while GameManager is still alive (no freed-lambda spam)
const BOOT_TIMEOUT_FRAMES := 600
const DEFAULT_TIMEOUT := 3600      # 60s game time; a surviving grail wins at ~44s
const DEFAULT_RUNS := 5
const DEFAULT_STAGES := "1,2,5,10"

# Proven headless input coordinates (LogicTests._e2e_swipe_forward): mid-screen on a
# 1080x1920 canvas, below the top bar, above the hero cards. 200px >= HUD_DRAG_STEP.
const TOUCH_ORIGIN := Vector2(540, 1400)
const SWIPE_PX := 200.0

enum Phase { INIT, BOOT, SETTLE, DRIVE, ENDED, DONE }

var _phase := Phase.INIT
var _stages: Array[int] = []
var _runs_per_stage := DEFAULT_RUNS
var _timeout_frames := DEFAULT_TIMEOUT
var _stage_i := 0
var _run_i := 0

var _old_scene: Node = null
var _player: Node = null
var _phase_frame := 0       # frames spent in the current phase
var _run_frames := 0        # frames since DRIVE began (recorded as duration)
var _prev_cz := 0
var _max_cz := 0
var _last_move_frame := 0
var _last_gesture_frame := -1000
var _ups_since_move := 0
var _ups_total := 0
var _jinks_total := 0

var _results: Array = []    # one Dictionary per finished run
var _save_backup: Dictionary = {}
var _t0_msec := 0

func _initialize() -> void:
	_t0_msec = Time.get_ticks_msec()
	_runs_per_stage = _env_int("NORDIC_PT_RUNS", DEFAULT_RUNS)
	_timeout_frames = _env_int("NORDIC_PT_TIMEOUT", DEFAULT_TIMEOUT)
	var stages_env := OS.get_environment("NORDIC_PT_STAGES")
	if stages_env.is_empty():
		stages_env = DEFAULT_STAGES
	for tok in stages_env.split(",", false):
		var t := String(tok).strip_edges()
		if t.is_valid_int():
			_stages.append(int(t))
	if _stages.is_empty():
		_stages.append(1)

static func _env_int(env_name: String, def: int) -> int:
	var v := OS.get_environment(env_name)
	return int(v) if v.is_valid_int() else def

func _process(_delta: float) -> bool:
	_phase_frame += 1
	match _phase:
		Phase.INIT:
			_do_init()
		Phase.BOOT:
			_do_boot()
		Phase.SETTLE:
			_do_settle()
		Phase.DRIVE:
			_do_drive()
		Phase.ENDED:
			_do_ended()
		Phase.DONE:
			return true
	return _phase == Phase.DONE

# ── session setup (first frames: autoloads are in the tree by now) ────────────

func _do_init() -> void:
	var ss := get_root().get_node_or_null("StageState")
	var sm := get_root().get_node_or_null("SaveManager")
	if ss == null or sm == null:
		if _phase_frame > BOOT_TIMEOUT_FRAMES:
			push_error("[playtest] autoloads never appeared; aborting")
			_phase = Phase.DONE
		return
	# Snapshot the real save (win paths commit stage-clear/best/coins) — restored at the end.
	var d: Dictionary = sm.get("_data")
	_save_backup = d.duplicate(true)
	# Keep logs clean (house test pattern); gameplay is unaffected.
	var am := get_root().get_node_or_null("AudioManager")
	if am != null:
		am.set("_muted", true)
	print("[playtest] session start stages=%s runs=%d timeout=%d source=%s" % [
		str(_stages), _runs_per_stage, _timeout_frames, String(ss.call("source_label"))])
	_launch_run()

# ── per-run lifecycle ─────────────────────────────────────────────────────────

func _launch_run() -> void:
	var ss := get_root().get_node_or_null("StageState")
	ss.call("select", _stages[_stage_i] - 1)  # 1-based stage number -> StageState index
	_old_scene = current_scene
	_player = null
	change_scene_to_file("res://Main.tscn")
	_phase = Phase.BOOT
	_phase_frame = 0

func _do_boot() -> void:
	if _phase_frame > BOOT_TIMEOUT_FRAMES:
		push_error("[playtest] Main.tscn never booted; aborting")
		_finish_session()
		return
	if current_scene == null or current_scene == _old_scene:
		return
	# Duck-typed player lookup (is_auto_moving is unique to Player) — no class_name refs.
	_player = _find_player(current_scene)
	if _player == null:
		return
	_phase = Phase.SETTLE
	_phase_frame = 0

func _do_settle() -> void:
	if _phase_frame < SETTLE_FRAMES:
		return
	# GameManager._ready restored auto-move from the save at boot; force it ON here,
	# after boot and before the first swipe (same dance as screenshot_automove.gd).
	GameConfig.auto_move_enabled = true
	_run_frames = 0
	_prev_cz = int(_player.get("cz"))
	_max_cz = _prev_cz
	_last_move_frame = 0
	_last_gesture_frame = -1000
	_ups_since_move = 0
	_ups_total = 0
	_jinks_total = 0
	_swipe(Vector2(0, -SWIPE_PX))  # screen up = forward
	_ups_total += 1
	_phase = Phase.DRIVE
	_phase_frame = 0

func _do_drive() -> void:
	var gm := current_scene
	if gm == null or not is_instance_valid(_player):
		return
	_run_frames += 1
	var cz := int(_player.get("cz"))
	if cz != _prev_cz:
		_prev_cz = cz
		_max_cz = maxi(_max_cz, cz)
		_last_move_frame = _run_frames
		_ups_since_move = 0
	var state := int(gm.get("_state"))  # GameManager.State: 0 PLAYING / 1 WIN / 2 LOSE
	if state != 0:
		_record(gm, "WIN" if state == 1 else "LOSE")
		_phase = Phase.ENDED
		_phase_frame = 0
		return
	if _run_frames >= _timeout_frames:
		_record(gm, "STALL")
		_phase = Phase.ENDED
		_phase_frame = END_GRACE_FRAMES  # no pending result timer — skip the grace wait
		return
	# ── bot policy ──
	var moving: bool = bool(_player.call("is_auto_moving")) or bool(_player.call("is_hopping"))
	if moving:
		return
	if _run_frames - _last_move_frame <= BEAT_FRAMES:
		return
	if _run_frames - _last_gesture_frame <= BEAT_FRAMES:
		return
	if _ups_since_move >= 2:
		# Up keeps getting refused (swim lock / edge / wall): jink sideways once.
		var parity := (_stages[_stage_i] * 31 + _run_i * 17 + _jinks_total) % 2
		_swipe(Vector2(-SWIPE_PX if parity == 0 else SWIPE_PX, 0))
		_jinks_total += 1
		_ups_since_move = 0
	else:
		_swipe(Vector2(0, -SWIPE_PX))
		_ups_total += 1
		_ups_since_move += 1
	_last_gesture_frame = _run_frames

func _do_ended() -> void:
	# Wait out the deferred result timer (VICTORY_HOLD 0.9s / DEFEAT_HOLD 1.1s) so its
	# lambda fires on a live GameManager before we free the scene.
	if _phase_frame < END_GRACE_FRAMES:
		return
	_run_i += 1
	if _run_i >= _runs_per_stage:
		_run_i = 0
		_stage_i += 1
	if _stage_i >= _stages.size():
		_finish_session()
	else:
		_launch_run()

# ── recording / aggregation ───────────────────────────────────────────────────

func _record(gm: Node, outcome: String) -> void:
	var grail: Object = gm.get("_grail")
	var rows := -1
	var hp := -1.0
	if grail != null and is_instance_valid(grail):
		rows = int(grail.call("get_cz"))
		hp = float(grail.get("hp"))
	var cause := "-"
	if outcome == "LOSE":
		var c := int(gm.get("_last_damage_cause"))  # DamageCause: 1 ENEMY_HIT / 2 DROWN_DRAIN
		cause = "ENEMY_HIT" if c == 1 else ("DROWN_DRAIN" if c == 2 else "NONE")
	var ss := get_root().get_node_or_null("StageState")
	var stage_no: int = _stages[_stage_i]
	var r := {
		"stage": stage_no,
		"name": String(ss.call("stage_name", stage_no - 1)) if ss != null else "?",
		"run": _run_i + 1,
		"outcome": outcome,
		"cause": cause,
		"rows": rows,
		"hero_max": _max_cz,
		"hp": maxf(hp, 0.0),
		"frames": _run_frames,
		"coins": int(gm.get("_coins")),
		"ups": _ups_total,
		"jinks": _jinks_total,
	}
	_results.append(r)
	print("[playtest] stage=%d name=%s run=%d outcome=%s cause=%s rows=%d hero_max=%d hp=%.1f frames=%d sec=%.1f coins=%d ups=%d jinks=%d" % [
		r["stage"], r["name"], r["run"], r["outcome"], r["cause"], r["rows"],
		r["hero_max"], r["hp"], r["frames"], r["frames"] / 60.0, r["coins"],
		r["ups"], r["jinks"]])

func _finish_session() -> void:
	for stage_no in _stages:
		var runs: Array = _results.filter(func(r): return int(r["stage"]) == stage_no)
		if runs.is_empty():
			continue
		var wins := 0
		var rows_sum := 0.0
		var hp_sum := 0.0
		var frames_sum := 0.0
		var coins_sum := 0.0
		var hero_sum := 0.0
		var causes := {"ENEMY_HIT": 0, "DROWN_DRAIN": 0, "NONE": 0}
		for r in runs:
			if String(r["outcome"]) == "WIN":
				wins += 1
			rows_sum += float(r["rows"])
			hp_sum += float(r["hp"])
			frames_sum += float(r["frames"])
			coins_sum += float(r["coins"])
			hero_sum += float(r["hero_max"])
			if causes.has(r["cause"]):
				causes[r["cause"]] = int(causes[r["cause"]]) + 1
		var n := float(runs.size())
		print("[playtest-agg] stage=%d name=%s wins=%d/%d avg_rows=%.1f avg_hp=%.1f avg_sec=%.1f avg_coins=%.1f avg_hero_max=%.1f causes=ENEMY_HIT:%d,DROWN_DRAIN:%d" % [
			stage_no, String(runs[0]["name"]), wins, runs.size(), rows_sum / n,
			hp_sum / n, frames_sum / n / 60.0, coins_sum / n, hero_sum / n,
			int(causes["ENEMY_HIT"]), int(causes["DROWN_DRAIN"])])
	# Restore the operator's real save exactly as it was, then persist the restore.
	var sm := get_root().get_node_or_null("SaveManager")
	if sm != null and not _save_backup.is_empty():
		var d: Dictionary = sm.get("_data")
		d.clear()
		d.merge(_save_backup.duplicate(true))
		sm.call("commit")
	print("[playtest-done] runs=%d wall_sec=%.1f" % [
		_results.size(), (Time.get_ticks_msec() - _t0_msec) / 1000.0])
	_phase = Phase.DONE

# ── input injection (public pipeline only) ────────────────────────────────────

# Press -> one long drag (>= HUD_DRAG_STEP so Hud resolves it mid-drag as a non-tap
# swipe) -> release. Mirrors LogicTests._e2e_swipe_forward, generalized to any delta.
func _swipe(delta: Vector2) -> void:
	var press := InputEventScreenTouch.new()
	press.pressed = true
	press.index = 0
	press.position = TOUCH_ORIGIN
	Input.parse_input_event(press)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = TOUCH_ORIGIN + delta
	Input.parse_input_event(drag)
	var rel := InputEventScreenTouch.new()
	rel.pressed = false
	rel.index = 0
	rel.position = TOUCH_ORIGIN + delta
	Input.parse_input_event(rel)

func _find_player(n: Node) -> Node:
	if n.has_method("is_auto_moving"):
		return n
	for c in n.get_children():
		var r := _find_player(c)
		if r != null:
			return r
	return null
