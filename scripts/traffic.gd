extends Node3D
# Phase 2a - TRAFFIC FRAMEWORK (generic box cars) + Phase 2b - BIKES (this file). Other vehicle types come in later phases.
#  * vehicles spawn at the edge of a window (+-320 m) around the player and are removed when they leave it
#  * they keep LEFT, follow the lane centres of the four arms and drive straight through the chauraha
#  * car-following (IDM), they stop for the player, for walking people (market road) and for red lights
#    (a few "jumpers" ignore red); they do not enter the junction box while cross traffic is still in it
#  * every vehicle has personality numbers (aggression, patience, honk, light_jump, behavior) used by later phases
# Arm coordinates as in world.gd: s = metres from the centre outward, t = sideways (t>0 = right looking outward).
# dir = +1 outbound (s grows, lanes t<0), dir = -1 inbound (s shrinks, lanes t>0).

signal crash

const J := 12.0
const MAX_V := 140
const WIN := 320.0
const LANES := {
	"north": {"in": [2.75, 6.25], "out": [-2.75, -6.25]},
	"east": {"in": [1.1], "out": [-1.1]},
	"south": {"in": [1.75], "out": [-1.75]},
	"west": {"in": [1.75], "out": [-1.75]},
}
const SPEED_KMH := {"north": [45.0, 100.0], "east": [15.0, 45.0], "south": [25.0, 75.0], "west": [8.0, 28.0]}
# rash (white) cars are much faster than everybody else
const RASH_KMH := {"north": [105.0, 135.0], "east": [55.0, 80.0], "south": [85.0, 115.0], "west": [30.0, 40.0]}
const DENSITY := {"north": 1.8, "east": 1.0, "south": 1.6, "west": 3.0}      # vehicles (cars + bikes) per 100 m per direction
const BIKE_SHARE := {"north": 0.45, "east": 0.70, "south": 0.55, "west": 0.65}
# bikes: 20% calm (keep to the road side at 30-60 km/h depending on the road), 80% overtakers
const BIKE_OVER_KMH := {"north": [65.0, 125.0], "east": [35.0, 65.0], "south": [50.0, 100.0], "west": [25.0, 50.0]}
const BIKE_CALM_KMH := {"north": [55.0, 65.0], "east": [32.0, 40.0], "south": [42.0, 50.0], "west": [28.0, 33.0]}
# lateral range (t) a bike may use, per arm and travel direction (can use the oncoming lane / shoulder, never the highway median)
const ROAD_T := {
	"north": {1: [-9.2, -1.35], -1: [1.35, 9.2]},
	"east": {1: [-2.6, 2.6], -1: [-2.6, 2.6]},
	"south": {1: [-3.3, 3.3], -1: [-3.3, 3.3]},
	"west": {1: [-3.3, 3.3], -1: [-3.3, 3.3]},
}
const BIN := 0.4
const BIKE_B := 7.0       # braking a bike plans with (max possible is 9)
const OPP := {"north": "south", "south": "north", "east": "west", "west": "east"}
const COLORS := [        # colourful only - plain white is reserved for rash cars
	Color(0.85, 0.12, 0.12), Color(0.15, 0.30, 0.85), Color(0.95, 0.80, 0.10), Color(0.15, 0.60, 0.25),
	Color(0.95, 0.50, 0.10), Color(0.55, 0.20, 0.70), Color(0.10, 0.60, 0.65), Color(0.95, 0.40, 0.60),
]
const RASH_WHITE := Color(1.0, 1.0, 1.0)
const AUTO_SHARE := {"north": 0.03, "east": 0.06, "south": 0.08, "west": 0.12}
const AUTO_KMH := {"north": [30.0, 55.0], "east": [15.0, 30.0], "south": [25.0, 45.0], "west": [8.0, 18.0]}      # never above ~60 km/h
const AUTO_STYLES := [      # body, roof
	[Color(0.10, 0.45, 0.20), Color(0.95, 0.80, 0.10)], [Color(0.08, 0.08, 0.10), Color(0.95, 0.80, 0.10)], [Color(0.95, 0.80, 0.10), Color(0.08, 0.08, 0.10)],
]
const TRUCK_SHARE := {"north": 0.14, "east": 0.05, "south": 0.08, "west": 0.02}      # share of all vehicles
const TRUCK_KMH := {"north": [55.0, 75.0], "east": [18.0, 32.0], "south": [32.0, 52.0], "west": [8.0, 16.0]}
const TRUCK_RASH_KMH := {"north": [95.0, 112.0], "east": [42.0, 58.0], "south": [68.0, 88.0], "west": [18.0, 26.0]}    # night, empty trucks
const TRUCK_CAB := [Color(0.15, 0.35, 0.70), Color(0.85, 0.35, 0.10), Color(0.10, 0.50, 0.25), Color(0.80, 0.10, 0.10), Color(0.90, 0.75, 0.10)]
const TRUCK_CARGO := [Color(0.55, 0.35, 0.18), Color(0.20, 0.40, 0.75), Color(0.85, 0.55, 0.10), Color(0.20, 0.55, 0.30), Color(0.75, 0.20, 0.20), Color(0.90, 0.80, 0.20)]
const ROAD_T_TRUCK := {
	"north": {1: [-6.75, -2.25], -1: [2.25, 6.75]},
	"east": {1: [-1.25, 1.25], -1: [-1.25, 1.25]},
	"south": {1: [-2.25, 2.25], -1: [-2.25, 2.25]},
	"west": {1: [-2.25, 2.25], -1: [-2.25, 2.25]},
}
const RASH_P := {"north": 0.20, "east": 0.12, "south": 0.15, "west": 0.0}      # share of cars that drive rashly
# lateral range for a car's CENTRE (highway: own carriageway only; other roads: whole road, so it may use the oncoming lane to overtake)
const ROAD_T_CAR := {
	"north": {1: [-7.1, -1.95], -1: [1.95, 7.1]},
	"east": {1: [-1.65, 1.65], -1: [-1.65, 1.65]},
	"south": {1: [-2.55, 2.55], -1: [-2.55, 2.55]},
	"west": {1: [-2.55, 2.55], -1: [-2.55, 2.55]},
}

