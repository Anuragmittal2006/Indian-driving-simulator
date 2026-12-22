extends Node3D
# Phase 2a - TRAFFIC FRAMEWORK (generic box vehicles; real bikes/cars/etc. come in later phases).
#  * vehicles spawn at the edge of a window (+-320 m) around the player and are removed when they leave it
#  * they keep LEFT, follow the lane centres of the four arms and drive straight through the chauraha
#  * car-following (IDM), they stop for the player, for walking people (market road) and for red lights
#    (a few "jumpers" ignore red); they do not enter the junction box while cross traffic is still in it
#  * every vehicle has personality numbers (aggression, patience, honk, light_jump, behavior) used by later phases
# Arm coordinates as in world.gd: s = metres from the centre outward, t = sideways (t>0 = right looking outward).
# dir = +1 outbound (s grows, lanes t<0), dir = -1 inbound (s shrinks, lanes t>0).

signal crash

const J := 12.0
const MAX_V := 70
const WIN := 320.0
const LANES := {
	"north": {"in": [2.75, 6.25], "out": [-2.75, -6.25]},
	"east": {"in": [1.1], "out": [-1.1]},
	"south": {"in": [1.75], "out": [-1.75]},
	"west": {"in": [1.75], "out": [-1.75]},
}
const SPEED_KMH := {"north": [60.0, 100.0], "east": [20.0, 40.0], "south": [40.0, 70.0], "west": [10.0, 25.0]}
const DENSITY := {"north": 0.8, "east": 0.5, "south": 0.9, "west": 2.0}      # vehicles per 100 m per direction
const OPP := {"north": "south", "south": "north", "east": "west", "west": "east"}
const COLORS := [
	Color(0.85, 0.85, 0.88), Color(0.15, 0.15, 0.18), Color(0.75, 0.12, 0.12), Color(0.15, 0.30, 0.65),
	Color(0.80, 0.80, 0.30), Color(0.45, 0.45, 0.50), Color(0.20, 0.50, 0.30), Color(0.90, 0.55, 0.15),
]

var world = null
var car = null
var peds = null
var crashes := 0

var _rng := RandomNumberGenerator.new()
var _veh: Array = []
var _free: Array = []
var _dirs := {}
var _smax := {}
var _win := {}
var _filled := {}
var _spawn_cd := {}
var _groups := {}
var _buckets := {}
var _frame := 0
var _uid := 0
var _crash_cool := 0.0
var _mm_body: MultiMesh
var _mm_cab: MultiMesh


func _ready() -> void:
	_rng.randomize()
	for a in world.arms:
		var id: String = a["id"]
		_dirs[id] = a["dir"]
		_smax[id] = J + float(a["len"])
		_filled[id] = false
		_win[id] = null
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	_mm_body = _make_mm(mat)
	_mm_cab = _make_mm(mat)
	for i in MAX_V:
		_veh.append({"used": false, "shown": true})
		_free.append(MAX_V - 1 - i)
		_hide(i)


func _make_mm(mat: Material) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	bm.material = mat
	mm.mesh = bm
	mm.instance_count = MAX_V
	mm.custom_aabb = AABB(Vector3(-3500, -5, -3500), Vector3(7000, 60, 7000))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	return mm


func _hide(i: int) -> void:
	var z := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -100, 0))
	_mm_body.set_instance_transform(i, z)
	_mm_cab.set_instance_transform(i, z)


func reset() -> void:
	for i in MAX_V:
		if _veh[i]["used"]:
			_veh[i]["used"] = false
			_free.append(i)
	for id in _filled:
		_filled[id] = false


func active_count() -> int:
	return MAX_V - _free.size()


func _wpos(arm: String, s: float, t: float) -> Vector3:
	var d: Vector3 = _dirs[arm]
	return d * s + Vector3(-d.z, 0.0, d.x) * t


func _axis(arm: String) -> String:
	return "ns" if (arm == "north" or arm == "south") else "ew"


# ---------- spawning ----------

