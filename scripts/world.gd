extends Node3D
# Phase 1A test map. Chauraha (4-way junction) at the origin with four arms:
#   North (-Z): 4-lane divided highway        East (+X): narrow 1.5-lane road, no markings
#   South (+Z): 2-lane road, dashed centre    West (-X): market road (2-lane + footpaths)
# Traffic keeps LEFT (India).
# Arm coordinates: s = distance outward from the centre, t = sideways offset
# (t > 0 = right-hand side when looking outward). The lane coming INTO the centre is t > 0.

const MeshBuilder = preload("res://scripts/mesh_builder.gd")
const SignalsScript = preload("res://scripts/signals.gd")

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
const PALETTE := [
	Color(0.93, 0.80, 0.45), Color(0.90, 0.55, 0.55), Color(0.55, 0.75, 0.85), Color(0.60, 0.80, 0.65),
	Color(0.95, 0.65, 0.35), Color(0.85, 0.82, 0.72), Color(0.75, 0.60, 0.80), Color(0.88, 0.88, 0.85),
]
const SKIN := [Color(0.86, 0.66, 0.50), Color(0.72, 0.52, 0.36), Color(0.58, 0.40, 0.28)]
const SHIRTS := [
	Color(0.90, 0.20, 0.20), Color(0.20, 0.40, 0.85), Color(0.95, 0.85, 0.25), Color(0.25, 0.65, 0.35), Color(0.95, 0.95, 0.92),
	Color(0.90, 0.50, 0.15), Color(0.60, 0.25, 0.70), Color(0.20, 0.20, 0.25), Color(0.85, 0.45, 0.60),
]
const PANTS := [Color(0.12, 0.12, 0.20), Color(0.25, 0.22, 0.18), Color(0.30, 0.30, 0.35), Color(0.15, 0.20, 0.35), Color(0.90, 0.90, 0.88)]
const SHOP_COLORS := [
	Color(0.85, 0.15, 0.15), Color(0.15, 0.35, 0.75), Color(0.10, 0.55, 0.25),
	Color(0.95, 0.55, 0.10), Color(0.95, 0.85, 0.20), Color(0.60, 0.15, 0.55),
]

var arms: Array = []
var spots: Array = []
var potholes: Array = []      # {x, z, r, d} in world coords (narrow road runs along +X)
var lights = null
var _sun: DirectionalLight3D
var _sky_mat: ProceduralSkyMaterial
var _env: Environment
var stalls: Array = []        # thele positions {s, t, side} on the market road (for pedestrian AI later)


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

	var props = MeshBuilder.new()
	_highway_props(props, _arm("north"))
	_market_poles(props, _arm("west"))
	_km_posts(props)
	_highway_board(props)
	var pmi := MeshInstance3D.new()
	pmi.mesh = props.build()
	add_child(pmi)
	_market_buildings(_arm("west"))

	lights = SignalsScript.new()
	add_child(lights)
	lights.build(self)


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


func _disc(b, cx: float, cz: float, r: float, y: float, col: Color) -> void:
	var c := Vector3(cx, y, cz)
	for i in 8:
		var a0 := TAU * float(i) / 8.0
		var a1 := TAU * float(i + 1) / 8.0
		var p0 := Vector3(cx + cos(a0) * r, y, cz + sin(a0) * r)
		var p1 := Vector3(cx + cos(a1) * r, y, cz + sin(a1) * r)
		b.quad(c, p0, p1, c, Vector3.UP, col)


func _wall(b, d: Vector3, s0: float, s1: float, t: float, y0: float, y1: float, col: Color, n: Vector3) -> void:
	b.quad(_p(d, s0, t, y0), _p(d, s1, t, y0), _p(d, s1, t, y1), _p(d, s0, t, y1), n, col)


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
	# a few potholes (visual patch here; the bump itself comes from surface_offset())
	var ps := s0 + 45.0
	while ps < s1 - 40.0:
		var cluster := 1 + (1 if rng.randf() < 0.3 else 0) + (1 if rng.randf() < 0.1 else 0)
		for k in cluster:
			var pr := rng.randf_range(0.35, 0.8)
			var pz := rng.randf_range(-1.9, 1.5)
			var px := ps + rng.randf_range(0.0, 4.0)
			var pd := rng.randf_range(0.07, 0.14)
			potholes.append({"x": px, "z": pz, "r": pr, "d": pd})
			_disc(b, px, pz, pr * 1.5, 0.020, Color(0.40, 0.37, 0.31))
			_disc(b, px, pz, pr, 0.024, Color(0.03, 0.03, 0.04))
		ps += rng.randf_range(25.0, 70.0)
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