var world = null
var car = null
var peds = null
var crashes := 0
var auto_spawn := true
var last_spawned: Dictionary = {}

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
var _clock := 0.0
var _cur_b := 7.0
var _cur_react := 0.4
var _cur_margin := 1.2
var _cur_lat := 0.14
var night := false
var density_scale := 1.0
var horn_vol := 0.8
# horn behaviour, live-tunable from Settings -> HORN (all 0..1). master scales everything.
var horn_cfg := {"master": 0.6, "bike_beep": 0.5, "bike_cont": 0.3, "car_beep": 0.5, "car_cont": 0.5, "needless": 0.3, "ped": 0.3}
var _mm_abody: MultiMesh
var _mm_aroof: MultiMesh
var _mm_afront: MultiMesh
var _mm_awheel: MultiMesh
var _mm_ptorso: MultiMesh
var _mm_phead: MultiMesh
var _mm_aind: MultiMesh
var _mm_tcab: MultiMesh
var _mm_tcargo: MultiMesh
var _mm_tchassis: MultiMesh
var _stream_bike = null
var _stream_car = null
var _horn_kind: Array = []
var _cells := {}
var _slot_kind: Array = []
var _mm_body: MultiMesh
var _mm_cab: MultiMesh
var _mm_bframe: MultiMesh
var _mm_bwheel: MultiMesh
var _mm_btorso: MultiMesh
var _mm_bhead: MultiMesh
var _horn_players: Array = []
var _horn_owner: Array = []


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
	_mm_body = _make_mm(mat, MAX_V)
	_mm_cab = _make_mm(mat, MAX_V)
	_mm_bframe = _make_mm(mat, MAX_V)
	_mm_bwheel = _make_mm(mat, MAX_V * 2)
	_mm_btorso = _make_mm(mat, MAX_V)
	_mm_bhead = _make_mm(mat, MAX_V)
	_mm_abody = _make_mm(mat, MAX_V)
	_mm_aroof = _make_mm(mat, MAX_V)
	_mm_afront = _make_mm(mat, MAX_V)
	_mm_awheel = _make_mm(mat, MAX_V * 3)
	_mm_ptorso = _make_mm(mat, MAX_V)
	_mm_phead = _make_mm(mat, MAX_V)
	_mm_aind = _make_mm(mat, MAX_V)
	for i in MAX_V * 3:
		_mm_awheel.set_instance_color(i, Color(0.05, 0.05, 0.06))
	for i in MAX_V:
		_mm_aind.set_instance_color(i, Color(1.0, 0.55, 0.0))
	_mm_tcab = _make_mm(mat, MAX_V)
	_mm_tcargo = _make_mm(mat, MAX_V)
	_mm_tchassis = _make_mm(mat, MAX_V)
	for i in MAX_V:
		_mm_tchassis.set_instance_color(i, Color(0.08, 0.08, 0.09))
	for i in MAX_V * 2:
		_mm_bwheel.set_instance_color(i, Color(0.05, 0.05, 0.06))
	for i in MAX_V:
		_veh.append({"used": false, "shown": true})
		_free.append(MAX_V - 1 - i)
		_slot_kind.append(0)
		_hide(i)
	# bike horns: a small pool of 3D sound players follows the nearest honking bikes
	for hp in ["res://audio/horn_bike.wav", "res://audio/horn_car.wav"]:
		var st = load(hp)
		if st is AudioStreamWAV:
			var w := st as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 100
			w.loop_end = int(w.get_length() * float(w.mix_rate))
		if hp.ends_with("bike.wav"):
			_stream_bike = st
		else:
			_stream_car = st
	for k in 8:
		var ap := AudioStreamPlayer3D.new()
		ap.stream = _stream_bike
		ap.unit_size = 12.0
		ap.max_distance = 140.0
		ap.volume_db = -4.0
		add_child(ap)
		_horn_players.append(ap)
		_horn_owner.append(-1)
		_horn_kind.append("bike")


func _make_mm(mat: Material, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	bm.material = mat
	mm.mesh = bm
	mm.instance_count = count
	mm.custom_aabb = AABB(Vector3(-3500, -5, -3500), Vector3(7000, 60, 7000))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)
	return mm


func _hide(i: int) -> void:
	_hide_car(i)
	_hide_bike(i)
	_hide_truck(i)
	_hide_auto(i)


func _hide_auto(i: int) -> void:
	var z := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -100, 0))
	_mm_abody.set_instance_transform(i, z)
	_mm_aroof.set_instance_transform(i, z)
	_mm_afront.set_instance_transform(i, z)
	for k in 3:
		_mm_awheel.set_instance_transform(i * 3 + k, z)
	_mm_ptorso.set_instance_transform(i, z)
	_mm_phead.set_instance_transform(i, z)
	_mm_aind.set_instance_transform(i, z)
	_hide_bike(i)      # the driver reuses the bike rider boxes


func _hide_truck(i: int) -> void:
	var z := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -100, 0))
	_mm_tcab.set_instance_transform(i, z)
	_mm_tcargo.set_instance_transform(i, z)
	_mm_tchassis.set_instance_transform(i, z)


func _hide_car(i: int) -> void:
	var z := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -100, 0))
	_mm_body.set_instance_transform(i, z)
	_mm_cab.set_instance_transform(i, z)


func _hide_bike(i: int) -> void:
	var z := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -100, 0))
	_mm_bframe.set_instance_transform(i, z)
	_mm_bwheel.set_instance_transform(i * 2, z)
	_mm_bwheel.set_instance_transform(i * 2 + 1, z)
	_mm_btorso.set_instance_transform(i, z)
	_mm_bhead.set_instance_transform(i, z)


func reset() -> void:
	for i in MAX_V:
		if _veh[i]["used"]:
			_veh[i]["used"] = false
			_free.append(i)
	for id in _filled:
		_filled[id] = false


func set_night(on: bool) -> void:
	night = on
	# at night about 1 in 10 trucks (the empty ones) starts driving rashly; at day they all calm down again
	for i in MAX_V:
		var v: Dictionary = _veh[i]
		if not v["used"] or v["type"] != "truck":
			continue
		var want := on and _rng.randf() < 0.10
		if want == bool(v["rash"]):
			continue
		v["rash"] = want
		v["v0"] = _pick_v0(str(v["arm"]), "truck", false, want)
		v["react"] = 0.8 if want else 1.4
		v["lat_rate"] = 1.4 if want else 0.9
		v["lat_w"] = 0.7 if want else 1.4
		v["pref_w"] = 0.5 if want else 1.4
		v["amax"] = _rng.randf_range(0.9, 1.4) * (1.5 if want else 1.0)
		v["color"] = Color.WHITE if want else TRUCK_CAB[_rng.randi() % TRUCK_CAB.size()]
		_mm_tcab.set_instance_color(i, v["color"])
		_mm_tcargo.set_instance_color(i, Color.WHITE if want else TRUCK_CARGO[_rng.randi() % TRUCK_CARGO.size()])


func auto_count() -> int:
	var n := 0
	for v in _veh:
		if v["used"] and v["type"] == "auto":
			n += 1
	return n


func truck_count() -> int:
	var n := 0
	for v in _veh:
		if v["used"] and v["type"] == "truck":
			n += 1
	return n


func active_count() -> int:
	return MAX_V - _free.size()


func horn_active_count() -> int:
	var n := 0
	for v in _veh:
		if v["used"] and bool(v["horn"]):
			n += 1
	return n


func bike_count() -> int:
	var n := 0
	for v in _veh:
		if v["used"] and v["type"] == "bike":
			n += 1
	return n


func _speed_factor() -> float:
	return clampf(_rng.randfn(1.0, 0.18), 0.7, 1.3)      # every driver has his own pace


func _pick_v0(arm: String, kind: String, calm: bool, rash: bool) -> float:
	if kind == "bike":
		var r: Array = BIKE_CALM_KMH[arm] if calm else BIKE_OVER_KMH[arm]
		return lerpf(float(r[0]), float(r[1]), _rng.randf()) / 3.6 * (_rng.randf_range(0.95, 1.05) if calm else _speed_factor())
	if kind == "auto":
		var ar: Array = AUTO_KMH[arm]
		return lerpf(float(ar[0]), float(ar[1]), _rng.randf()) / 3.6 * _rng.randf_range(0.9, 1.1)
	if kind == "truck":
		var tr: Array = TRUCK_RASH_KMH[arm] if rash else TRUCK_KMH[arm]
		return lerpf(float(tr[0]), float(tr[1]), _rng.randf()) / 3.6 * (1.0 if rash else _rng.randf_range(0.92, 1.08))
	if rash:
		var rr: Array = RASH_KMH[arm]
		return lerpf(float(rr[0]), float(rr[1]), _rng.randf()) / 3.6
	var sp: Array = SPEED_KMH[arm]
	return lerpf(float(sp[0]), float(sp[1]), _rng.randf()) / 3.6 * _speed_factor()


func _wpos(arm: String, s: float, t: float) -> Vector3:
	var d: Vector3 = _dirs[arm]
	return d * s + Vector3(-d.z, 0.0, d.x) * t


func _axis(arm: String) -> String:
	return "ns" if (arm == "north" or arm == "south") else "ew"


# ---------- spawning ----------

