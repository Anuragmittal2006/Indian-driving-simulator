extends Camera3D
# Views: 0 = chase (behind the car), 1 = driver, 2 = high (further back and above, shows the surroundings).
# Drag a finger on an empty part of the screen to look around (all the way behind); it springs back when released.

var target = null
var mode := 0
var driver_mode := false
var shake := 0.0
var yaw_off := 0.0
var pitch_off := 0.0
var _yaw := 0.0
var _look_idle := 0.0
var _looking := false


func _ready() -> void:
	process_priority = 10


func kick(a: float) -> void:
	shake = maxf(shake, a)


func toggle_mode() -> void:
	mode = (mode + 1) % 3
	driver_mode = mode == 1
	if target:
		target.set_driver_view(driver_mode)
	snap()


func add_look(dx: float, dy: float) -> void:
	_looking = true
	_look_idle = 0.0
	yaw_off = clampf(yaw_off - dx * 0.006, -PI, PI)
	pitch_off = clampf(pitch_off + dy * 0.004, -0.4, 1.0)


func release_look() -> void:
	_looking = false


func snap() -> void:
	if target:
		_yaw = target.rotation.y
		_update(1.0)


func _process(delta: float) -> void:
	_update(minf(delta, 0.05))


func _update(delta: float) -> void:
	if target == null:
		return
	if not _looking:
		_look_idle += delta
		if _look_idle > 0.8:
			var k := clampf(2.5 * delta, 0.0, 1.0)
			yaw_off = lerpf(yaw_off, 0.0, k)
			pitch_off = lerpf(pitch_off, 0.0, k)
	var spd := absf(target.speed)
	if mode == 1:
		near = 0.12
		var base: Transform3D = target.driver_view_transform()
		global_transform = base * Transform3D(Basis(Vector3.UP, yaw_off) * Basis(Vector3.RIGHT, -pitch_off * 0.5), Vector3.ZERO)
		fov = 78.0
		_apply_shake(delta)
		return
	near = 0.4
	_yaw = lerp_angle(_yaw, target.rotation.y, clampf(5.0 * delta, 0.0, 1.0))
	var ang := _yaw + yaw_off
	var dist := 6.5 + spd * 0.04
	var h := 2.4 + spd * 0.01 + pitch_off * 5.0
	var ahead := 4.0
	if mode == 2:
		dist = 11.0 + spd * 0.05
		h = 7.5 + pitch_off * 5.0
		ahead = 7.0
	var off := Vector3(0.0, h, dist).rotated(Vector3.UP, ang)
	global_position = target.global_position + off
	var fade := 1.0 - clampf(absf(yaw_off) / PI, 0.0, 1.0)
	var look_pt: Vector3 = target.global_position + Vector3(0.0, 1.1, 0.0) + Vector3(0.0, 0.0, -ahead * fade).rotated(Vector3.UP, _yaw)
	look_at(look_pt, Vector3.UP)
	fov = lerpf(fov, (68.0 if mode == 0 else 72.0) + minf(spd, 50.0) * 0.35, clampf(3.0 * delta, 0.0, 1.0))
	_apply_shake(delta)


func _apply_shake(delta: float) -> void:
	if shake > 0.0:
		global_position += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake * 0.12
		shake = maxf(0.0, shake - delta * 2.5)
