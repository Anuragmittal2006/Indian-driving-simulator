extends Node3D
# Pedestrians on the market road.
#  Phase 1D: walking people (singles, pairs, groups of 3-4 that take >= 25% of a lane).
#  Phase 1E: ~1 in 10 (probability) suddenly crosses in front of the approaching player car, timed so that
#            braking in time is just enough (a few feet to spare) and NOT braking = accident. Hits are shown.
# Spec: TRAFFIC_BEHAVIOR.md. Everything is drawn with 4 MultiMeshes (cheap).

signal accident
signal avoided

const MAX_PERSONS := 190
const WIN := 230.0            # people exist within +-WIN metres (along the road) of the player
const FREE_RESERVE := 12
const CROSS_CHANCE := 0.05           # share of walking groups that will try to cross at all
const RISKY_SHARE := 0.15            # of those, the ones that step out late (the old near-miss behaviour)
const REACT_T := 0.7          # reaction time the player is "given"
const BRAKE_DECEL := 9.0
const SAFE_MARGIN := 2.5      # metres (~8 ft) left if the player brakes right after the reaction time

var world = null
var car = null
var traffic = null
var auto_spawn := true
var hits := 0
var avoided_count := 0

var _d := Vector3(-1, 0, 0)       # market road direction (outward)
var _right := Vector3(0, 0, -1)
var _s_min := 24.0
var _s_max := 1100.0
var _rng := RandomNumberGenerator.new()
var _persons: Array = []
var _free: Array = []
var _ents: Array = []
var _populated := false
var _clock := 0.0
var _frame := 0
var _last_hit_time := -10.0
var _mm_torso: MultiMesh
var _mm_head: MultiMesh
var _mm_leg: MultiMesh
var _mm_arm: MultiMesh


func _ready() -> void:
	_rng.randomize()
	var a: Dictionary = world._arm("west")
	_d = a["dir"]
	_right = Vector3(-_d.z, 0.0, _d.x)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	_mm_torso = _make_mm(MAX_PERSONS, mat)
	_mm_head = _make_mm(MAX_PERSONS, mat)
	_mm_leg = _make_mm(MAX_PERSONS * 2, mat)
	_mm_arm = _make_mm(MAX_PERSONS * 2, mat)
	for i in MAX_PERSONS:
		_persons.append({"used": false, "shown": true})
		_free.append(MAX_PERSONS - 1 - i)
		_hide(i)


func _make_mm(count: int, mat: Material) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	bm.material = mat
	mm.mesh = bm
	mm.instance_count = count
	mm.custom_aabb = AABB(Vector3(-3000, -5, -3000), Vector3(6000, 60, 6000))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	return mm


func _hide(i: int) -> void:
	var z := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -100, 0))
	_mm_torso.set_instance_transform(i, z)
	_mm_head.set_instance_transform(i, z)
	_mm_leg.set_instance_transform(i * 2, z)
	_mm_leg.set_instance_transform(i * 2 + 1, z)
	_mm_arm.set_instance_transform(i * 2, z)
	_mm_arm.set_instance_transform(i * 2 + 1, z)


# ---------- population ----------

func _clear_all() -> void:
	for e in _ents:
		for pi in e["members"]:
			_release(pi)
	_ents.clear()
	for i in MAX_PERSONS:
		if _persons[i]["used"]:
			_release(i)


func _release(pi: int) -> void:
	var p: Dictionary = _persons[pi]
	if p["used"]:
		p["used"] = false
		_free.append(pi)


func _populate(ps: float) -> void:
	_clear_all()
	var tries := 0
	while _free.size() > FREE_RESERVE and tries < 300:
		tries += 1
		var s := ps + _rng.randf_range(-WIN, WIN)
		if s < _s_min or s > _s_max or absf(s - ps) < 25.0:
			continue
		_spawn_entity(s)
	_populated = true