func _update_windows() -> void:
	var pp: Vector3 = car.position
	var pfwd: Vector3 = -car.transform.basis.z
	var ahead_len: float = WIN + 9.0 * absf(car.speed)       # the faster you drive, the further ahead traffic must exist
	var behind_len := WIN * 0.8
	for id in _dirs:
		var d: Vector3 = _dirs[id]
		var proj := pp.dot(d)
		var perp := absf(pp.dot(Vector3(-d.z, 0.0, d.x)))
		var vp: float = pfwd.dot(d) * car.speed
		var ext_hi := ahead_len if vp >= 0.0 else behind_len
		var ext_lo := behind_len if vp >= 0.0 else ahead_len
		var ch_hi := ext_hi * ext_hi - perp * perp
		var ch_lo := ext_lo * ext_lo - perp * perp
		var w = null
		if ch_hi > 0.0 and ch_lo > 0.0:
			var lo := maxf(J, proj - sqrt(ch_lo))
			var hi := minf(float(_smax[id]), proj + sqrt(ch_hi))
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
		var d: Vector3 = _dirs[id]
		var pj := clampf(car.position.dot(d), lo, hi)
		var target := float(DENSITY[id]) * density_scale * (hi - lo) / 100.0
		var first: bool = not _filled[id]
		for ds in [1, -1]:
			if first:
				var cnt := 0
				for v in _veh:
					if v["used"] and v["arm"] == id and v["dir"] == ds and float(v["s"]) >= lo and float(v["s"]) <= hi:
						cnt += 1
				var tries := 0
				while float(cnt) < target and tries < 40:
					tries += 1
					if _spawn(id, ds, _rng.randf_range(lo, hi)):
						cnt += 1
				continue
			# keep BOTH halves of the window (behind / ahead of the player) at the wanted density,
			# so a fast driver always finds traffic in front of him
			for half in 2:
				var h0 := lo if half == 0 else pj
				var h1 := pj if half == 0 else hi
				if h1 - h0 < 60.0:
					continue
				var key := "%s_%d_%d" % [id, ds, half]
				_spawn_cd[key] = float(_spawn_cd.get(key, 0.0)) - dt
				var cnt_h := 0
				for v in _veh:
					if v["used"] and v["arm"] == id and v["dir"] == ds and float(v["s"]) >= h0 and float(v["s"]) <= h1:
						cnt_h += 1
				var deficit := float(DENSITY[id]) * density_scale * (h1 - h0) / 100.0 - float(cnt_h)
				if deficit > 0.4 and float(_spawn_cd[key]) <= 0.0:
					for _k in (2 if deficit > 2.5 else 1):
						var s := h0 + _rng.randf_range(0.0, 15.0) if half == 0 else h1 - _rng.randf_range(0.0, 15.0)
						_spawn(id, ds, s)
					_spawn_cd[key] = 0.2
		_filled[id] = true


