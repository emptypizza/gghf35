class_name KitCrashSim
extends RefCounted

# Gangnam Crash!! pure simulation — compatibility port of the Sim half of
# kit-crash.html. No nodes, rendering, or input: fully headless-testable from
# LogicTests.gd. All tunables live in the CFG block below (no magic numbers).
#
# Grammar: click(1) locks launch angle, click(2) locks power, then the launcher
# sends the taxi into ballistic flight. Bounces and internal targets
# (kit/rainbow/wet, rendered as traffic vehicles) shape the final distance.
# Short tap in flight = smash dive, hold = boost.
#
# Coordinates mirror the HTML canvas: +y is down, ground at GROUND_Y, 1 m = PX_PER_M px.

# ── CFG (sim tunables) ─────────────────────────────────────────
const GROUND_Y := 620.0
const PX_PER_M := 15.0
const GRAVITY := 2300.0
const ANGLE_MIN := 12.0            # launch angle gauge range (deg)
const ANGLE_MAX := 78.0
const ANGLE_SPEED := 1.55          # gauge sweeps per second
const POWER_SPEED := 1.25
const V_MIN := 620.0               # launch speed range (px/s)
const V_MAX := 2150.0
const REST := 0.52                 # bounce restitution
const REST_LOW := 140.0            # bounce speed below which we settle
const FRIC_AIR := 0.9996           # per-60Hz-frame multipliers
const FRIC_GROUND := 0.975
const STOP_SPEED := 48.0           # |vx| under this while grounded counts as stopping
const STOP_HOLD := 0.55            # seconds of slow before STOP!!
const SMASH_MAX := 3
const SMASH_VY := 1650.0           # downward kick of a smash dive
const SMASH_BONUS := 1.22          # restitution multiplier on a smash landing
const SMASH_VX := 1.1              # horizontal keep bonus on a smash landing
const BOOST_MAX := 100.0
const BOOST_DRAIN := 42.0          # gauge per second while boosting
const BOOST_AY := -1600.0          # boost acceleration (up / forward)
const BOOST_AX := 380.0
const BOOST_REFILL := 26.0         # gauge refill from a rainbow box
const BOOST_TRAIL_MIN := 0.25      # boosting keeps at least this much rainbow trail
const BOX_FROM := 520.0            # first box spawns after this x
const BOX_GAP_MIN := 300.0
const BOX_GAP_VAR := 520.0
const BOX_HALF := 44.0             # horizontal hit half-width
const BOX_TRIG_H := 66.0           # vertical trigger band above the ground
const BOX_FIELD_M := 1500.0        # boxes generated out to this many meters
const KIT_P := 0.62                # box type cuts: t<KIT_P kit, t<RAINBOW_P rainbow, else wet
const RAINBOW_P := 0.86
const KIT_BOUNCE_MIN := 800.0      # kit box: guaranteed relaunch speed
const KIT_BOUNCE_KEEP := 0.8       # ...or keep this fraction of current |vy|
const KIT_VX := 1.05
const RAINBOW_VX := 1.26
const RAINBOW_TIME := 1.4          # rainbow trail seconds
const WET_VX := 0.42               # wet target: horizontal braking multiplier
const CRASH_TIME := 0.72           # launcher wind-up before taxi release
const BIKE_SPEED := 1400.0         # legacy carrier position speed (compatibility state)
const BIKE_START_BACK := 560.0
const BIKE_HIT_GAP := 40.0
const SIM_CAP := 240.0             # hard cap on flight sim seconds
const LAUNCH_X := 360.0
const HOLD_BOOST := 0.18           # input layer: press held this long = boost, shorter = smash
const SPIN_V_BASE := 6.0           # launch spin = base + power * gain (rad/s)
const SPIN_V_GAIN := 8.0
const SPIN_FRIC := 0.9             # per-60Hz-frame spin damping on ground
const SHAKE_LAUNCH := 10.0
const SHAKE_MAX := 10.0
const SHAKE_DIV := 120.0           # bounce shake = |vy| / SHAKE_DIV
const SHAKE_DECAY := 30.0          # shake units per second
const POPS_MAX := 24
const DEFAULT_SEED := 42