func _spawn_entity(s: float, force_cross := false, t_force := NAN, n_force := 0) -> Dictionary:
	var r := _rng.randf()
	var n := 1
	if r > 0.40:
		n = 2
	if r > 0.68:
		n = 3 + (_rng.randi() % 2)
	if n_force > 0:
		n = n_force
	if _free.size() < n:
		return {}
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	# most people hug the road edge in single file (~10-15% of a lane); ~20% of singles/pairs walk inside the lane
	var t := side * _rng.randf_range(3.15, 3.3)
	if n >= 2:
		t = side * _rng.randf_range(3.25, 3.35)
	if n <= 2 and _rng.randf() < 0.2:
		t = side * _rng.randf_range(1.9, 2.5)
	if not is_nan(t_force):
		t = t_force
	var e := {
		"s": s, "t": t, "dir": 1.0 if _rng.randf() < 0.5 else -1.0, "speed": _rng.randf_range(1.0, 1.5),
		"members": [], "crosser": force_cross or _rng.randf() < CROSS_CHANCE, "state": "walk",
		"armed": false, "w": 1.4, "t_dest": 0.0, "cross_dir": 0.0, "trigger_v": 0.0, "hit": false, "frozen": 0.0,
		"react": 0, "react_delay": 0.0, "react_target": 0.0, "look": 0.0,
		"risky": force_cross or _rng.randf() < RISKY_SHARE, "cross_cd": _rng.randf_range(1.0, 6.0), "wait_t": 0.0, "check_t": 0.0,
		"danger_t": 0.0, "t_start": 0.0, "waiting": false, "retreat": false,
	}
	for k in n:
		var pi: int = _free.pop_back()
		var p: Dictionary = _persons[pi]
		p["used"] = true
		p["shown"] = true
		p["ent"] = e
		p["h"] = _rng.randf_range(1.55, 1.82)
		p["phase"] = _rng.randf() * TAU
		# groups walk two abreast (staggered): about 25% of a lane, not a single file
		var col := k % 2
		var row := k / 2
		var rows := (n + 1) / 2
		p["ofs_s"] = (float(row) - (rows - 1) * 0.5) * 0.95 + float(col) * 0.35 + _rng.randf_range(-0.1, 0.1)
		p["ofs_t"] = -side * 0.45 * float(col) + _rng.randf_range(-0.05, 0.05)
		p["cur_s"] = p["ofs_s"]
		p["cur_t"] = p["ofs_t"]
		p["tgt_s"] = p["cur_s"]
		p["tgt_t"] = p["cur_t"]
		p["state"] = 0
		p["pos"] = Vector3.ZERO
		p["yaw"] = 0.0
		p["moving"] = 1.0
		p["tilt"] = 0.0
		p["vel"] = Vector3.ZERO
		p["life"] = 0.0
		var skin: Color = world.SKIN[_rng.randi() % world.SKIN.size()]
		var shirt: Color = world.SHIRTS[_rng.randi() % world.SHIRTS.size()]
		var pants: Color = world.PANTS[_rng.randi() % world.PANTS.size()]
		_mm_torso.set_instance_color(pi, shirt)
		_mm_head.set_instance_color(pi, skin)
		_mm_leg.set_instance_color(pi * 2, pants)
		_mm_leg.set_instance_color(pi * 2 + 1, pants)
		_mm_arm.set_instance_color(pi * 2, shirt)
		_mm_arm.set_instance_color(pi * 2 + 1, shirt)
		e["members"].append(pi)
	_ents.append(e)
	return e


# ---------- horn: people in the car's way step aside, lazily and arrogantly ----------

func on_horn() -> void:
	if car == null or not _populated:
		return
	var inv: Transform3D = car.transform.affine_inverse()
	var ct: float = car.position.dot(_right)
	for e in _ents:
		if e["state"] != "walk" or e["hit"] or int(e["react"]) != 0:
			continue
		var wp: Vector3 = _d * float(e["s"]) + _right * float(e["t"])
		var lp: Vector3 = inv * wp
		if lp.z > -1.5 or lp.z < -45.0 or absf(lp.x) > 3.4:
			continue
		var side := signf(float(e["t"]))
		if side == 0.0:
			side = 1.0
		if (float(e["t"]) - ct) * side <= 0.0:
			continue          # never walk across the car's path
		e["react"] = 1
		e["react_delay"] = _rng.randf_range(0.35, 1.0)
		e["react_target"] = side * _rng.randf_range(3.15, 3.3)