func _spawn(arm: String, ds: int, s: float, lane_idx := -1, force_type := "") -> bool:
	if _free.is_empty():
		return false
	var kind := "car"
	var rk := _rng.randf()
	if rk < float(BIKE_SHARE[arm]):
		kind = "bike"
	elif rk < float(BIKE_SHARE[arm]) + float(TRUCK_SHARE[arm]):
		kind = "truck"
	elif rk < float(BIKE_SHARE[arm]) + float(TRUCK_SHARE[arm]) + float(AUTO_SHARE[arm]):
		kind = "auto"
	if force_type != "":
		kind = force_type
	var is_bike := kind == "bike"
	var lanes: Array = LANES[arm]["out" if ds > 0 else "in"]
	var li := lane_idx if lane_idx >= 0 else _rng.randi() % lanes.size()
	if kind == "truck" and arm == "north" and lane_idx < 0 and _rng.randf() < 0.8:
		li = 0          # trucks keep to the fast lane (divider side)
	var lt: float = lanes[li]
	var lim: Array = ROAD_T[arm][ds]
	if is_bike:
		lt = clampf(lt + _rng.randf_range(-0.8, 0.8), float(lim[0]) + 0.3, float(lim[1]) - 0.3)
	var wp := _wpos(arm, s, lt)
	if wp.distance_to(car.position) < 35.0:
		return false
	var gap_need := 7.0 if is_bike else (24.0 if kind == "truck" else (10.0 if kind == "auto" else 16.0))
	for o in _veh:
		if o["used"] and o["arm"] == arm and o["dir"] == ds and absf(float(o["s"]) - s) < gap_need and absf(float(o["t"]) - lt) < (1.1 if is_bike else 2.6):
			return false
	var vi: int = _free.pop_back()
	_uid += 1
	var ag := _rng.randf()
	var v: Dictionary
	if is_bike:
		var calm := _rng.randf() < 0.2
		var v0 := _pick_v0(arm, "bike", calm, false)
		var pref := lt
		if calm:
			pref = float(lim[1]) - 0.8 if lt > 0.0 else float(lim[0]) + 0.8
		v = {
			"used": true, "uid": _uid, "type": "bike", "shown": true, "arm": arm, "dir": ds, "s": s, "t": lt, "lane": li,
			"lane_t": pref, "t_target": lt, "v": v0 * 0.7, "v0": v0, "acc": 0.0, "slow": false, "len": 1.9, "wid": 0.7,
			"yaw": 0.0, "frozen": 0.0, "T": 0.6, "amax": 2.4 + ag * 1.4, "s0": 1.0, "calm": calm, "pref": pref, "bk": lt,
			"horn": false, "horn_until": 0.0, "lean": 0.0, "stuck": 0.0, "ghost": 0.0, "waiting": false,
			"rash": false, "react": 0.4, "bb": 7.0, "lat_rate": 2.2, "tail_t": 0.0, "tail_cd": 0.0, "last_dec": 0.0, "horn_pitch": _rng.randf_range(0.92, 1.1),
			"horn_style": "cont" if _rng.randf() < 0.5 else "beeps", "beep_left": 0, "beep_next": 0.0, "beep_until": 0.0,
			"warn_uid": 0, "warn_cd": 0.0, "ped_cd": 0.0, "last_seq": -10.0,
			"jumper": _rng.randf() < 0.15,
			"pers": {"aggression": ag, "patience": _rng.randf(), "honk": _rng.randf(), "light_jump": 0.15,
				"behavior": "calm" if calm else "overtaker"},
			"color": COLORS[_rng.randi() % COLORS.size()],
		}
		_mm_bframe.set_instance_color(vi, v["color"])
		_mm_btorso.set_instance_color(vi, COLORS[_rng.randi() % COLORS.size()].lightened(0.15))
		_mm_bhead.set_instance_color(vi, Color(0.9, 0.75, 0.15) if _rng.randf() < 0.5 else Color(0.12, 0.10, 0.09))
	elif kind == "auto":
		var al: Array = ROAD_T[arm][ds]
		var edge := float(al[1]) - 0.75 if lt > 0.0 else float(al[0]) + 0.75
		var ltA := clampf(lt, float(al[0]) + 0.5, float(al[1]) - 0.5)
		var av0 := _pick_v0(arm, "auto", false, false)
		var style: Array = AUTO_STYLES[_rng.randi() % AUTO_STYLES.size()]
		v = {
			"used": true, "uid": _uid, "type": "auto", "shown": true, "arm": arm, "dir": ds, "s": s, "t": ltA, "lane": li,
			"lane_t": edge, "t_target": ltA, "v": av0 * 0.8, "v0": av0, "acc": 0.0, "slow": false, "len": 2.7, "wid": 1.45, "plan_w": 1.0,
			"yaw": 0.0, "frozen": 0.0, "amax": _rng.randf_range(1.2, 1.9),
			"calm": false, "rash": false, "react": 0.7, "bb": 5.5, "lat_rate": 1.6,
			"lat_w": 1.2, "pref_w": 1.6, "pref": edge, "bk": ltA, "lean": 0.0, "stuck": 0.0, "ghost": 0.0, "waiting": false,
			"horn": false, "horn_until": 0.0, "horn_style": "beeps", "beep_left": 0, "beep_next": 0.0, "beep_until": 0.0,
			"warn_uid": 0, "warn_cd": 0.0, "ped_cd": 0.0, "last_seq": -10.0, "tail_t": 0.0, "tail_cd": 0.0, "last_dec": 0.0, "horn_pitch": 1.3,
			"jumper": _rng.randf() < 0.08,
			"ast": "cruise", "pick_cd": _rng.randf_range(8.0, 45.0), "wait_t": 0.0, "merging": false, "merge_t": 0.0, "inline_t": 0.0,
			"pax": _rng.randf() < 0.4, "ind": 0, "lane_home": float((LANES[arm]["out" if ds > 0 else "in"] as Array)[li]), "v0_saved": av0, "pull_t": edge, "edge_t": edge,
			"pers": {"aggression": 0.4, "patience": _rng.randf(), "honk": 0.0, "light_jump": 0.08, "behavior": "auto"},
			"color": style[0], "roof": style[1],
		}
		_mm_abody.set_instance_color(vi, style[0])
		_mm_afront.set_instance_color(vi, style[0])
		_mm_aroof.set_instance_color(vi, style[1])
		_mm_btorso.set_instance_color(vi, Color(0.80, 0.78, 0.70))
		_mm_bhead.set_instance_color(vi, Color(0.12, 0.10, 0.09))
		_mm_ptorso.set_instance_color(vi, COLORS[_rng.randi() % COLORS.size()])
		_mm_phead.set_instance_color(vi, Color(0.12, 0.10, 0.09))
	elif kind == "truck":
		var trash := night and _rng.randf() < 0.10          # only empty trucks at night drive rashly
		var tl: Array = ROAD_T_TRUCK[arm][ds]
		var ltt := clampf(lt, float(tl[0]), float(tl[1]))
		var tv0 := _pick_v0(arm, "truck", false, trash)
		v = {
			"used": true, "uid": _uid, "type": "truck", "shown": true, "arm": arm, "dir": ds, "s": s, "t": ltt, "lane": li,
			"lane_t": ltt, "t_target": ltt, "v": tv0 * 0.85, "v0": tv0, "acc": 0.0, "slow": false, "len": 8.6, "wid": 2.5,
			"yaw": 0.0, "frozen": 0.0, "amax": _rng.randf_range(0.9, 1.4) * (1.5 if trash else 1.0),
			"calm": false, "rash": trash, "react": 0.8 if trash else 1.4, "bb": 4.5, "lat_rate": 1.4 if trash else 0.9,
			"lat_w": 0.7 if trash else 1.4, "pref_w": 0.5 if trash else 1.4, "pref": ltt, "bk": ltt, "lean": 0.0, "stuck": 0.0, "ghost": 0.0, "waiting": false,
			"horn": false, "horn_until": 0.0, "horn_style": "beeps", "beep_left": 0, "beep_next": 0.0, "beep_until": 0.0,
			"warn_uid": 0, "warn_cd": 0.0, "ped_cd": 0.0, "last_seq": -10.0, "tail_t": 0.0, "tail_cd": 0.0, "last_dec": 0.0, "horn_pitch": 0.7,
			"jumper": _rng.randf() < 0.03,
			"pers": {"aggression": 1.0 if trash else 0.2, "patience": _rng.randf(), "honk": 0.0, "light_jump": 0.03, "behavior": "rash_night" if trash else "truck"},
			"color": Color.WHITE if trash else TRUCK_CAB[_rng.randi() % TRUCK_CAB.size()],
		}
		_mm_tcab.set_instance_color(vi, v["color"])
		_mm_tcargo.set_instance_color(vi, Color.WHITE if trash else TRUCK_CARGO[_rng.randi() % TRUCK_CARGO.size()])
	else:
		var sp: Array = SPEED_KMH[arm]
		var rash := _rng.randf() < float(RASH_P[arm])
		var lane_k := 1.0
		if arm == "north":
			lane_k = 1.1 if li == 0 else 0.85
		var v0c := _pick_v0(arm, "car", false, rash) * (1.0 if rash else lane_k)
		var cl: Array = ROAD_T_CAR[arm][ds]
		var ltc := clampf(lt, float(cl[0]), float(cl[1]))
		var lw := 0.8
		var pw := 0.6
		if arm == "south" or arm == "east":
			lw = 1.0
			pw = 0.9
		elif arm == "west":
			lw = 0.7
			pw = 0.9
		if rash:
			lw = 0.5
			pw = 0.25
		var ccol: Color = RASH_WHITE if rash else COLORS[_rng.randi() % COLORS.size()]
		v = {
			"used": true, "uid": _uid, "type": "car", "shown": true, "arm": arm, "dir": ds, "s": s, "t": ltc, "lane": li,
			"lane_t": ltc, "t_target": ltc, "v": v0c * 0.8, "v0": v0c, "acc": 0.0, "slow": false, "len": _rng.randf_range(3.7, 4.4),
			"wid": 1.7, "yaw": 0.0, "frozen": 0.0, "amax": lerpf(1.3, 2.6, ag) * (1.3 if rash else 1.0),
			"calm": false, "rash": rash, "react": 0.5 if rash else 1.1, "bb": 6.0, "lat_rate": 2.0 if rash else 1.3,
			"lat_w": lw, "pref_w": pw, "pref": ltc, "bk": ltc, "lean": 0.0, "stuck": 0.0, "ghost": 0.0, "waiting": false,
			"horn": false, "horn_until": 0.0, "horn_style": "cont" if (rash and _rng.randf() < 0.7) else "beeps",
			"beep_left": 0, "beep_next": 0.0, "beep_until": 0.0, "warn_uid": 0, "warn_cd": 0.0, "ped_cd": 0.0, "last_seq": -10.0,
			"tail_t": 0.0, "tail_cd": 0.0, "last_dec": 0.0, "horn_pitch": _rng.randf_range(0.85, 1.2),
			"jumper": _rng.randf() < (0.15 if rash else 0.05),
			"pers": {"aggression": 1.0 if rash else ag * 0.6, "patience": _rng.randf(), "honk": _rng.randf(), "light_jump": 0.05,
				"behavior": "rash" if rash else "normal"},
			"color": ccol,
		}
		_mm_body.set_instance_color(vi, v["color"])
		_mm_cab.set_instance_color(vi, Color(0.12, 0.15, 0.2))
	_veh[vi] = v
	last_spawned = v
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
	_clock += dt
	_crash_cool = maxf(0.0, _crash_cool - dt)
	_update_windows()
	if auto_spawn:
		_manage_spawns(dt)
	if _frame % 2 == 0:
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
			var far := _wpos(v["arm"], float(v["s"]), float(v["t"])).distance_squared_to(pp) > 40000.0
			if (i + _frame) % (8 if far else 4) == 0:
				_decide_bike(v)
			if v["type"] == "auto":
				_auto_logic(v, dt)
			_horn_frame(v)
			if float(v["v"]) < 0.4 and not bool(v["waiting"]):
				v["stuck"] = float(v["stuck"]) + dt
				if float(v["stuck"]) > 5.0 and float(v["ghost"]) < _clock:
					v["ghost"] = _clock + 3.0
				if float(v["stuck"]) > 9.0:
					# a real deadlock: far from the player the vehicle simply disappears, near him it passes through the others
					var d_far: float = _wpos(v["arm"], float(v["s"]), float(v["t"])).distance_squared_to(pp)
					if d_far > 6400.0:
						v["used"] = false
						_free.append(i)
						continue
					v["ghost_all"] = _clock + 4.0
					v["stuck"] = 5.0
			else:
				v["stuck"] = 0.0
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
	if _frame % 4 == 0:
		_update_horns()


