extends Node3D
# Phase 1A test map. Chauraha (4-way junction) at the origin with four arms:
#   North (-Z): 4-lane divided highway        East (+X): narrow 1.5-lane road, no markings
#   South (+Z): 2-lane road, dashed centre    West (-X): market road (2-lane + footpaths)
# Traffic keeps LEFT (India).
# Arm coordinates: s = distance outward from the centre, t = sideways offset
# (t > 0 = right-hand side when looking outward). The lane coming INTO the centre is t > 0.

const MeshBuilder = preload("res://scripts/mesh_builder.gd")

const J := 12.0            # junction half size
const MARK_Y := 0.03
const ASPHALT := Color(0.16, 0.16, 0.17)
const ASPHALT_OLD := Color(0.22, 0.21, 0.20)
const SHOULDER := Color(0.34, 0.34, 0.35)
const DIRT := Color(0.50, 0.44, 0.31)
const GROUND := Color(0.45, 0.48, 0.30)
const WHITE := Color(0.93, 0.93, 0.90)
const YELLOW := Color(0.95, 0.76, 0.12)
const CONCRETE := Color(0.62, 0.62, 0.60)
const PLANT := Color(0.20, 0.42, 0.18)
const FOOTPATH := Color(0.58, 0.57, 0.54)

var arms: Array = []
var spots: Array = []


func _init() -> void:
	arms = [
		{"id": "north", "name": "Highway (4-lane, divided)", "dir": Vector3(0, 0, -1), "len": 3000.0, "half": 9.5},
		{"id": "east", "name": "Narrow road (1.5 lane, no markings)", "dir": Vector3(1, 0, 0), "len": 1800.0, "half": 2.5},
		{"id": "south", "name": "2-lane road (dashed centre line)", "dir": Vector3(0, 0, 1), "len": 2500.0, "half": 3.5},
		{"id": "west", "name": "Market road", "dir": Vector3(-1, 0, 0), "len": 1200.0, "half": 6.5},
	]


func _ready() -> void:
	_make_spots()
	_build_environment()
	var b = MeshBuilder.new()
	b.quad(Vector3(-7000, -0.1, -7000), Vector3(7000, -0.1, -7000), Vector3(7000, -0.1, 7000), Vector3(-7000, -0.1, 7000), Vector3.UP, GROUND)
	b.quad(Vector3(-J, 0, -J), Vector3(J, 0, -J), Vector3(J, 0, J), Vector3(-J, 0, J), Vector3.UP, ASPHALT)
	_highway(b, _arm("north"))
	_narrow(b, _arm("east"))
	_two_lane(b, _arm("south"), false)
	_two_lane(b, _arm("west"), true)
	var mi := MeshInstance3D.new()
	mi.mesh = b.build()
	add_child(mi)


# ---------- helpers ----------

func _arm(id: String) -> Dictionary:
	for a in arms:
		if a["id"] == id:
			return a
	return {}


func _p(d: Vector3, s: float, t: float, y: float) -> Vector3:
	var right := Vector3(-d.z, 0.0, d.x)
	return d * s + right * t + Vector3(0.0, y, 0.0)


func _strip(b, d: Vector3, s0: float, s1: float, t0: float, t1: float, y: float, col: Color) -> void:
	b.quad(_p(d, s0, t0, y), _p(d, s1, t0, y), _p(d, s1, t1, y), _p(d, s0, t1, y), Vector3.UP, col)


func _block(b, d: Vector3, s0: float, s1: float, t0: float, t1: float, y0: float, y1: float, col: Color, top_col) -> void:
	var p0 := _p(d, s0, t0, y0)
	var p1 := _p(d, s1, t1, y1)
	var mn := Vector3(minf(p0.x, p1.x), y0, minf(p0.z, p1.z))
	var mx := Vector3(maxf(p0.x, p1.x), y1, maxf(p0.z, p1.z))
	b.box_minmax(mn, mx, col, top_col)


func _dashed(b, d: Vector3, s0: float, s1: float, t: float, w: float, dash: float, gap: float, y: float, col: Color) -> void:
	var s := s0
	while s + dash <= s1:
		_strip(b, d, s, s + dash, t - w * 0.5, t + w * 0.5, y, col)
		s += dash + gap


func _zebra(b, d: Vector3, s0: float, s1: float, t_from: float, t_to: float) -> void:
	var t := t_from
	while t + 0.5 <= t_to:
		_strip(b, d, s0, s1, t, t + 0.5, MARK_Y, WHITE)
		t += 1.0


func _end_cap(b, d: Vector3, s: float, half: float) -> void:
	_strip(b, d, s, s + 30.0, -half, half, 0.0, ASPHALT)
	var t := -half
	var i := 0
	while t < half:
		var col := Color(0.8, 0.1, 0.1) if i % 2 == 0 else WHITE
		_block(b, d, s + 30.0, s + 31.0, t, minf(t + 3.0, half), 0.0, 1.0, col, col)
		t += 3.0
		i += 1


# ---------- the four roads ----------