# ---------- test helpers ----------

func debug_reset_and_spawn_crosser(s: float, t: float) -> Dictionary:
	_clear_all()
	_populated = true
	auto_spawn = false
	hits = 0
	avoided_count = 0
	return _spawn_entity(s, true, t, 1)


# ---------- simulation ----------

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_tick(dt)
	_render()


func _tick(dt: float) -> void:
	_clock += dt
	if car == null:
		return
	var cp: Vector3 = car.position
	var cs := cp.dot(_d)
	var ct := cp.dot(_right)
	var near := cs > _s_min - 260.0 and cs < _s_max + 260.0 and absf(ct) < 150.0
	if not near:
		if _populated:
			_clear_all()
			_populated = false
		return
	if not _populated:
		_populate(clampf(cs, _s_min, _s_max))
	var fwd: Vector3 = -car.transform.basis.z
	var vs: float = fwd.dot(_d) * car.speed
	var vsa := absf(vs)

	for e in _ents:
		_update_entity(e, dt, cs, ct, vs, vsa)
	_update_persons(dt, cp)

	# recycle entities that left the window (or lost all members)
	var keep: Array = []
	for e in _ents:
		var alive := 0
		for pi in e["members"]:
			if _persons[pi]["used"]:
				alive += 1
		var es: float = e["s"]
		var out := absf(es - cs) > WIN + 40.0 or es < _s_min - 5.0 or es > _s_max + 5.0
		if alive == 0:
			continue
		if out and e["state"] == "walk" and not e["hit"]:
			for pi in e["members"]:
				if _persons[pi]["state"] == 0:
					_release(pi)
			continue
		keep.append(e)
	_ents = keep

	if auto_spawn:
		var tries := 0
		while _free.size() > FREE_RESERVE and tries < 2:
			tries += 1
			var ahead := 1.0 if vs >= 0.0 else -1.0
			if vsa < 1.0 and _rng.randf() < 0.5:
				ahead = -ahead
			var sgn := ahead if _rng.randf() < 0.7 else -ahead
			var s := cs + sgn * _rng.randf_range(WIN - 60.0, WIN)
			if s < _s_min or s > _s_max:
				continue
			_spawn_entity(s)