func _update_horns() -> void:
	var pp: Vector3 = car.position
	var cands: Array = []
	for i in MAX_V:
		var v: Dictionary = _veh[i]
		if v["used"] and bool(v["horn"]):
			var d2 := _wpos(v["arm"], float(v["s"]), float(v["t"])).distance_squared_to(pp)
			if d2 < 140.0 * 140.0:
				cands.append([d2, i])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var chosen: Array = []
	for k in mini(cands.size(), _horn_players.size()):
		chosen.append(cands[k][1])
	# keep players that already follow a chosen bike, give free players to the new ones
	for k in _horn_players.size():
		var owner: int = _horn_owner[k]
		if owner >= 0 and not chosen.has(owner):
			_horn_players[k].stop()
			_horn_owner[k] = -1
	for vi in chosen:
		var have := -1
		var freek := -1
		for k in _horn_players.size():
			if _horn_owner[k] == vi:
				have = k
			elif _horn_owner[k] < 0 and freek < 0:
				freek = k
		var kk := have if have >= 0 else freek
		if kk < 0:
			continue
		_horn_owner[kk] = vi
		var bv: Dictionary = _veh[vi]
		var ap: AudioStreamPlayer3D = _horn_players[kk]
		if _horn_kind[kk] != bv["type"]:
			_horn_kind[kk] = bv["type"]
			ap.stop()
			ap.stream = _stream_bike if bv["type"] == "bike" else _stream_car
		ap.pitch_scale = float(bv.get("horn_pitch", 1.0))
		ap.volume_db = -4.0 + (-80.0 if horn_vol < 0.005 else linear_to_db(horn_vol / 0.8))
		ap.global_position = _wpos(bv["arm"], float(bv["s"]), float(bv["t"])) + Vector3(0, 1.2, 0)
		if not ap.playing:
			ap.play()


func _build_groups() -> void:
	_groups.clear()
	for v in _veh:
		if v["used"]:
			var key := "%s_%d" % [v["arm"], v["dir"]]
			if not _groups.has(key):
				_groups[key] = []
			_groups[key].append(v)
	# every vehicle bucketed by arm and 10 m cell (bikes look around in all directions)
	_cells.clear()
	for v in _veh:
		if v["used"]:
			var arm_id: String = v["arm"]
			if not _cells.has(arm_id):
				_cells[arm_id] = {}
			var ci := int(floor(float(v["s"]) / 10.0))
			if not _cells[arm_id].has(ci):
				_cells[arm_id][ci] = []
			_cells[arm_id][ci].append(v)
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
	if ds == -1 and vs < J + 30.0:
		var og: Array = _groups.get("%s_1" % OPP[arm], [])
		for o in og:
			var os_ := -float(o["s"])
			var gap1 := (vs - os_) - (float(o["len"]) + vlen) * 0.5
			if gap1 < -0.2 or gap1 >= best_gap:
				continue
			if absf(-float(o["t"]) - vt) > (float(o["wid"]) + float(v["wid"])) * 0.5 + 0.35:
				continue
			best_gap = gap1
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


func _queue_beeps(v: Dictionary, n: int) -> void:
	if int(v["beep_left"]) == 0 and _clock >= float(v["beep_until"]):
		v["beep_left"] = n
		v["beep_next"] = _clock
		v["last_seq"] = _clock


func _auto_logic(v: Dictionary, dt: float) -> void:
	var st: String = v["ast"]
	var arm: String = v["arm"]
	var ds: int = v["dir"]
	if st == "cruise":
		v["ind"] = 0
		if arm != "north" and absf(float(v["s"])) > 45.0 and float(v["v"]) > 2.0 and not bool(v["waiting"]):
			v["pick_cd"] = float(v["pick_cd"]) - dt
			if float(v["pick_cd"]) <= 0.0:
				v["ast"] = "pull"
				v["wait_t"] = 15.0                      # give up after 15 s
				v["v0_saved"] = v["v0"]
				v["v0"] = 0.0
				var lim: Array = ROAD_T[arm][ds]
				var edge := float(lim[1]) - 0.7 if ds < 0 else float(lim[0]) + 0.7
				v["pref"] = edge
				v["lane_t"] = edge
				v["pull_t"] = edge
				v["pref_w"] = 6.0                       # decided: go to the kerb now
				v["lat_w"] = 0.4
				v["ind"] = -1                           # left indicator
	elif st == "pull":
		v["wait_t"] = float(v["wait_t"]) - dt
		if absf(float(v["t"]) - float(v["pull_t"])) < 0.4 and float(v["v"]) < 0.6:
			v["ast"] = "wait"
			v["wait_t"] = _rng.randf_range(5.0, 11.0)
			v["pax"] = not bool(v["pax"])               # passenger gets in / out
			v["ind"] = 0
		elif float(v["wait_t"]) <= 0.0:
			v["ast"] = "cruise"
			v["v0"] = v["v0_saved"]
			v["pref_w"] = 1.6
			v["lat_w"] = 1.2
			v["pick_cd"] = _rng.randf_range(20.0, 60.0)
	elif st == "wait":
		v["wait_t"] = float(v["wait_t"]) - dt
		v["v0"] = 0.0
		if float(v["wait_t"]) <= 0.0:
			# free again: dive back into the traffic through any gap
			v["ast"] = "merge"
			v["merge_t"] = 0.0
			v["merging"] = true
			v["v0"] = v["v0_saved"]
			v["pref"] = v["lane_home"]
			v["lane_t"] = v["lane_home"]
			v["pref_w"] = 6.0
			v["lat_w"] = 0.3
			v["ind"] = 1                                # right indicator
	elif st == "merge":
		v["merge_t"] = float(v["merge_t"]) + dt
		if absf(float(v["t"]) - float(v["lane_home"])) < 0.6 and float(v["v"]) > 2.5 or float(v["merge_t"]) > 14.0:
			v["ast"] = "inline"
			v["merging"] = false
			v["inline_t"] = _rng.randf_range(8.0, 14.0)    # stays in the line for a while, then drifts to the edge again
			v["pref_w"] = 1.6
			v["lat_w"] = 1.2
			v["ind"] = 0
	elif st == "inline":
		v["inline_t"] = float(v["inline_t"]) - dt
		if float(v["inline_t"]) <= 0.0:
			var lim2: Array = ROAD_T[arm][ds]
			var edge2 := float(lim2[1]) - 0.75 if ds < 0 else float(lim2[0]) + 0.75
			v["pref"] = edge2
			v["lane_t"] = edge2
			v["ast"] = "cruise"
			v["pick_cd"] = _rng.randf_range(25.0, 70.0)


func _horn_frame(v: Dictionary) -> void:
	if int(v["beep_left"]) > 0 and _clock >= float(v["beep_next"]):
		v["beep_until"] = _clock + 0.2
		v["beep_next"] = _clock + 0.38
		v["beep_left"] = int(v["beep_left"]) - 1
	v["horn"] = _clock < float(v["beep_until"]) or _clock < float(v["horn_until"])


func _stop_gap(v: Dictionary) -> float:
	# distance to the red stop line / blocked junction for an inbound vehicle, or 1e9 if it may go
	if int(v["dir"]) != -1 or bool(v["jumper"]):
		return 1e9
	var dist := float(v["s"]) - float(v["len"]) * 0.5 - (J + 5.2)
	if dist < -0.5 or dist > 70.0:
		return 1e9
	var axis := _axis(v["arm"])
	var st: Array = world.lights.state_of(axis)
	var vv: float = v["v"]
	if int(st[0]) == 0:
		return dist
	if int(st[0]) == 1:
		return dist if dist >= vv * vv / 8.0 + 1.0 else 1e9
	if dist < 25.0 and _box_blocked(axis):
		return dist
	return 1e9