# ── state ──────────────────────────────────────────────────────
var phase := "angle"               # angle | power | crash | fly | stopped
var t := 0.0                       # wall-clock time since run start
var sim_t := 0.0                   # time spent in fly phase (SIM_CAP guard)
var gauge := 0.0
var gauge_dir := 1.0
var angle := 0.0                   # locked launch angle (deg)
var power := 0.0                   # locked power 0..1
var px := LAUNCH_X
var py := GROUND_Y
var vx := 0.0
var vy := 0.0
var spin := 0.0
var spin_v := 0.0
var grounded := true
var smash := SMASH_MAX
var boost := BOOST_MAX
var boosting := false
var smash_pending := false         # smash dive armed: next landing gets the bonus
var dist := 0.0                    # best distance reached this run (m)
var best := 0.0                    # session best carried in from outside (m)
var boxes: Array = []              # [{x, type: kit|rainbow|wet, hit}]
var pops: Array = []               # [{x, y, text, style, t}] render hints (k|r|g)
var crash_t := 0.0
var bike_x := LAUNCH_X - BIKE_START_BACK
var stop_t := 0.0
var stopped_t := 0.0
var rainbow := 0.0                 # rainbow trail seconds remaining
var shake := 0.0
var result: Dictionary = {}        # {dist, best, new_best} once stopped
var new_best := false
var events: PackedStringArray = [] # headless verification log

# Deterministic 32-bit LCG matching the JS prototype:
# s = (Math.imul(s, 1103515245) + 12345) >>> 0; value = s / 2^32.
class Lcg:
	var s: int
	func _init(seed_v: int) -> void:
		s = seed_v & 0xFFFFFFFF
		if s == 0:
			s = 1
	func nextf() -> float:
		s = (s * 1103515245 + 12345) & 0xFFFFFFFF
		return float(s) / 4294967296.0

func _init(seed_v: int = DEFAULT_SEED, best_in: float = 0.0) -> void:
	boxes = gen_boxes(seed_v if seed_v != 0 else DEFAULT_SEED)
	best = best_in

static func gen_boxes(seed_v: int) -> Array:
	var r := Lcg.new(seed_v)
	var arr: Array = []
	var x := BOX_FROM
	while x < PX_PER_M * BOX_FIELD_M:
		x += BOX_GAP_MIN + r.nextf() * BOX_GAP_VAR
		var tv := r.nextf()
		var box_type := "kit" if tv < KIT_P else ("rainbow" if tv < RAINBOW_P else "wet")
		arr.append({"x": x, "type": box_type, "hit": false})
	return arr

func _add_pop(x: float, y: float, text: String, style: String) -> void:
	pops.append({"x": x, "y": y, "text": text, "style": style, "t": 0.0})
	if pops.size() > POPS_MAX:
		pops.pop_front()

# ── inputs ─────────────────────────────────────────────────────
func lock_angle() -> void:
	if phase != "angle":
		return
	angle = ANGLE_MIN + gauge * (ANGLE_MAX - ANGLE_MIN)
	gauge = 0.0
	gauge_dir = 1.0
	phase = "power"
	events.append("angle:%.1f" % angle)

func lock_power() -> void:
	if phase != "power":
		return
	power = gauge
	phase = "crash"
	crash_t = 0.0
	events.append("power:%.2f" % power)

func do_smash() -> bool:
	if phase != "fly" or grounded or smash <= 0:
		return false
	smash -= 1
	vy = maxf(vy, 0.0) + SMASH_VY
	smash_pending = true
	_add_pop(px, py - 90.0, "급강하!", "r")
	events.append("smash")
	return true

func set_boost(on: bool) -> void:
	boosting = on