func _update_windows() -> void:
	var pp: Vector3 = car.position
	for id in _dirs:
		var d: Vector3 = _dirs[id]
		var proj := pp.dot(d)
		var perp := absf(pp.dot(Vector3(-d.z, 0.0, d.x)))
		var half2 := WIN * WIN - perp * perp
		var w = null
		if half2 > 0.0:
			var half := sqrt(half2)
			var lo := maxf(J, proj - half)
			var hi := minf(float(_smax[id]), proj + half)
			if hi - lo > 30.0:
				w = [lo, hi]
		_win[id] = w


func _manage_spawns(dt: float) -> void:
	for id in _dirs:
		var w = _win[id]
		if w == null:
			_filled[id] = false
			continue
		var lo: float = w[0]
		var hi: float = w[1]
		var target := float(DENSITY[id]) * (hi - lo) / 100.0
		var first: bool = not _filled[id]
		for ds in [1, -1]:
			var key := "%s_%d" % [id, ds]
			var cnt := 0
			for v in _veh:
				if v["used"] and v["arm"] == id and v["dir"] == ds and float(v["s"]) >= lo and float(v["s"]) <= hi:
					cnt += 1
			if first:
				var tries := 0
				while float(cnt) < target and tries < 40:
					tries += 1
					if _spawn(id, ds, _rng.randf_range(lo, hi)):
						cnt += 1
			else:
				_spawn_cd[key] = float(_spawn_cd.get(key, 0.0)) - dt
				if float(cnt) < target - 0.4 and float(_spawn_cd[key]) <= 0.0:
					var s := lo + _rng.randf_range(0.0, 15.0) if ds > 0 else hi - _rng.randf_range(0.0, 15.0)
					if _spawn(id, ds, s):
						_spawn_cd[key] = 0.6
		_filled[id] = true


func _spawn(arm: String, ds: int, s: float, lane_idx := -1) -> bool:
	if _free.is_empty():
		return false
	var lanes: Array = LANES[arm]["out" if ds > 0 else "in"]
	var li := lane_idx if lane_idx >= 0 else _rng.randi() % lanes.size()
	var lt: float = lanes[li]
	var wp := _wpos(arm, s, lt)
	if wp.distance_to(car.position) < 35.0:
		return false
	for o in _veh:
		if o["used"] and o["arm"] == arm and o["dir"] == ds and absf(float(o["s"]) - s) < 16.0 and absf(float(o["t"]) - lt) < 2.2:
			return false
	var vi: int = _free.pop_back()
	_uid += 1
	var ag := _rng.randf()
	var sp: Array = SPEED_KMH[arm]
	var lane_k := 1.0
	if arm == "north":
		lane_k = 1.1 if li == 0 else 0.85
	var v0 := lerpf(float(sp[0]), float(sp[1]), _rng.randf()) / 3.6 * lane_k * lerpf(0.9, 1.1, ag)
	var v := {
		"used": true, "uid": _uid, "shown": true, "arm": arm, "dir": ds, "s": s, "t": lt, "lane": li, "lane_t": lt, "t_target": lt,
		"v": v0 * 0.8, "v0": v0, "acc": 0.0, "slow": false, "len": _rng.randf_range(3.7, 4.4), "wid": 1.7, "yaw": 0.0, "frozen": 0.0,
		"T": lerpf(1.7, 0.8, ag), "amax": lerpf(1.3, 2.6, ag), "s0": lerpf(2.6, 1.3, ag),
		"jumper": _rng.randf() < 0.06,
		"pers": {"aggression": ag, "patience": _rng.randf(), "honk": _rng.randf(), "light_jump": 0.06,
			"behavior": "overtaker" if _rng.randf() < 0.8 else "calm"},
		"color": COLORS[_rng.randi() % COLORS.size()],
	}
	_veh[vi] = v
	_mm_body.set_instance_color(vi, v["color"])
	_mm_cab.set_instance_color(vi, Color(0.12, 0.15, 0.2))
	return true


# ---------- main loop ----------

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_tick(dt)
	_render()