func _decide_bike(v: Dictionary) -> void:
	var arm: String = v["arm"]
	var ds: int = v["dir"]
	var vs: float = v["s"]
	var vt: float = v["t"]
	var vv: float = v["v"]
	var blen: float = v["len"]
	var bw: float = v["wid"]
	var calm: bool = v["calm"]
	var is_truck: bool = v["type"] == "truck"
	var is_auto: bool = v["type"] == "auto"
	var is_car: bool = v["type"] == "car" or v["type"] == "truck"
	var rash: bool = v["rash"]
	_cur_b = float(v["bb"])
	_cur_react = float(v["react"])
	_cur_margin = 3.0 if is_truck else (2.2 if is_car else (1.8 if is_auto else 1.2))
	_cur_lat = 0.35 if is_truck else ((0.05 if rash else 0.25) if is_car else (0.12 if is_auto else 0.14))
	var tbl: Dictionary = ROAD_T_TRUCK if is_truck else (ROAD_T_CAR if is_car else ROAD_T)
	var lim: Array = tbl[arm][ds]
	var lo_t: float = lim[0]
	var hi_t: float = lim[1]
	var nb := int(ceil((hi_t - lo_t) / BIN))
	var allow := PackedFloat32Array()
	allow.resize(nb)
	allow.fill(99.0)
	var behind_blk := PackedByteArray()
	behind_blk.resize(nb)
	behind_blk.fill(0)
	var kc := clampi(int((vt - lo_t) / BIN), 0, nb - 1)
	var tgt_gap := 1e9
	var tgt_uid := 0
	var beside := false
	var ped_near := false
	var d: Vector3 = _dirs[arm]
	var right := Vector3(-d.z, 0.0, d.x)

	# ---- obstacles: every vehicle on this arm (both directions), the player, walking people ----
	var cm: Dictionary = _cells.get(arm, {})
	var c_a := int(floor((vs - 45.0) / 10.0)) if ds > 0 else int(floor((vs - 70.0) / 10.0))
	var c_b := int(floor((vs + 70.0) / 10.0)) if ds > 0 else int(floor((vs + 45.0) / 10.0))
	for ci in range(c_a, c_b + 1):
		if not cm.has(ci):
			continue
		for o in cm[ci]:
			if o == v:
				continue
			_bike_obstacle(v, o, allow, behind_blk, nb, lo_t, hi_t, kc)
			var same: bool = int(o["dir"]) == ds
			if same and absf(float(o["t"]) - vt) < 2.6 and vv > float(o["v"]) + 0.8:
				var gap := (float(o["s"]) - vs) * float(ds) - (float(o["len"]) + blen) * 0.5
				if gap > -2.0 and gap < 26.0:
					if gap < tgt_gap:
						tgt_gap = gap
						tgt_uid = int(o["uid"])
				elif gap <= -2.0 and gap > -(float(o["len"]) + blen):
					beside = true
	if ds == -1 and vs < J + 30.0:
		var ocm: Dictionary = _cells.get(OPP[arm], {})
		for ci in range(0, 8):
			if not ocm.has(ci):
				continue
			for o in ocm[ci]:
				# vehicles on the opposite arm: leaving ones go my way, arriving ones come head-on at me
				var virt := {"s": -float(o["s"]), "t": -float(o["t"]), "len": o["len"], "wid": o["wid"], "v": o["v"], "dir": -int(o["dir"])}
				_bike_obstacle(v, virt, allow, behind_blk, nb, lo_t, hi_t, kc)
	var pp: Vector3 = car.position
	var pfwd: Vector3 = -car.transform.basis.z
	var pgap := (pp.dot(d) - vs) * float(ds) - (4.0 + blen) * 0.5
	if pgap > -(4.0 + blen) and pgap < 70.0:
		var pvo := maxf(0.0, pfwd.dot(d * float(ds)) * car.speed)
		_bike_block(allow, nb, lo_t, hi_t, pp.dot(right), 1.75, bw, pgap, pvo, true, vv, vt, kc)
		if absf(pp.dot(right) - vt) < 2.6 and vv > pvo + 0.8 and pgap > -2.0 and pgap < 26.0 and pgap < tgt_gap:
			tgt_gap = pgap
			tgt_uid = -1
	if arm == "west" and not _buckets.is_empty():
		var b0 := int(floor(vs / 8.0))
		for k in range(-1, 9):
			var bi := b0 + k * ds
			if not _buckets.has(bi):
				continue
			for pr in _buckets[bi]:
				var prv: Vector2 = pr
				var gp: float = (prv.x - vs) * float(ds) - blen * 0.5 - 0.25
				if gp < -blen or gp > 40.0:
					continue
				_bike_block(allow, nb, lo_t, hi_t, prv.y, 0.5, bw, gp, 0.0, true, vv, vt, kc)
				if absf(prv.y - vt) < 1.6 and gp > 0.0 and gp < 9.0 and vv > 2.5:
					ped_near = true
	# red light / blocked junction: a wall across the whole road
	var sg := _stop_gap(v)
	v["waiting"] = sg < 1e8
	if sg < 1e8:
		var va := -_cur_react * _cur_b + sqrt(_cur_react * _cur_react * _cur_b * _cur_b + 2.0 * _cur_b * maxf(sg - (3.0 if is_truck else (2.0 if is_car else (1.5 if is_auto else 1.0))), 0.0))
		for k in nb:
			allow[k] = minf(allow[k], va)

	# ---- choose a lateral position: fastest path wins, the old choice gets a small bonus ----
	var v0: float = v["v0"]
	var lat_w := 6.0 if calm else 1.2
	var pref_w := 5.0 if calm else 0.5
	if is_car or is_auto:
		lat_w = float(v["lat_w"])
		pref_w = float(v["pref_w"])
	var kspan := 10 if is_car else 6
	var pref_t: float = v["pref"]
	var wrong := absf(vt - pref_t) > 1.6 and not (is_auto and (str(v["ast"]) == "pull" or str(v["ast"]) == "wait" or str(v["ast"]) == "merge"))
	var yielding := wrong and allow[kc] < 0.45 * v0
	if yielding:
		pref_w *= 3.0
		lat_w *= 0.4
	v["yield"] = yielding
	var kb := clampi(int((float(v["bk"]) - lo_t) / BIN), 0, nb - 1)
	var k_min := maxi(0, kc - kspan)
	var k_max := mini(nb - 1, kc + kspan)
	var best_k := kc
	var best_sc := -1e9
	var best_pa := allow[kc]
	for dirk in [1, -1]:
		var run := 99.0
		var k := kc
		while k >= k_min and k <= k_max:
			var dest: float = allow[k]
			var path_min: float = allow[kc]
			if k != kc:
				run = minf(run, allow[k])
				if behind_blk[k] == 1:
					run = 0.0
				path_min = run
				# a lateral move is only allowed when the blocked bins we cross do not force hard braking
				var need := maxf(1.5, 0.6 * vv)
				if is_auto and (str(v["ast"]) == "cruise" or str(v["ast"]) == "inline"):
					need = maxf(6.0, 0.8 * vv)          # autos only overtake with plenty of room
				if allow[kc] < 1.0:
					need = 0.0          # about to be hit / stuck head-on: any escape is better than staying
				if path_min < need:
					k += dirk
					continue
			var tk := lo_t + (float(k) + 0.5) * BIN
			var sc := minf(dest, v0) - lat_w * absf(float(k - kc)) * BIN - pref_w * absf(tk - pref_t)
			if k == kb:
				sc += 0.8
			if sc > best_sc:
				best_sc = sc
				best_k = k
				best_pa = path_min
			k += dirk
	v["bk"] = lo_t + (float(best_k) + 0.5) * BIN
	v["t_target"] = v["bk"]
	var v_target := clampf(minf(best_pa, v0), 0.0, v0)
	# slowing down only because the driver wants a lower speed is gentle; slowing because of an obstacle stays hard
	var maxdec := 3.8 if best_pa >= v0 - 0.01 else 9.0
	if vv > v_target + 0.2:
		v["acc"] = -minf(maxdec, maxf(2.0, (vv - v_target) / 0.35))
	else:
		v["acc"] = clampf((v_target - vv) / 0.6, 0.0, float(v["amax"]))
	v["slow"] = false
	v["dbg"] = [best_pa, v_target, sg, kc, best_k]
	# ---- horn (overtakers only) ----
	# 1) coming up behind a slower vehicle: 2-3 short beeps (once per vehicle)
	# 2) when it is really passing: half of the bikes blow ONE CONTINUOUS horn until the pass is over,
	#    the other half just do beep-beep while passing
	# 3) no room after the beeps -> it follows quietly and waits; the moment it can go, step 2 starts
	var horny: bool = (v["type"] == "bike" and not calm) or (v["type"] == "car" and rash)
	var dtd := _clock - float(v["last_dec"])
	v["last_dec"] = _clock
	if horny:
		var is_b: bool = v["type"] == "bike"
		var master: float = float(horn_cfg["master"])
		var p_beep: float = float(horn_cfg["bike_beep" if is_b else "car_beep"])
		var p_cont: float = float(horn_cfg["bike_cont" if is_b else "car_cont"])
		var passing := beside or (tgt_uid != 0 and tgt_gap < 14.0)
		if tgt_uid != 0 and tgt_gap < 26.0 and int(v["warn_uid"]) != tgt_uid and _clock > float(v["warn_cd"]):
			v["warn_uid"] = tgt_uid
			v["warn_cd"] = _clock + 4.0
			# decide once per overtake what it will sound like: nothing / beep-beep / one continuous horn
			var roll := _rng.randf()
			var mode := 0
			if roll < master * p_cont:
				mode = 2
			elif roll < master * (p_cont + p_beep):
				mode = 1
			v["pass_mode"] = mode
			if mode > 0:
				_queue_beeps(v, 2 + (_rng.randi() % 2))
		if passing:
			var pm := int(v.get("pass_mode", 0))
			if pm == 2:
				v["horn_until"] = _clock + 0.6
			elif pm == 1 and _clock - float(v["last_seq"]) > 3.0:
				_queue_beeps(v, 2)
		if ped_near and _clock > float(v["ped_cd"]):
			v["ped_cd"] = _clock + 4.0
			if _rng.randf() < master * float(horn_cfg["ped"]):
				_queue_beeps(v, 1 + (_rng.randi() % 2))
		if is_car:
			# rash cars honk for nothing while sitting behind somebody (frequency = "needless" slider)
			if tgt_uid != 0 and tgt_gap < 22.0:
				v["tail_t"] = float(v["tail_t"]) + dtd
				if float(v["tail_t"]) > 1.2 and _clock > float(v["tail_cd"]):
					v["tail_cd"] = _clock + 3.0
					if _rng.randf() < master * float(horn_cfg["needless"]):
						_queue_beeps(v, 2)
			else:
				v["tail_t"] = 0.0