# ---------- props: street lights, poles, km posts ----------

func _highway_props(b, a: Dictionary) -> void:
	var d: Vector3 = a["dir"]
	var s0 := J
	var s1 := J + float(a["len"])
	var pole_col := Color(0.55, 0.55, 0.58)
	var lamp := Color(0.95, 0.93, 0.75)
	var s := s0 + 60.0
	while s < s1 - 80.0:
		_block(b, d, s - 0.12, s + 0.12, -0.12, 0.12, 0.25, 9.0, pole_col, pole_col)
		_block(b, d, s - 0.08, s + 0.08, 0.0, 3.2, 8.7, 8.85, pole_col, pole_col)
		_block(b, d, s - 0.08, s + 0.08, -3.2, 0.0, 8.7, 8.85, pole_col, pole_col)
		_block(b, d, s - 0.25, s + 0.25, 2.8, 3.4, 8.45, 8.7, lamp, lamp)
		_block(b, d, s - 0.25, s + 0.25, -3.4, -2.8, 8.45, 8.7, lamp, lamp)
		s += 60.0


func _market_poles(b, a: Dictionary) -> void:
	var d: Vector3 = a["dir"]
	var col := Color(0.42, 0.42, 0.44)
	var s := J + 30.0
	while s < J + 1060.0:
		for side in [-1.0, 1.0]:
			var t: float = 4.2 * side
			_block(b, d, s - 0.11, s + 0.11, t - 0.11, t + 0.11, 0.0, 7.5, col, col)
			_block(b, d, s - 0.06, s + 0.06, t - 0.9, t + 0.9, 7.2, 7.35, col, col)
		s += 35.0


func _km_posts(b) -> void:
	for a in arms:
		var d: Vector3 = a["dir"]
		var n := int(float(a["len"]) / 500.0)
		var t := float(a["half"]) + 1.2
		if a["id"] == "west":
			t = 8.0
		for k in range(1, n + 1):
			var s := J + 500.0 * float(k)
			_block(b, d, s - 0.1, s + 0.1, t - 0.25, t + 0.25, 0.0, 1.2, Color(0.95, 0.95, 0.92), Color(0.8, 0.1, 0.1))
			var lb := Label3D.new()
			lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lb.text = "%.1f km" % (0.5 * float(k))
			lb.font_size = 96
			lb.pixel_size = 0.012
			lb.outline_size = 14
			lb.position = _p(d, s, t, 2.2)
			add_child(lb)


# ---------- the big highway board: 'Bakra / Rihaan Road' with an arrow ----------

func _highway_board(b) -> void:
	var cx := -13.0                 # left of the outbound carriageway, on the dirt verge
	var z := -(J + 900.0)           # 900 m from the chauraha
	var grey := Color(0.55, 0.55, 0.58)
	b.box(Vector3(cx - 3.8, 3.6, z), Vector3(0.35, 7.2, 0.35), grey)
	b.box(Vector3(cx + 3.8, 3.6, z), Vector3(0.35, 7.2, 0.35), grey)
	b.box(Vector3(cx, 5.4, z), Vector3(10.0, 3.6, 0.3), Color(0.04, 0.38, 0.20))
	var zf := z + 0.17              # just in front of the board (it faces the traffic driving outwards, towards -Z)
	var white := Color(0.97, 0.97, 0.95)
	var y0 := 5.4 - 1.8
	var y1 := 5.4 + 1.8
	b.quad(Vector3(cx - 4.8, y1 - 0.15, zf), Vector3(cx + 4.8, y1 - 0.15, zf), Vector3(cx + 4.8, y1 - 0.30, zf), Vector3(cx - 4.8, y1 - 0.30, zf), Vector3.BACK, white)
	b.quad(Vector3(cx - 4.8, y0 + 0.30, zf), Vector3(cx + 4.8, y0 + 0.30, zf), Vector3(cx + 4.8, y0 + 0.15, zf), Vector3(cx - 4.8, y0 + 0.15, zf), Vector3.BACK, white)
	# arrow pointing right: shaft + head
	var ay := 5.4
	b.quad(Vector3(cx + 2.0, ay + 0.25, zf), Vector3(cx + 3.6, ay + 0.25, zf), Vector3(cx + 3.6, ay - 0.25, zf), Vector3(cx + 2.0, ay - 0.25, zf), Vector3.BACK, white)
	b.quad(Vector3(cx + 3.5, ay + 0.95, zf), Vector3(cx + 4.55, ay, zf), Vector3(cx + 3.5, ay - 0.95, zf), Vector3(cx + 3.5, ay - 0.95, zf), Vector3.BACK, white)
	var lb := Label3D.new()
	lb.text = "BAKRA / RIHAAN\nROAD"
	lb.font_size = 64
	lb.pixel_size = 0.0125
	lb.outline_size = 6
	lb.modulate = Color(1, 1, 1)
	lb.position = Vector3(cx - 1.4, 5.4, zf + 0.02)
	add_child(lb)


