extends Node3D
# Arcade player car (kinematic bicycle model). Right-hand-drive hatchback look.
# Controls set by main.gd: throttle 0..1, brake 0..1, steer_input -1..1 (right = +1).

const MeshBuilder = preload("res://scripts/mesh_builder.gd")

const WHEELBASE := 2.5
const MAX_STEER := 0.55        # rad at standstill
const V_MAX := 55.0            # m/s (~198 km/h)
const V_REV_MAX := 6.0
const ENGINE_ACCEL := 4.2      # m/s2 at low speed
const BRAKE_DECEL := 9.5
const REVERSE_ACCEL := 2.5
const ROLL_RES := 0.35
const DRAG := 0.0011
const GRIP_AY := 9.5           # max lateral accel (m/s2) -> limits steering at speed

var throttle := 0.0
var brake := 0.0
var steer_input := 0.0

var speed := 0.0               # m/s, negative = reversing
var steer := 0.0               # smoothed -1..1
var steer_angle := 0.0
var accel_now := 0.0
var yaw_rate := 0.0
var _hold := 0.0

var world = null               # set by main.gd; provides surface_offset(pos) for potholes
var _y := 0.0                  # suspension bounce state (height, pothole pitch, pothole roll)
var _vy := 0.0
var _gp := 0.0
var _gpv := 0.0
var _gr := 0.0
var _grv := 0.0
var _acc_pitch := 0.0
var _acc_roll := 0.0
var _wheel_h := [0.0, 0.0, 0.0, 0.0]
const WHEEL_POS := [Vector3(-0.8, 0.0, -1.25), Vector3(0.8, 0.0, -1.25), Vector3(-0.8, 0.0, 1.25), Vector3(0.8, 0.0, 1.25)]

var body: Node3D
var cabin_group: Node3D
var front_pivots: Array = []
var tail_mat: StandardMaterial3D
var headlight: SpotLight3D


func _ready() -> void:
	_build_visuals()


func reset_motion() -> void:
	speed = 0.0
	steer = 0.0
	steer_angle = 0.0
	accel_now = 0.0
	yaw_rate = 0.0
	_hold = 0.0
	_y = 0.0
	_vy = 0.0
	_gp = 0.0
	_gpv = 0.0
	_gr = 0.0
	_grv = 0.0
	_acc_pitch = 0.0
	_acc_roll = 0.0
	_wheel_h = [0.0, 0.0, 0.0, 0.0]
	if body:
		body.rotation = Vector3.ZERO
		body.position = Vector3.ZERO


func on_hit() -> void:
	speed *= 0.55
	_vy -= 1.2


func set_headlights(on: bool) -> void:
	if headlight:
		headlight.visible = on


func set_driver_view(on: bool) -> void:
	if cabin_group:
		cabin_group.visible = not on


func driver_view_transform() -> Transform3D:
	var by := 0.0
	var bx := 0.0
	if body:
		by = body.position.y
		bx = body.rotation.x * 0.7
	return global_transform * Transform3D(Basis(Vector3.RIGHT, bx), Vector3(0.4, 1.2 + by, -0.1))


func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_step(dt)
	_update_visuals(dt)


func _step(dt: float) -> void:
	var rate := 2.6 if absf(steer_input) > 0.01 else 4.5
	steer = move_toward(steer, steer_input, rate * dt)

	var v := speed
	var a := 0.0
	if brake > 0.01 and absf(v) < 0.3:
		_hold += dt
	elif brake < 0.01 or v > 0.3:
		_hold = 0.0

	if throttle > 0.01:
		if v > -0.3:
			var f := clampf(v / V_MAX, 0.0, 1.0)
			a += ENGINE_ACCEL * throttle * (1.0 - pow(f, 1.5))
		else:
			a += BRAKE_DECEL * throttle
	if brake > 0.01:
		if v > 0.3:
			a -= BRAKE_DECEL * brake
		elif throttle < 0.01 and (v < -0.1 or _hold >= 0.4):
			a -= REVERSE_ACCEL * brake

	v += a * dt
	var res := ROLL_RES + DRAG * v * v
	if brake < 0.01 and throttle < 0.01:
		res += 0.5
	v = move_toward(v, 0.0, res * dt)
	v = clampf(v, -V_REV_MAX, V_MAX)

	var lim := atan(GRIP_AY * WHEELBASE / maxf(v * v, 0.01))
	steer_angle = steer * minf(MAX_STEER, lim)
	yaw_rate = -v / WHEELBASE * tan(steer_angle)
	rotation.y += yaw_rate * dt
	position += -transform.basis.z * v * dt

	accel_now = a
	speed = v
	_sample_ground(dt)