func _update_entity(e: Dictionary, dt: float, cs: float, ct: float, vs: float, vsa: float) -> void:
	if float(e["frozen"]) > 0.0:
		e["frozen"] = float(e["frozen"]) - dt
		return
	if e["state"] == "walk":
		var spd_mul := 1.0
		if int(e["react"]) == 1:            # honked at: wait a moment (arrogantly), then drift to the edge
			spd_mul = 0.35
			e["react_delay"] = float(e["react_delay"]) - dt
			if float(e["react_delay"]) <= 0.0:
				e["react"] = 2
				e["look"] = 1.8
		elif int(e["react"]) == 2:
			spd_mul = 0.35
			e["t"] = move_toward(float(e["t"]), float(e["react_target"]), 0.9 * dt)
			if absf(float(e["t"]) - float(e["react_target"])) < 0.01:
				e["react"] = 3
		if bool(e["waiting"]):
			spd_mul = 0.12                      # standing at the kerb, looking at the traffic
		e["s"] = float(e["s"]) + float(e["dir"]) * float(e["speed"]) * spd_mul * dt
		if e["crosser"] and not e["risky"]:
			_careful_cross(e, dt)
		elif e["crosser"]:
			var ds: float = float(e["s"]) - cs
			if vsa > 1.5 and ds * vs > 0.0 and absf(ds) < 140.0:
				var dist_lat := absf(float(e["t"]) - ct)
				if dist_lat >= 0.8:
					var d_target := vsa * REACT_T + vsa * vsa / (2.0 * BRAKE_DECEL) + SAFE_MARGIN
					if absf(ds) > d_target + 6.0:
						e["armed"] = true
					elif e["armed"] and absf(ds) <= d_target:
						var tt := d_target / vsa
						var side := signf(float(e["t"]))
						e["w"] = clampf(dist_lat / tt, 0.5, 2.4)
						e["cross_dir"] = -side
						e["t_dest"] = -side * _rng.randf_range(3.0, 3.4)
						e["state"] = "cross"
						e["t_start"] = e["t"] if false else float(e["t"])
						e["trigger_v"] = vsa
	else:
		var cd: float = e["cross_dir"]
		e["t"] = float(e["t"]) + cd * float(e["w"]) * dt
		e["s"] = float(e["s"]) + float(e["dir"]) * 0.15 * dt
		if not e["risky"] and _clock >= float(e["danger_t"]):
			e["danger_t"] = _clock + 0.15
			if not bool(e["retreat"]) and _cross_threat(e, float(e["t"]), float(e["t_dest"]), float(e["w"]), 0.4) != 0:
				var total := absf(float(e["t_dest"]) - float(e["t_start"]))
				var prog := absf(float(e["t"]) - float(e["t_start"])) / maxf(total, 0.1)
				if prog < 0.5:
					# the vehicle is coming too fast: run back to the side we came from
					e["cross_dir"] = -float(e["cross_dir"])
					e["t_dest"] = e["t_start"]
					e["w"] = maxf(float(e["w"]), 2.0)
					e["retreat"] = true
				else:
					e["w"] = maxf(float(e["w"]), 2.3)        # more than half way: hurry up
		var done: bool = (cd > 0.0 and float(e["t"]) >= float(e["t_dest"])) or (cd < 0.0 and float(e["t"]) <= float(e["t_dest"]))
		if done and bool(e["retreat"]):
			e["state"] = "walk"
			e["retreat"] = false
			e["t"] = e["t_dest"]
			e["cross_cd"] = _rng.randf_range(6.0, 12.0)      # try again later
			e["waiting"] = false
			e["wait_t"] = 0.0
		elif done:
			e["state"] = "walk"
			e["crosser"] = false
			e["t"] = e["t_dest"]
			e["speed"] = _rng.randf_range(1.0, 1.4)
			if not e["hit"] and float(e["trigger_v"]) > 3.0:
				avoided_count += 1
				avoided.emit()


# A careful pedestrian waits at the kerb until the road is really free for the whole crossing, then crosses at walking pace.
func _careful_cross(e: Dictionary, dt: float) -> void:
	e["cross_cd"] = float(e["cross_cd"]) - dt
	if float(e["cross_cd"]) > 0.0:
		return
	e["waiting"] = true
	e["wait_t"] = float(e["wait_t"]) + dt
	e["check_t"] = float(e["check_t"]) - dt
	if float(e["check_t"]) > 0.0:
		return
	e["check_t"] = 0.25
	var side := signf(float(e["t"]))
	if side == 0.0:
		side = 1.0
	var t_dest := -side * _rng.randf_range(3.0, 3.3)
	var w := _rng.randf_range(1.25, 1.7)
	if _cross_threat(e, float(e["t"]), t_dest, w, 1.2) == 0:
		e["state"] = "cross"
		e["w"] = w
		e["cross_dir"] = -side
		e["t_dest"] = t_dest
		e["t_start"] = float(e["t"])
		e["trigger_v"] = 0.0
		e["waiting"] = false
		e["wait_t"] = 0.0
	elif float(e["wait_t"]) > 14.0:
		e["crosser"] = false                 # gave up waiting
		e["waiting"] = false