func _tick(dt: float) -> void:
	if car == null:
		return
	_frame += 1
	_crash_cool = maxf(0.0, _crash_cool - dt)
	_update_windows()
	_manage_spawns(dt)
	_build_groups()
	var pp: Vector3 = car.position
	var cinv: Transform3D = car.transform.affine_inverse()
	for i in MAX_V:
		var v: Dictionary = _veh[i]
		if not v["used"]:
			continue
		if float(v["frozen"]) > 0.0:
			v["frozen"] = float(v["frozen"]) - dt
			v["v"] = 0.0
		else:
			if (i + _frame) % 2 == 0:
				_decide(v)
			_move(v, dt)
		# despawn when far away from the window / road end
		var arm: String = v["arm"]
		var s: float = v["s"]
		var w = _win[arm]
		if absf(s) > J + 1.0 and (w == null or s < float(w[0]) - 60.0 or s > float(w[1]) + 60.0 or s > float(_smax[arm]) + 20.0):
			v["used"] = false
			_free.append(i)
			continue
		# collision with the player's car
		var wp := _wpos(arm, s, float(v["t"]))
		if _crash_cool <= 0.0 and wp.distance_squared_to(pp) < 36.0 and (absf(car.speed) > 1.0 or float(v["v"]) > 1.0):
			var lp: Vector3 = cinv * wp
			if absf(lp.x) < 0.87 + float(v["wid"]) * 0.5 and absf(lp.z) < 2.0 + float(v["len"]) * 0.5:
				_crash_cool = 1.5
				crashes += 1
				v["frozen"] = 1.5
				v["v"] = 0.0
				crash.emit()


func _build_groups() -> void:
	_groups.clear()
	for v in _veh:
		if v["used"]:
			var key := "%s_%d" % [v["arm"], v["dir"]]
			if not _groups.has(key):
				_groups[key] = []
			_groups[key].append(v)
	# walking people (they only exist on the market road = west arm) bucketed by 8 m
	_buckets.clear()
	if peds != null and peds._populated:
		for p in peds._persons:
			if p["used"] and p["state"] == 0:
				var pos: Vector3 = p["pos"]
				var ps := -pos.x
				var pt := -pos.z
				var bi := int(floor(ps / 8.0))
				if not _buckets.has(bi):
					_buckets[bi] = []
				_buckets[bi].append(Vector2(ps, pt))


func _box_blocked(axis: String) -> bool:
	for o in _veh:
		if o["used"] and absf(float(o["s"])) < J + 2.0 and _axis(o["arm"]) != axis:
			return true
	return false


func _decide(v: Dictionary) -> void:
	var arm: String = v["arm"]
	var ds: int = v["dir"]
	var vs: float = v["s"]
	var vt: float = v["t"]
	var vv: float = v["v"]
	var vlen: float = v["len"]
	var d: Vector3 = _dirs[arm]
	var right := Vector3(-d.z, 0.0, d.x)
	var best_gap := 1e9
	var best_dv := 0.0
	# 1. other vehicles on the same arm and direction
	var grp: Array = _groups.get("%s_%d" % [arm, ds], [])
	for o in grp:
		if o == v:
			continue
		var gap := (float(o["s"]) - vs) * float(ds) - (float(o["len"]) + vlen) * 0.5
		if gap < -0.2 or gap >= best_gap:
			continue
		if absf(float(o["t"]) - vt) > (float(o["wid"]) + float(v["wid"])) * 0.5 + 0.35:
			continue
		best_gap = gap
		best_dv = vv - float(o["v"])
	# 2. the player
	var pp: Vector3 = car.position
	var sp := pp.dot(d)
	var tp := pp.dot(right)
	var pgap := (sp - vs) * float(ds) - (4.0 + vlen) * 0.5
	if pgap > -0.2 and pgap < best_gap and pgap < 90.0 and absf(tp - vt) < (1.75 + float(v["wid"])) * 0.5 + 0.35:
		var pfwd: Vector3 = -car.transform.basis.z
		var vp: float = pfwd.dot(d * float(ds)) * car.speed
		best_gap = pgap
		best_dv = vv - vp
	# 3. walking people on the market road
	var nudge := 0.0
	var slow := false
	if arm == "west" and not _buckets.is_empty():
		var b0 := int(floor(vs / 8.0))
		for k in range(0, 9):
			var bi := b0 + k * ds
			if not _buckets.has(bi):
				continue
			for pr in _buckets[bi]:
				var prv: Vector2 = pr
				var gap2: float = (prv.x - vs) * float(ds) - vlen * 0.5 - 0.25
				if gap2 < -0.3 or gap2 > 60.0:
					continue
				var dlat := absf(prv.y - vt)
				if dlat < 0.7 and gap2 < best_gap:
					best_gap = gap2
					best_dv = vv
				elif dlat < 1.35 and gap2 < 25.0:
					nudge = maxf(nudge, minf(1.35 - dlat, 0.5)) * signf(vt - prv.y)
					if gap2 < 8.0:
						slow = true
	# 4. red light / blocked junction (stop line at s = J + 5.2)
	if ds == -1 and not bool(v["jumper"]):
		var dist := vs - vlen * 0.5 - (J + 5.2)
		if dist > -0.5 and dist < 70.0:
			var axis := _axis(arm)
			var st: Array = world.lights.state_of(axis)
			var stop := false
			if int(st[0]) == 0:
				stop = true
			elif int(st[0]) == 1:
				stop = dist >= vv * vv / 8.0 + 1.0
			elif dist < 25.0 and _box_blocked(axis):
				stop = true
			if stop and dist < best_gap:
				best_gap = maxf(dist, 0.05)
				best_dv = vv
	# IDM acceleration
	var v0: float = v["v0"]
	var amax: float = v["amax"]
	var acc := amax * (1.0 - pow(vv / maxf(v0, 0.5), 4.0))
	if best_gap < 1e8:
		var s_star: float = float(v["s0"]) + maxf(0.0, vv * float(v["T"]) + vv * best_dv / (2.0 * sqrt(amax * 3.0)))
		acc = amax * (1.0 - pow(vv / maxf(v0, 0.5), 4.0) - pow(s_star / maxf(best_gap, 0.2), 2.0))
	v["acc"] = clampf(acc, -9.0, amax)
	v["slow"] = slow
	v["t_target"] = float(v["lane_t"]) + nudge