# ── box effects ────────────────────────────────────────────────
func _apply_box(b: Dictionary) -> void:
	b["hit"] = true
	match String(b["type"]):
		"kit":
			vy = -maxf(absf(vy) * KIT_BOUNCE_KEEP, KIT_BOUNCE_MIN)
			vx *= KIT_VX
			grounded = false
			smash = mini(SMASH_MAX, smash + 1)
			_add_pop(float(b["x"]), GROUND_Y - 80.0, "개봉!", "k")
		"rainbow":
			vx *= RAINBOW_VX
			rainbow = RAINBOW_TIME
			boost = minf(BOOST_MAX, boost + BOOST_REFILL)
			_add_pop(float(b["x"]), GROUND_Y - 80.0, "상자 개봉 속도 증가", "k")
		_:
			vx *= WET_VX
			_add_pop(float(b["x"]), GROUND_Y - 80.0, "아 잠깐만…", "g")
	events.append("box:" + String(b["type"]))

# ── main step ──────────────────────────────────────────────────
func step(dt: float) -> void:
	t += dt
	if phase == "angle" or phase == "power":
		var sp := ANGLE_SPEED if phase == "angle" else POWER_SPEED
		gauge += gauge_dir * sp * dt
		if gauge > 1.0:
			gauge = 1.0
			gauge_dir = -1.0
		if gauge < 0.0:
			gauge = 0.0
			gauge_dir = 1.0
		return
	if phase == "crash":
		crash_t += dt
		bike_x += BIKE_SPEED * dt
		if bike_x >= px - BIKE_HIT_GAP and crash_t < CRASH_TIME:
			bike_x = px - BIKE_HIT_GAP
		if crash_t >= CRASH_TIME:
			var v := V_MIN + power * (V_MAX - V_MIN)
			var a := deg_to_rad(angle)
			vx = cos(a) * v
			vy = -sin(a) * v
			grounded = false
			phase = "fly"
			shake = SHAKE_LAUNCH
			spin_v = SPIN_V_BASE + power * SPIN_V_GAIN
			events.append("launch")
		return
	if phase != "fly":
		if phase == "stopped":
			stopped_t += dt
		return

	sim_t += dt
	if boosting and boost > 0.0 and not grounded:
		vy += BOOST_AY * dt
		vx += BOOST_AX * dt
		boost = maxf(0.0, boost - BOOST_DRAIN * dt)
		rainbow = maxf(rainbow, BOOST_TRAIL_MIN)
	vy += GRAVITY * dt
	px += vx * dt
	py += vy * dt
	spin += spin_v * dt
	vx *= pow(FRIC_AIR, dt * 60.0)

	if py >= GROUND_Y:
		py = GROUND_Y
		if vy > 0.0:
			var r := REST * (SMASH_BONUS if smash_pending else 1.0)
			if smash_pending:
				vx *= SMASH_VX
				smash_pending = false
				_add_pop(px, py - 120.0, "나이스", "k")
			var nvy := -vy * r
			if absf(nvy) < REST_LOW:
				vy = 0.0
				grounded = true
			else:
				vy = nvy
				grounded = false
				shake = minf(SHAKE_MAX, absf(nvy) / SHAKE_DIV)
				events.append("bounce")
	if grounded:
		vy = 0.0
		py = GROUND_Y
		vx *= pow(FRIC_GROUND, dt * 60.0)
		spin_v *= pow(SPIN_FRIC, dt * 60.0)

	for b in boxes:
		if bool(b["hit"]) or absf(px - float(b["x"])) > BOX_HALF:
			continue
		if py > GROUND_Y - BOX_TRIG_H:
			_apply_box(b)

	rainbow = maxf(0.0, rainbow - dt)
	shake = maxf(0.0, shake - SHAKE_DECAY * dt)
	dist = maxf(dist, (px - LAUNCH_X) / PX_PER_M)

	var slow := absf(vx) < STOP_SPEED and grounded
	stop_t = stop_t + dt if slow else 0.0
	if stop_t >= STOP_HOLD or sim_t > SIM_CAP:
		phase = "stopped"
		new_best = dist > best
		if new_best:
			best = dist
		result = {"dist": dist, "best": best, "new_best": new_best}
		events.append("stop:%.2f" % dist)