# 1 if a vehicle (the player or any traffic on this road) would still be in the pedestrian's way while he crosses from t_from to t_to
func _cross_threat(e: Dictionary, t_from: float, t_to: float, w: float, margin: float) -> int:
	var s_p: float = e["s"]
	var cdir := signf(t_to - t_from)
	var path_lo := minf(t_from, t_to) - 0.2
	var path_hi := maxf(t_from, t_to) + 0.2
	var cands: Array = []
	var pf: Vector3 = -car.transform.basis.z
	cands.append([car.position.dot(_d), car.position.dot(_right), pf.dot(_d) * car.speed, 4.0, 1.75])
	if traffic != null:
		for o in traffic._veh:
			if o["used"] and o["arm"] == "west":
				cands.append([float(o["s"]), float(o["t"]), float(o["v"]) * float(o["dir"]), float(o["len"]), float(o["wid"])])
	for c in cands:
		var rel: float = s_p - float(c[0])
		if absf(rel) > 90.0:
			continue
		var half: float = float(c[3]) * 0.5 + 0.5
		var lo: float = float(c[1]) - (float(c[4]) * 0.5 + 0.35)
		var hi: float = float(c[1]) + (float(c[4]) * 0.5 + 0.35)
		if hi < path_lo or lo > path_hi:
			continue
		var enter := 0.0
		var leave := -1.0
		if cdir > 0.0:
			if t_from >= hi:
				continue
			enter = maxf(0.0, (lo - t_from) / w)
			leave = (hi - t_from) / w
		else:
			if t_from <= lo:
				continue
			enter = maxf(0.0, (t_from - hi) / w)
			leave = (t_from - lo) / w
		var vel: float = float(c[2])
		if absf(rel) < half + 3.0 and enter < 1.0:
			return 1                          # a vehicle right beside / in front of the kerb: do not step out
		if absf(vel) < 0.4:
			if absf(rel) < half + 0.5:
				return 1                      # a stopped vehicle in the way
			continue
		if rel * vel > 0.0:                   # the pedestrian is in front of the vehicle
			var tau1 := (absf(rel) - half) / absf(vel)
			var tau2 := (absf(rel) + half) / absf(vel)
			if tau1 - margin < leave and tau2 + margin * 0.8 + 0.2 > enter:
				return 1
	return 0


func _update_persons(dt: float, cp: Vector3) -> void:
	var cinv: Transform3D = car.transform.affine_inverse()
	var cspeed := absf(car.speed)
	for e in _ents:
		var crossing: bool = e["state"] == "cross"
		var n: int = e["members"].size()
		var frozen: bool = float(e["frozen"]) > 0.0
		var looking: bool = float(e["look"]) > 0.0
		if looking:
			e["look"] = float(e["look"]) - dt
		for k in n:
			var pi: int = e["members"][k]
			var p: Dictionary = _persons[pi]
			if not p["used"] or p["state"] != 0:
				continue
			if crossing:
				p["tgt_s"] = (float(k) - (n - 1) * 0.5) * 0.65
				p["tgt_t"] = 0.0
			else:
				p["tgt_s"] = p["ofs_s"]
				p["tgt_t"] = p["ofs_t"]
			var f := minf(1.0, 4.0 * dt)
			p["cur_s"] = lerpf(float(p["cur_s"]), float(p["tgt_s"]), f)
			p["cur_t"] = lerpf(float(p["cur_t"]), float(p["tgt_t"]), f)
			var pos: Vector3 = _d * (float(e["s"]) + float(p["cur_s"])) + _right * (float(e["t"]) + float(p["cur_t"]))
			p["pos"] = pos
			var face: Vector3 = (_right * float(e["cross_dir"])) if crossing else (_d * float(e["dir"]))
			if looking:
				var to_car := Vector3(cp.x - pos.x, 0.0, cp.z - pos.z)
				if to_car.length() > 0.5:
					face = to_car.normalized()
			p["yaw"] = atan2(-face.x, -face.z)
			p["moving"] = 0.0 if frozen else 1.0
			var sp: float = float(e["w"]) if crossing else float(e["speed"])
			p["phase"] = float(p["phase"]) + dt * sp * 5.5
			# collision with the player's car
			if cspeed > 1.0 and pos.distance_squared_to(cp) < 25.0:
				var lp: Vector3 = cinv * pos
				if absf(lp.x) < 1.1 and absf(lp.z) < 2.2:
					_hit(p)
	# flying / lying people
	for i in MAX_PERSONS:
		var q: Dictionary = _persons[i]
		if not q["used"]:
			continue
		if q["state"] == 1:
			var v: Vector3 = q["vel"]
			v.y -= 9.8 * dt
			q["vel"] = v
			var pp: Vector3 = q["pos"] + v * dt
			q["tilt"] = minf(PI * 0.5, float(q["tilt"]) + dt * 4.0)
			if pp.y <= 0.12 and v.y < 0.0:
				pp.y = 0.12
				q["state"] = 2
				q["life"] = 0.0
			q["pos"] = pp
		elif q["state"] == 2:
			q["life"] = float(q["life"]) + dt
			if float(q["life"]) > 8.0:
				_release(i)


