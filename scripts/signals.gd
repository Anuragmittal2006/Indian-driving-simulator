extends Node3D
# Traffic lights at the chauraha. Axis "ns" = north+south arms, "ew" = east+west arms.
# Cycle (38 s): NS green 14 / yellow 3 / all-red 2, then EW green 14 / yellow 3 / all-red 2.
# Phase 2 traffic AI will read state_for_arm() / remaining_for_arm().

const J := 12.0
const GREEN_T := 14.0
const YELLOW_T := 3.0
const CYCLE := 38.0
const RED := 0
const YELLOW := 1
const GREEN := 2

var clock := 22.0            # start: EW green, NS red (so the player meets a red light)
var _mats := {}
var _heads: Array = []
var _last := {"ns": -1, "ew": -1}


func state_of(axis: String) -> Array:
	var t := clock if axis == "ns" else fmod(clock - 19.0 + CYCLE, CYCLE)
	if t < GREEN_T:
		return [GREEN, GREEN_T - t]
	if t < GREEN_T + YELLOW_T:
		return [YELLOW, GREEN_T + YELLOW_T - t]
	return [RED, CYCLE - t]


func _axis_of(arm_id: String) -> String:
	return "ns" if (arm_id == "north" or arm_id == "south") else "ew"


func state_for_arm(arm_id: String) -> int:
	return state_of(_axis_of(arm_id))[0]


func remaining_for_arm(arm_id: String) -> float:
	return state_of(_axis_of(arm_id))[1]


func _lamp_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.set_meta("c", c)
	return m


func _set_lamp(m: StandardMaterial3D, on: bool) -> void:
	var c: Color = m.get_meta("c")
	if on:
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 4.0
	else:
		m.albedo_color = Color(c.r * 0.15, c.g * 0.15, c.b * 0.15, 1.0)
		m.emission_enabled = false


func _box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


func _solid(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m


func build(w) -> void:
	for axis in ["ns", "ew"]:
		_mats[axis] = [_lamp_mat(Color(1.0, 0.1, 0.05)), _lamp_mat(Color(1.0, 0.75, 0.1)), _lamp_mat(Color(0.1, 1.0, 0.25))]
		for m in _mats[axis]:
			_set_lamp(m, false)
	var pole_t := {"north": 10.2, "east": 3.6, "south": 4.5, "west": 4.6}
	for a in w.arms:
		var id: String = a["id"]
		var d: Vector3 = a["dir"]
		var axis := _axis_of(id)
		_head(w, d, axis, J + 5.0, float(pole_t[id]), 0.0)
		if id == "north":
			_head(w, d, axis, J + 27.0, 0.0, 0.25)   # second head on the median


func _head(w, d: Vector3, axis: String, s: float, t: float, y_base: float) -> void:
	var pole_h := 4.2
	var along_x := absf(d.x) > 0.5
	var pole_mat := _solid(Color(0.45, 0.45, 0.48))
	var black := _solid(Color(0.05, 0.05, 0.06))
	_box(w._p(d, s, t, y_base + pole_h * 0.5), Vector3(0.18, pole_h, 0.18), pole_mat)
	var hc: Vector3 = w._p(d, s, t, y_base + pole_h + 0.1)
	var hsize := Vector3(0.5, 1.9, 0.8) if along_x else Vector3(0.8, 1.9, 0.5)
	_box(hc, hsize, black)
	var lamp_size := Vector3(0.06, 0.5, 0.5) if along_x else Vector3(0.5, 0.5, 0.06)
	var face := hc + d * 0.27
	var mats: Array = _mats[axis]
	# red on top, yellow middle, green bottom
	_box(face + Vector3(0, 0.6, 0), lamp_size, mats[0])
	_box(face, lamp_size, mats[1])
	_box(face + Vector3(0, -0.6, 0), lamp_size, mats[2])
	var lb := Label3D.new()
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.font_size = 120
	lb.pixel_size = 0.011
	lb.outline_size = 18
	lb.position = hc + Vector3(0, 1.6, 0)
	add_child(lb)
	_heads.append({"axis": axis, "label": lb, "last": -1})


func _process(delta: float) -> void:
	clock = fmod(clock + delta, CYCLE)
	for axis in ["ns", "ew"]:
		var st := state_of(axis)
		if st[0] != _last[axis]:
			_last[axis] = st[0]
			var mats: Array = _mats[axis]
			for i in 3:
				_set_lamp(mats[i], i == (0 if st[0] == RED else (1 if st[0] == YELLOW else 2)))
	for h in _heads:
		var st2 := state_of(h["axis"])
		var rem := int(ceil(st2[1]))
		if rem != h["last"]:
			h["last"] = rem
			var lb: Label3D = h["label"]
			lb.text = str(rem)
			lb.modulate = Color(1, 0.25, 0.2) if st2[0] == RED else (Color(1, 0.85, 0.2) if st2[0] == YELLOW else Color(0.3, 1, 0.4))