func _highway(b, a: Dictionary) -> void:
	var d: Vector3 = a["dir"]
	var s0 := J
	var s1 := J + float(a["len"])
	_strip(b, d, s0, s1, -13.0, 13.0, -0.04, DIRT)
	_strip(b, d, s0, s1, -9.5, -8.0, 0.0, SHOULDER)
	_strip(b, d, s0, s1, 8.0, 9.5, 0.0, SHOULDER)
	_strip(b, d, s0, s1, -8.0, 8.0, 0.0, ASPHALT)
	# raised median (ends before the junction so vehicles can cross / turn)
	_block(b, d, s0 + 26.0, s1 - 40.0, -1.0, 1.0, 0.0, 0.25, CONCRETE, PLANT)
	# lane dividers (dashed), edge lines (solid white), median edge lines (solid yellow)
	for t in [-4.5, 4.5]:
		_dashed(b, d, s0 + 10.0, s1 - 10.0, t, 0.15, 3.0, 6.0, MARK_Y, WHITE)
	for t in [-7.8, 7.8]:
		_strip(b, d, s0 + 6.0, s1 - 6.0, t - 0.08, t + 0.08, MARK_Y, WHITE)
	for t in [-1.25, 1.25]:
		_strip(b, d, s0 + 26.0, s1 - 40.0, t - 0.08, t + 0.08, MARK_Y, YELLOW)
	# zebra crossing + stop line (incoming carriageway is t > 0)
	_zebra(b, d, s0 + 0.8, s0 + 3.8, -7.6, -1.4)
	_zebra(b, d, s0 + 0.8, s0 + 3.8, 1.4, 7.6)
	_strip(b, d, s0 + 4.6, s0 + 5.0, 1.0, 7.8, MARK_Y, WHITE)
	_end_cap(b, d, s1, 18.0)


func _narrow(b, a: Dictionary) -> void:
	var d: Vector3 = a["dir"]
	var s0 := J
	var s1 := J + float(a["len"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_strip(b, d, s0, s1, -8.0, 8.0, -0.04, DIRT)
	_strip(b, d, s0, s1, -2.5, 2.5, 0.0, ASPHALT_OLD)
	# worn asphalt: random patches and crumbled edges. NO lane markings on purpose.
	var s := s0 + 12.0
	while s < s1 - 6.0:
		var plen := rng.randf_range(1.2, 4.5)
		var w := rng.randf_range(0.7, 2.2)
		var tc := rng.randf_range(-1.6, 1.6)
		var shade := rng.randf_range(-0.07, 0.05)
		var col := Color(ASPHALT_OLD.r + shade, ASPHALT_OLD.g + shade, ASPHALT_OLD.b + shade)
		_strip(b, d, s, s + plen, tc - w * 0.5, tc + w * 0.5, 0.012, col)
		if rng.randf() < 0.6:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var bite := rng.randf_range(0.25, 0.9)
			var bl := rng.randf_range(1.5, 6.0)
			_strip(b, d, s, s + bl, 2.5 * side - bite * side, 2.5 * side + 0.3 * side, 0.016, DIRT)
		s += rng.randf_range(2.0, 7.0)
	_end_cap(b, d, s1, 6.0)


func _two_lane(b, a: Dictionary, market: bool) -> void:
	var d: Vector3 = a["dir"]
	var s0 := J
	var s1 := J + float(a["len"])
	_strip(b, d, s0, s1, -10.0, 10.0, -0.04, DIRT)
	_strip(b, d, s0, s1, -3.5, 3.5, 0.0, ASPHALT)
	_dashed(b, d, s0 + 10.0, s1 - 10.0, 0.0, 0.15, 3.0, 6.0, MARK_Y, WHITE)
	for t in [-3.25, 3.25]:
		_strip(b, d, s0 + 6.0, s1 - 6.0, t - 0.07, t + 0.07, MARK_Y, WHITE)
	_zebra(b, d, s0 + 0.8, s0 + 3.8, -3.3, 3.3)
	_strip(b, d, s0 + 4.6, s0 + 5.0, 0.2, 3.3, MARK_Y, WHITE)
	if market:
		for side in [-1.0, 1.0]:
			_block(b, d, s0 + 14.0, s1 - 100.0, 3.5 * side, 6.5 * side, 0.0, 0.15, Color(0.45, 0.44, 0.42), FOOTPATH)
	_end_cap(b, d, s1, 12.0)


# ---------- sky, light, fog ----------

func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_energy = 1.15
	add_child(sun)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.28, 0.50, 0.85)
	sky_mat.sky_horizon_color = Color(0.70, 0.80, 0.90)
	sky_mat.ground_horizon_color = Color(0.70, 0.75, 0.80)
	sky_mat.ground_bottom_color = Color(0.45, 0.50, 0.45)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.80, 0.88)
	env.fog_density = 0.0006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# ---------- test spawn points & road name ----------

func _make_spots() -> void:
	spots = [
		_spot("2-lane road towards chauraha", "south", 250.0, 1.75, true),
		_spot("Highway outward (speed test)", "north", 60.0, -2.75, false),
		_spot("Highway inward", "north", 2900.0, 2.75, true),
		_spot("Narrow road outward", "east", 60.0, -1.0, false),
		_spot("Market road outward", "west", 60.0, -1.75, false),
		_spot("Chauraha approach", "south", 45.0, 1.75, true),
	]


func _spot(label: String, id: String, s: float, t: float, inward: bool) -> Dictionary:
	var a := _arm(id)
	var d: Vector3 = a["dir"]
	var pos := _p(d, s, t, 0.0)
	var f := -d if inward else d
	var yaw := atan2(-f.x, -f.z)
	return {"name": label, "transform": Transform3D(Basis(Vector3.UP, yaw), pos)}


func zone_name(p: Vector3) -> String:
	if absf(p.x) < J and absf(p.z) < J:
		return "Chauraha (4-way junction)"
	for a in arms:
		var d: Vector3 = a["dir"]
		var s := p.dot(d)
		var t := p.dot(Vector3(-d.z, 0.0, d.x))
		if s >= J and s <= J + float(a["len"]) + 40.0 and absf(t) <= float(a["half"]) + 6.0:
			return a["name"]
	return "Off road"