# ---------- market buildings ----------

func _market_buildings(a: Dictionary) -> void:
	var d: Vector3 = a["dir"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var s_start := J + 16.0
	var s_end := J + 1060.0
	var chunk_len := 120.0
	var chunks := {}
	for side in [-1.0, 1.0]:
		var s := s_start
		while s < s_end:
			var w := rng.randf_range(5.0, 11.0)
			var ci := int((s - s_start) / chunk_len)
			if not chunks.has(ci):
				chunks[ci] = MeshBuilder.new()
			_building(chunks[ci], d, side, s, w, rng)
			var roll := rng.randf()
			if roll < 0.7:
				s += w
			elif roll < 0.92:
				s += w + rng.randf_range(0.8, 2.5)
			else:
				s += w + rng.randf_range(3.0, 4.5)
	_market_stalls(chunks, d, s_start, chunk_len)
	for ci in chunks:
		var mi := MeshInstance3D.new()
		mi.mesh = chunks[ci].build()
		add_child(mi)


func _building(b, d: Vector3, side: float, s: float, w: float, rng: RandomNumberGenerator) -> void:
	var front := 7.0
	var depth := rng.randf_range(10.0, 14.0)
	var floors := 2 + int(rng.randf() * 3.99)
	var h := 3.8 + float(floors - 1) * 3.2
	var base: Color = PALETTE[rng.randi() % PALETTE.size()]
	var shade := rng.randf_range(0.85, 1.0)
	var wall := Color(base.r * shade, base.g * shade, base.b * shade)
	var ft := side * front
	var toward := -side * Vector3(-d.z, 0.0, d.x)
	_block(b, d, s, s + w, ft, side * (front + depth), 0.0, h, wall, Color(0.45, 0.43, 0.40))
	# shop opening: dark open shop or grey shutter
	if rng.randf() < 0.55:
		_wall(b, d, s + 0.5, s + w - 0.5, ft - side * 0.03, 0.0, 2.6, Color(0.09, 0.08, 0.08), toward)
	else:
		_wall(b, d, s + 0.5, s + w - 0.5, ft - side * 0.03, 0.0, 2.6, Color(0.50, 0.52, 0.55), toward)
	# awning over the footpath and signboard
	var shop_col: Color = SHOP_COLORS[rng.randi() % SHOP_COLORS.size()]
	_block(b, d, s + 0.3, s + w - 0.3, side * (front - 1.4), ft, 2.7, 2.85, shop_col, shop_col)
	var sign_col: Color = SHOP_COLORS[rng.randi() % SHOP_COLORS.size()]
	_block(b, d, s + 0.5, s + w - 0.5, side * (front - 0.15), ft, 3.0, 3.7, sign_col, sign_col)
	# upper floors: windows, some balconies
	for f in range(1, floors):
		var y_floor := 3.8 + float(f - 1) * 3.2
		var nwin := maxi(1, int(w / 2.6))
		var spacing := w / float(nwin)
		for k in nwin:
			var ws := s + spacing * (float(k) + 0.5) - 0.5
			_wall(b, d, ws, ws + 1.0, ft - side * 0.03, y_floor + 0.8, y_floor + 2.1, Color(0.13, 0.18, 0.27), toward)
		if rng.randf() < 0.3:
			_block(b, d, s + 0.4, s + w - 0.4, side * (front - 0.8), ft, y_floor, y_floor + 0.12, CONCRETE, CONCRETE)
	# water tank on some roofs, hoarding on a few
	if rng.randf() < 0.5:
		_block(b, d, s + 1.0, s + 2.4, side * (front + 2.0), side * (front + 3.4), h, h + 1.1, Color(0.10, 0.10, 0.12), Color(0.10, 0.10, 0.12))
	if rng.randf() < 0.15:
		var hc: Color = SHOP_COLORS[rng.randi() % SHOP_COLORS.size()]
		_block(b, d, s + 0.5, s + w - 0.5, side * (front + 0.4), side * (front + 0.6), h, h + 2.6, hc, hc)


# ---------- thele (handcarts) and crowds on the market footpaths ----------

func _market_stalls(chunks: Dictionary, d: Vector3, s_start: float, chunk_len: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55
	for side in [-1.0, 1.0]:
		var s := J + 34.0 + rng.randf_range(0.0, 6.0)
		while s < J + 1040.0:
			var ss := s
			var pole_gap := fmod(ss - (J + 30.0), 35.0)
			if pole_gap < 1.4 or pole_gap > 33.6:
				ss += 2.2
			var ci := int((ss - s_start) / chunk_len)
			if not chunks.has(ci):
				chunks[ci] = MeshBuilder.new()
			var b = chunks[ci]
			var tc: float = 5.3 * side
			_thela(b, d, ss, tc, 0.15, rng)
			stalls.append({"s": ss, "t": tc, "side": side})
			var n := 4 + int(rng.randf() * 6.0)
			for i in n:
				var r := rng.randf()
				var px := ss + rng.randf_range(-1.6, 1.6)
				var pt: float
				var py := 0.15
				if r < 0.45:
					pt = side * rng.randf_range(3.7, 4.5)          # customers in front of the stall
				elif r < 0.70:
					pt = side * rng.randf_range(2.7, 3.4)          # spilling onto the road edge
					py = 0.0
				elif r < 0.85:
					pt = side * rng.randf_range(6.0, 6.3)          # vendor / helper behind
				else:
					pt = side * rng.randf_range(4.6, 6.2)          # beside the cart
					px = ss + (rng.randf_range(1.5, 2.6) if rng.randf() < 0.5 else -rng.randf_range(1.5, 2.6))
				_person(b, d, px, pt, py, rng)
			s += rng.randf_range(7.0, 18.0)


func _person(b, d: Vector3, s: float, t: float, y: float, rng: RandomNumberGenerator) -> void:
	var hgt := rng.randf_range(1.55, 1.82)
	var skin: Color = SKIN[rng.randi() % SKIN.size()]
	var top: Color = SHIRTS[rng.randi() % SHIRTS.size()]
	var hh := 0.23
	var leg_h := hgt * 0.5
	var torso_top := hgt - hh
	if rng.randf() < 0.25:
		_block(b, d, s - 0.22, s + 0.22, t - 0.17, t + 0.17, y + 0.08, y + torso_top, top, top)
	else:
		var pants: Color = PANTS[rng.randi() % PANTS.size()]
		_block(b, d, s - 0.17, s + 0.17, t - 0.12, t + 0.12, y, y + leg_h, pants, pants)
		_block(b, d, s - 0.21, s + 0.21, t - 0.15, t + 0.15, y + leg_h, y + torso_top, top, top)
	_block(b, d, s - 0.11, s + 0.11, t - 0.11, t + 0.11, y + torso_top, y + hgt, skin, Color(0.10, 0.08, 0.06))


func _thela(b, d: Vector3, s: float, tc: float, y: float, rng: RandomNumberGenerator) -> void:
	var wood := Color(0.42, 0.28, 0.14)
	var dark := Color(0.08, 0.08, 0.09)
	_block(b, d, s - 0.9, s + 0.9, tc - 0.55, tc + 0.55, y + 0.55, y + 0.68, wood, wood)
	for sd in [-1.0, 1.0]:
		var wt: float = tc + sd * 0.58
		_block(b, d, s - 0.28, s + 0.28, wt - 0.05, wt + 0.05, y, y + 0.56, dark, dark)
	_block(b, d, s + 0.9, s + 1.9, tc - 0.45, tc - 0.38, y + 0.62, y + 0.70, wood, wood)
	_block(b, d, s + 0.9, s + 1.9, tc + 0.38, tc + 0.45, y + 0.62, y + 0.70, wood, wood)
	var kind := rng.randi() % 5
	var gc := [Color(0.85, 0.12, 0.10), Color(0.95, 0.80, 0.15), Color(0.30, 0.65, 0.20), Color(0.95, 0.50, 0.10), Color(0.55, 0.15, 0.55)]
	if kind == 0 or kind == 1:
		# fruit / vegetable piles
		for i in 3:
			var c1: Color = gc[rng.randi() % gc.size()]
			_block(b, d, s - 0.85 + 0.6 * float(i), s - 0.35 + 0.6 * float(i), tc - 0.45, tc + 0.45, y + 0.68, y + 0.92 + rng.randf() * 0.15, c1, c1)
	elif kind == 2:
		# food cart: glass cabinet, gas cylinder, steel pot
		_block(b, d, s - 0.8, s + 0.2, tc - 0.45, tc + 0.45, y + 0.68, y + 1.45, Color(0.80, 0.90, 0.95), Color(0.85, 0.95, 1.0))
		_block(b, d, s + 0.35, s + 0.65, tc - 0.15, tc + 0.15, y + 0.68, y + 1.15, Color(0.85, 0.15, 0.12), Color(0.85, 0.15, 0.12))
		_block(b, d, s + 0.1, s + 0.55, tc + 0.1, tc + 0.45, y + 0.68, y + 0.95, Color(0.7, 0.7, 0.72), Color(0.7, 0.7, 0.72))
	elif kind == 3:
		# clothes cart: colourful hanging pieces
		for i in 4:
			var c2: Color = gc[rng.randi() % gc.size()]
			_block(b, d, s - 0.85 + 0.45 * float(i), s - 0.5 + 0.45 * float(i), tc - 0.3, tc - 0.25, y + 0.95, y + 1.9, c2, c2)
		_block(b, d, s - 0.9, s + 0.9, tc - 0.32, tc - 0.22, y + 1.9, y + 1.95, Color(0.3, 0.3, 0.3), Color(0.3, 0.3, 0.3))
	else:
		# tea / snack cart: kettle, stove, small items
		_block(b, d, s - 0.4, s + 0.1, tc - 0.25, tc + 0.25, y + 0.68, y + 1.05, Color(0.75, 0.75, 0.78), Color(0.8, 0.8, 0.82))
		_block(b, d, s + 0.3, s + 0.8, tc - 0.3, tc + 0.3, y + 0.68, y + 0.88, Color(0.2, 0.2, 0.22), Color(0.2, 0.2, 0.22))
		_block(b, d, s - 0.85, s - 0.55, tc - 0.3, tc + 0.3, y + 0.68, y + 1.0, Color(0.9, 0.85, 0.7), Color(0.9, 0.85, 0.7))
	if rng.randf() < 0.65:
		var uc: Color = SHOP_COLORS[rng.randi() % SHOP_COLORS.size()]
		_block(b, d, s - 0.04, s + 0.04, tc - 0.04, tc + 0.04, y + 0.68, y + 2.2, Color(0.30, 0.30, 0.30), Color(0.30, 0.30, 0.30))
		_block(b, d, s - 1.2, s + 1.2, tc - 1.15, tc + 1.15, y + 2.2, y + 2.28, uc, uc)


# ---------- rough narrow road ----------

# Height of the road surface under a world point (0 = flat). Only the narrow east road is rough:
# gentle undulation + a few potholes (negative values). Used by the player car's suspension.
func surface_offset(p: Vector3) -> float:
	if p.x < J or p.x > J + 1800.0 or absf(p.z) > 3.2:
		return 0.0
	var fade := clampf((p.x - J) / 25.0, 0.0, 1.0)
	var h := 0.018 * sin(p.x * 0.9 + p.z * 0.4) + 0.010 * sin(p.x * 2.1 - p.z * 0.9 + 1.3) + 0.006 * sin(p.x * 4.3 + p.z * 1.7)
	h *= fade
	for ph in potholes:
		var r: float = ph["r"]
		var dx: float = p.x - float(ph["x"])
		if absf(dx) > r:
			continue
		var dz: float = p.z - float(ph["z"])
		var dist := sqrt(dx * dx + dz * dz)
		if dist < r:
			var k := dist / r
			h -= float(ph["d"]) * (1.0 - k * k)
	return h


# ---------- sky, light, fog ----------

func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_energy = 1.15
	add_child(sun)
	_sun = sun
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.28, 0.50, 0.85)
	sky_mat.sky_horizon_color = Color(0.70, 0.80, 0.90)
	sky_mat.ground_horizon_color = Color(0.70, 0.75, 0.80)
	sky_mat.ground_bottom_color = Color(0.45, 0.50, 0.45)
	_sky_mat = sky_mat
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
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# ---------- test spawn points & road name ----------

func set_night(on: bool) -> void:
	_sun.light_energy = 0.3 if on else 1.15
	_sun.light_color = Color(0.55, 0.65, 1.0) if on else Color.WHITE
	_sky_mat.sky_top_color = Color(0.03, 0.05, 0.16) if on else Color(0.28, 0.50, 0.85)
	_sky_mat.sky_horizon_color = Color(0.10, 0.13, 0.28) if on else Color(0.70, 0.80, 0.90)
	_sky_mat.ground_horizon_color = Color(0.10, 0.13, 0.28) if on else Color(0.70, 0.75, 0.80)
	_sky_mat.ground_bottom_color = Color(0.04, 0.05, 0.10) if on else Color(0.45, 0.50, 0.45)
	_env.ambient_light_energy = 0.5 if on else 0.9
	_env.fog_light_color = Color(0.08, 0.10, 0.20) if on else Color(0.72, 0.80, 0.88)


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