func _sample_ground(dt: float) -> void:
	if world == null:
		return
	var prev := _wheel_h.duplicate()
	for i in 4:
		var wp: Vector3 = global_transform * WHEEL_POS[i]
		var h: float = world.surface_offset(wp)
		_wheel_h[i] = h
		if h < -0.05 and float(prev[i]) >= -0.05:
			_pothole_hit(-h)
	var gf := (float(_wheel_h[0]) + float(_wheel_h[1])) * 0.5
	var gb := (float(_wheel_h[2]) + float(_wheel_h[3])) * 0.5
	var gl := (float(_wheel_h[0]) + float(_wheel_h[2])) * 0.5
	var gr := (float(_wheel_h[1]) + float(_wheel_h[3])) * 0.5
	var t_y := (gf + gb) * 0.5 * 0.9
	var t_p := atan((gf - gb) / WHEELBASE) * 0.9
	var t_r := atan((gr - gl) / 1.6) * 0.9
	_vy += (150.0 * (t_y - _y) - 10.0 * _vy) * dt
	_y += _vy * dt
	_gpv += (150.0 * (t_p - _gp) - 10.0 * _gpv) * dt
	_gp += _gpv * dt
	_grv += (150.0 * (t_r - _gr) - 10.0 * _grv) * dt
	_gr += _grv * dt


func _pothole_hit(depth: float) -> void:
	var sev := clampf(depth / 0.12, 0.3, 1.2)
	var vabs := absf(speed)
	if vabs > 2.0:
		speed -= signf(speed) * minf(vabs * 0.05, 1.5) * sev
		rotation.y += randf_range(-1.0, 1.0) * 0.015 * sev * clampf(vabs / 15.0, 0.0, 1.5)
	_vy -= 0.6 * sev * clampf(vabs / 10.0, 0.3, 1.5)


func _update_visuals(dt: float) -> void:
	if body == null:
		return
	var k := minf(1.0, 6.0 * dt)
	var pitch_t := clampf(accel_now * 0.006, -0.06, 0.05)
	var roll_t := clampf(-yaw_rate * speed * 0.004, -0.07, 0.07)
	_acc_pitch = lerpf(_acc_pitch, pitch_t, k)
	_acc_roll = lerpf(_acc_roll, roll_t, k)
	body.rotation.x = _acc_pitch + _gp
	body.rotation.z = _acc_roll + _gr
	body.position.y = _y
	for p in front_pivots:
		p.rotation.y = -steer_angle
	tail_mat.emission_energy_multiplier = 3.5 if brake > 0.01 else 0.7


func _add_box_mesh(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


func _lit_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


func _build_visuals() -> void:
	body = Node3D.new()
	add_child(body)
	var paint := Color(0.86, 0.86, 0.88)

	var shell = MeshBuilder.new()
	shell.box(Vector3(0, 0.62, 0), Vector3(1.72, 0.54, 3.9), paint)
	shell.box(Vector3(0, 0.45, -1.97), Vector3(1.70, 0.25, 0.12), Color(0.08, 0.08, 0.08))
	shell.box(Vector3(0, 0.45, 1.97), Vector3(1.70, 0.25, 0.12), Color(0.08, 0.08, 0.08))
	var shell_mi := MeshInstance3D.new()
	shell_mi.mesh = shell.build()
	body.add_child(shell_mi)

	cabin_group = Node3D.new()
	body.add_child(cabin_group)
	var cab = MeshBuilder.new()
	cab.box(Vector3(0, 1.17, 0.35), Vector3(1.5, 0.56, 1.9), paint)
	cab.box(Vector3(0, 1.12, 0.35), Vector3(1.54, 0.34, 1.96), Color(0.12, 0.15, 0.20))
	var cab_mi := MeshInstance3D.new()
	cab_mi.mesh = cab.build()
	cabin_group.add_child(cab_mi)

	headlight = SpotLight3D.new()
	headlight.position = Vector3(0.0, 0.9, -1.9)
	headlight.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	headlight.spot_range = 70.0
	headlight.spot_angle = 35.0
	headlight.light_energy = 3.0
	headlight.visible = false
	add_child(headlight)
	var head_mat := _lit_mat(Color(1.0, 0.95, 0.80), 1.5)
	tail_mat = _lit_mat(Color(0.9, 0.05, 0.05), 0.7)
	for x in [-0.62, 0.62]:
		_add_box_mesh(body, Vector3(x, 0.72, -1.96), Vector3(0.34, 0.14, 0.06), head_mat)
		_add_box_mesh(body, Vector3(x, 0.72, 1.96), Vector3(0.34, 0.14, 0.06), tail_mat)

	var wheel_mat := StandardMaterial3D.new()
	wheel_mat.albedo_color = Color(0.05, 0.05, 0.05)
	wheel_mat.roughness = 1.0
	for z in [-1.25, 1.25]:
		for x in [-0.8, 0.8]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, 0.32, z)
			body.add_child(pivot)
			var wm := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.32
			cm.bottom_radius = 0.32
			cm.height = 0.22
			wm.mesh = cm
			wm.material_override = wheel_mat
			wm.rotation_degrees = Vector3(0, 0, 90)
			pivot.add_child(wm)
			if z < 0.0:
				front_pivots.append(pivot)