func _bike_obstacle(v: Dictionary, o: Dictionary, allow: PackedFloat32Array, behind_blk: PackedByteArray, nb: int, lo_t: float, hi_t: float, kc: int) -> void:
	var ds: int = v["dir"]
	var same: bool = int(o["dir"]) == ds
	if float(v.get("ghost_all", 0.0)) > _clock:
		return          # deadlock breaker: stuck vehicles pass through each other for a moment
	if not same and float(v["ghost"]) > _clock:
		return          # deadlock breaker: head-on bikes slip past each other
	var gap := (float(o["s"]) - float(v["s"])) * float(ds) - (float(o["len"]) + float(v["len"])) * 0.5
	var lsum := float(o["len"]) + float(v["len"])
	if gap > 70.0:
		return
	if gap < -lsum - 0.3:
		# a vehicle BEHIND: do not cut into its lane unless it has room to brake (it may be faster than us)
		var behind := -gap - lsum
		if same and behind < 45.0:
			var vob := float(o["v"])
			var vvb := float(v["v"])
			var needed := 1.5 + 0.5 * vob + 1.0 * maxf(vob - vvb, 0.0)
			if bool(v.get("merging", false)):
				needed = 2.0 + 0.1 * vob          # an auto diving into a tiny gap
			if str(v.get("ast", "")) == "pull":
				needed = 0.0                       # an auto sliding to the kerb does not care who is behind
			if bool(v.get("yield", false)):
				needed *= 0.5                      # stuck in the wrong lane: slip back into the line through a smaller gap
			if behind < needed:
				var e0 := float(o["t"]) - (float(o["wid"]) + float(v["wid"])) * 0.5 - 0.14
				var e1 := float(o["t"]) + (float(o["wid"]) + float(v["wid"])) * 0.5 + 0.14
				if e1 >= lo_t and e0 <= hi_t:
					var k0b := clampi(int(floor((e0 - lo_t) / BIN)), 0, nb - 1)
					var k1b := clampi(int(floor((e1 - lo_t) / BIN)), 0, nb - 1)
					for kb2 in range(k0b, k1b + 1):
						behind_blk[kb2] = 1
		return
	var vo := float(o["v"])
	var bwu := float(v["wid"])
	if gap > 0.0 and float(v.get("plan_w", 0.0)) > 0.0:
		bwu = float(v["plan_w"])          # the nose looks for a gap as wide as the FRONT WHEEL; the wide rear then gets stuck
	_bike_block(allow, nb, lo_t, hi_t, float(o["t"]), float(o["wid"]), bwu, gap, vo, same, float(v["v"]), float(v["t"]), kc)


# blocks the lateral bins covered by an obstacle: beside = no drifting into it; ahead = max speed that still lets the bike stop
func _bike_block(allow: PackedFloat32Array, nb: int, lo_t: float, hi_t: float, ot: float, ow: float, bw: float, gap: float, vo: float, same: bool, vv: float, vt: float, kc: int) -> void:
	var e0 := ot - (ow + bw) * 0.5 - _cur_lat
	var e1 := ot + (ow + bw) * 0.5 + _cur_lat
	if e1 < lo_t or e0 > hi_t:
		return
	var k0 := clampi(int(floor((e0 - lo_t) / BIN)), 0, nb - 1)
	var k1 := clampi(int(floor((e1 - lo_t) / BIN)), 0, nb - 1)
	var va := 0.0
	if gap > 0.0:
		# highest speed from which the bike can still stop in time even if the obstacle brakes hard (6.5 m/s2)
		var g := gap
		var c := 0.0
		if same:
			c = g - _cur_margin + (vo * vo) / (2.0 * 6.5)
		else:
			g = gap * (vv + 0.5) / (vv + vo + 0.5)     # oncoming: both close the gap (a stationary one does not)
			c = g - _cur_margin
		va = -_cur_react * _cur_b + sqrt(_cur_react * _cur_react * _cur_b * _cur_b + 2.0 * _cur_b * maxf(c, 0.0))
	for k in range(k0, k1 + 1):
		# the bike's own bin is only blocked when the obstacle really overlaps it (squeezing past at 0.1 m is allowed)
		if k == kc and absf(ot - vt) >= (ow + bw) * 0.5 + 0.06:
			continue
		allow[k] = minf(allow[k], va)