func _move(v: Dictionary, dt: float) -> void:
	var vv: float = v["v"] + float(v["acc"]) * dt
	if bool(v["slow"]) and vv > 4.0:
		vv = move_toward(vv, 4.0, 3.0 * dt)
	vv = maxf(vv, 0.0)
	v["v"] = vv
	var ds: int = v["dir"]
	var t_old: float = v["t"]
	v["s"] = float(v["s"]) + float(ds) * vv * dt
	v["t"] = move_toward(t_old, float(v["t_target"]), 1.0 * dt)
	# passing through the chauraha: inbound vehicles continue straight onto the opposite arm
	if ds == -1 and float(v["s"]) < -J:
		var na: String = OPP[v["arm"]]
		v["arm"] = na
		v["dir"] = 1
		v["s"] = -float(v["s"])
		v["t"] = -float(v["t"])
		var lanes: Array = LANES[na]["out"]
		var best := 0
		for i in lanes.size():
			if absf(float(lanes[i]) - float(v["t"])) < absf(float(lanes[best]) - float(v["t"])):
				best = i
		v["lane"] = best
		v["lane_t"] = lanes[best]
		v["t_target"] = lanes[best]
		var sp: Array = SPEED_KMH[na]
		v["v0"] = lerpf(float(sp[0]), float(sp[1]), _rng.randf()) / 3.6
	# heading from the movement direction
	var d: Vector3 = _dirs[v["arm"]]
	var right := Vector3(-d.z, 0.0, d.x)
	var lat := (float(v["t"]) - t_old) / maxf(dt, 0.001)
	var f := d * float(v["dir"]) * maxf(vv, 0.5) + right * lat
	if f.length() > 0.01:
		v["yaw"] = atan2(-f.x, -f.z)


func _render() -> void:
	for i in MAX_V:
		var v: Dictionary = _veh[i]
		if not v["used"]:
			if v["shown"]:
				_hide(i)
				v["shown"] = false
			continue
		v["shown"] = true
		var pos := _wpos(v["arm"], float(v["s"]), float(v["t"]))
		var b := Basis(Vector3.UP, float(v["yaw"]))
		var ln: float = v["len"]
		var wd: float = v["wid"]
		_mm_body.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(wd, 0.75, ln)), pos + Vector3(0, 0.62, 0)))
		_mm_cab.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(wd * 0.92, 0.55, ln * 0.5)), pos + b * Vector3(0, 1.25, ln * 0.08)))