func _hit(p: Dictionary) -> void:
	p["state"] = 1
	var fwd: Vector3 = -car.transform.basis.z
	var sgn := signf(car.speed)
	var v := clampf(absf(car.speed) * 0.7, 3.0, 14.0)
	var side: Vector3 = car.transform.basis.x
	p["vel"] = fwd * sgn * v + side * _rng.randf_range(-1.5, 1.5) + Vector3(0.0, 3.2, 0.0)
	p["tilt"] = 0.0
	p["life"] = 0.0
	var e: Dictionary = p["ent"]
	e["hit"] = true
	e["frozen"] = 3.0
	if _clock - _last_hit_time > 1.5:
		hits += 1
		accident.emit()
	_last_hit_time = _clock


# ---------- drawing ----------

func _xf(base_b: Basis, org: Vector3, local_pos: Vector3, rot: Basis, size: Vector3) -> Transform3D:
	return Transform3D(base_b * rot * Basis.from_scale(size), org + base_b * local_pos)


func _render() -> void:
	_frame += 1
	var cp := Vector3.ZERO
	if car != null:
		cp = car.position
	for i in MAX_PERSONS:
		var p: Dictionary = _persons[i]
		if not p["used"]:
			if p["shown"]:
				_hide(i)
				p["shown"] = false
			continue
		# far people are tiny: refresh them only every 4th frame
		if p["shown"] and (i + _frame) % 4 != 0 and p["state"] == 0 and (p["pos"] as Vector3).distance_squared_to(cp) > 6400.0:
			continue
		p["shown"] = true
		var h: float = p["h"]
		var leg_l := h * 0.5
		var mv: float = p["moving"]
		var swing := sin(float(p["phase"])) * 0.6 * mv
		var bob := absf(sin(float(p["phase"]))) * 0.03 * mv
		var base_b := Basis(Vector3.UP, float(p["yaw"])) * Basis(Vector3.RIGHT, -float(p["tilt"]))
		var org: Vector3 = p["pos"] + Vector3(0.0, bob, 0.0)
		_mm_torso.set_instance_transform(i, _xf(base_b, org, Vector3(0, leg_l + 0.29, 0), Basis(), Vector3(0.40, 0.58, 0.24)))
		_mm_head.set_instance_transform(i, _xf(base_b, org, Vector3(0, leg_l + 0.71, 0), Basis(), Vector3(0.23, 0.23, 0.23)))
		for sd in 2:
			var sgn := -1.0 if sd == 0 else 1.0
			var lrot := Basis(Vector3.RIGHT, swing * sgn)
			_mm_leg.set_instance_transform(i * 2 + sd, _xf(base_b, org, Vector3(0.1 * sgn, leg_l, 0) + lrot * Vector3(0, -leg_l * 0.5, 0), lrot, Vector3(0.16, leg_l, 0.18)))
			var arot := Basis(Vector3.RIGHT, -swing * sgn * 0.8)
			_mm_arm.set_instance_transform(i * 2 + sd, _xf(base_b, org, Vector3(0.26 * sgn, leg_l + 0.56, 0) + arot * Vector3(0, -0.25, 0), arot, Vector3(0.10, 0.50, 0.10)))