func _move(v: Dictionary, dt: float) -> void:
	var vv: float = v["v"] + float(v["acc"]) * dt
	if bool(v["slow"]) and vv > 4.0:
		vv = move_toward(vv, 4.0, 3.0 * dt)
	vv = maxf(vv, 0.0)
	v["v"] = vv
	var ds: int = v["dir"]
	var t_old: float = v["t"]
	v["s"] = float(v["s"]) + float(ds) * vv * dt
	# steering: the vehicle turns its heading psi (positive = towards +t) to reach the target lateral position and only moves sideways
	# BECAUSE it moves forward (like a real bike / car / truck), so lane changes are smooth S-curves and not sideways slides
	var typ: String = v["type"]
	var psi_max := 0.55
	var psi_rate := 3.0
	if typ == "truck":
		psi_max = 0.18
		psi_rate = 0.7
	elif typ == "auto":
		psi_max = 0.85
		psi_rate = 3.5
	elif typ == "car":
		psi_max = 0.4 if bool(v["rash"]) else 0.3
		psi_rate = 2.0 if bool(v["rash"]) else 1.4
	var vref := maxf(vv, 1.2)
	var err := float(v["t_target"]) - t_old
	var vl_des := clampf(err * 1.5, -float(v["lat_rate"]), float(v["lat_rate"]))
	var psi_des := asin(clampf(vl_des / vref, -sin(psi_max), sin(psi_max)))
	var psi := move_toward(float(v.get("psi", 0.0)), psi_des, psi_rate * dt)
	var t_new := t_old + vref * sin(psi) * dt
	if (float(v["t_target"]) - t_new) * err < 0.0:
		t_new = float(v["t_target"])
		psi *= 0.5
	v["psi"] = psi
	v["t"] = t_new
	# passing through the chauraha: inbound vehicles continue straight onto the opposite arm
	if ds == -1 and float(v["s"]) < -J:
		var na: String = OPP[v["arm"]]
		v["arm"] = na
		v["dir"] = 1
		v["s"] = -float(v["s"])
		v["t"] = -float(v["t"])
		v["psi"] = -float(v.get("psi", 0.0))
		var lanes: Array = LANES[na]["out"]
		var best := 0
		for i in lanes.size():
			if absf(float(lanes[i]) - float(v["t"])) < absf(float(lanes[best]) - float(v["t"])):
				best = i
		v["lane"] = best
		v["lane_t"] = lanes[best]
		v["t_target"] = lanes[best]
		if v["type"] == "bike":
			var nl: Array = ROAD_T[na][1]
			v["bk"] = clampf(float(v["t"]), float(nl[0]) + 0.3, float(nl[1]) - 0.3)
			v["pref"] = v["bk"] if not v["calm"] else (float(nl[0]) + 0.8 if float(v["t"]) < 0.0 else float(nl[1]) - 0.8)
			v["v0"] = _pick_v0(na, "bike", bool(v["calm"]), false)
		elif v["type"] == "auto":
			var nl2: Array = ROAD_T[na][1]
			v["ast"] = "cruise"
			v["merging"] = false
			v["ind"] = 0
			v["v0"] = _pick_v0(na, "auto", false, false)
			v["v0_saved"] = v["v0"]
			v["lane_home"] = lanes[best]
			var ed: float = float(nl2[0]) + 0.75
			v["pref"] = ed
			v["lane_t"] = ed
			v["pick_cd"] = _rng.randf_range(15.0, 50.0)
		else:
			v["v0"] = _pick_v0(na, str(v["type"]), false, bool(v["rash"]))
			v["pref"] = lanes[best]
			v["bk"] = lanes[best]
	# heading from the movement direction
	var d: Vector3 = _dirs[v["arm"]]
	var right := Vector3(-d.z, 0.0, d.x)
	var psi2 := float(v.get("psi", 0.0))
	var lat := vref * sin(psi2)
	var f := d * float(v["dir"]) * cos(psi2) + right * sin(psi2)
	v["yaw"] = atan2(-f.x, -f.z)
	v["lean"] = lerpf(float(v["lean"]), -clampf(lat * float(ds) * 0.12, -0.3, 0.3), minf(1.0, 8.0 * dt))


func _render() -> void:
	for i in MAX_V:
		var v: Dictionary = _veh[i]
		if not v["used"]:
			if v["shown"]:
				_hide(i)
				v["shown"] = false
				_slot_kind[i] = 0
			continue
		v["shown"] = true
		var pos := _wpos(v["arm"], float(v["s"]), float(v["t"]))
		var yawb := Basis(Vector3.UP, float(v["yaw"]))
		var kind_now := 2 if v["type"] == "bike" else (3 if v["type"] == "truck" else (4 if v["type"] == "auto" else 1))
		if _slot_kind[i] != kind_now:
			_hide(i)
			_slot_kind[i] = kind_now
		if v["type"] == "auto":
			var b4 := yawb * Basis(Vector3(0, 0, 1), float(v["lean"]) * 0.5)
			_mm_abody.set_instance_transform(i, Transform3D(b4 * Basis.from_scale(Vector3(1.35, 0.95, 1.5)), pos + b4 * Vector3(0, 0.85, 0.3)))
			_mm_aroof.set_instance_transform(i, Transform3D(b4 * Basis.from_scale(Vector3(1.45, 0.12, 1.95)), pos + b4 * Vector3(0, 1.8, 0.25)))
			_mm_afront.set_instance_transform(i, Transform3D(b4 * Basis.from_scale(Vector3(0.55, 0.8, 0.75)), pos + b4 * Vector3(0, 0.65, -0.95)))
			_mm_awheel.set_instance_transform(i * 3, Transform3D(b4 * Basis.from_scale(Vector3(0.14, 0.55, 0.55)), pos + b4 * Vector3(0, 0.28, -1.15)))
			_mm_awheel.set_instance_transform(i * 3 + 1, Transform3D(b4 * Basis.from_scale(Vector3(0.14, 0.55, 0.55)), pos + b4 * Vector3(-0.66, 0.28, 0.9)))
			_mm_awheel.set_instance_transform(i * 3 + 2, Transform3D(b4 * Basis.from_scale(Vector3(0.14, 0.55, 0.55)), pos + b4 * Vector3(0.66, 0.28, 0.9)))
			_mm_btorso.set_instance_transform(i, Transform3D(b4 * Basis.from_scale(Vector3(0.40, 0.55, 0.30)), pos + b4 * Vector3(0, 1.35, -0.35)))
			_mm_bhead.set_instance_transform(i, Transform3D(b4 * Basis.from_scale(Vector3(0.24, 0.24, 0.24)), pos + b4 * Vector3(0, 1.72, -0.38)))
			if bool(v["pax"]):
				_mm_ptorso.set_instance_transform(i, Transform3D(b4 * Basis.from_scale(Vector3(0.5, 0.5, 0.3)), pos + b4 * Vector3(0, 1.3, 0.65)))
				_mm_phead.set_instance_transform(i, Transform3D(b4 * Basis.from_scale(Vector3(0.24, 0.24, 0.24)), pos + b4 * Vector3(0, 1.67, 0.62)))
			else:
				var z := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -100, 0))
				_mm_ptorso.set_instance_transform(i, z)
				_mm_phead.set_instance_transform(i, z)
			if int(v["ind"]) != 0 and fmod(_clock, 0.7) < 0.35:
				_mm_aind.set_instance_transform(i, Transform3D(b4 * Basis.from_scale(Vector3(0.16, 0.16, 0.16)), pos + b4 * Vector3(float(v["ind"]) * 0.78, 0.95, -0.9)))
			else:
				_mm_aind.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -100, 0)))
		elif v["type"] == "truck":
			var tl: float = v["len"]
			var tw: float = v["wid"]
			_mm_tcab.set_instance_transform(i, Transform3D(yawb * Basis.from_scale(Vector3(tw * 0.96, 2.3, 2.3)), pos + yawb * Vector3(0, 1.75, -tl * 0.5 + 1.15)))
			_mm_tcargo.set_instance_transform(i, Transform3D(yawb * Basis.from_scale(Vector3(tw, 2.6, tl - 2.9)), pos + yawb * Vector3(0, 2.35, 1.45)))
			_mm_tchassis.set_instance_transform(i, Transform3D(yawb * Basis.from_scale(Vector3(tw * 0.9, 0.5, tl)), pos + Vector3(0, 0.75, 0)))
		elif v["type"] == "bike":
			var b := yawb * Basis(Vector3(0, 0, 1), float(v["lean"]))
			_mm_bframe.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(0.28, 0.5, 1.7)), pos + b * Vector3(0, 0.55, 0)))
			_mm_bwheel.set_instance_transform(i * 2, Transform3D(b * Basis.from_scale(Vector3(0.12, 0.62, 0.62)), pos + b * Vector3(0, 0.31, -0.68)))
			_mm_bwheel.set_instance_transform(i * 2 + 1, Transform3D(b * Basis.from_scale(Vector3(0.12, 0.62, 0.62)), pos + b * Vector3(0, 0.31, 0.68)))
			_mm_btorso.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(0.42, 0.62, 0.30)), pos + b * Vector3(0, 1.18, 0.12)))
			_mm_bhead.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(0.25, 0.25, 0.25)), pos + b * Vector3(0, 1.66, 0.02)))
		else:
			var ln: float = v["len"]
			var wd: float = v["wid"]
			_mm_body.set_instance_transform(i, Transform3D(yawb * Basis.from_scale(Vector3(wd, 0.75, ln)), pos + Vector3(0, 0.62, 0)))
			_mm_cab.set_instance_transform(i, Transform3D(yawb * Basis.from_scale(Vector3(wd * 0.92, 0.55, ln * 0.5)), pos + yawb * Vector3(0, 1.25, ln * 0.08)))
