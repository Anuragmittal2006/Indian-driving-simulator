extends Camera3D
# Chase camera (behind the car) and driver view.

var target = null
var driver_mode := false
var _yaw := 0.0
var shake := 0.0


func kick(a: float) -> void:
	shake = maxf(shake, a)


func _ready() -> void:
	process_priority = 10


func toggle_mode() -> void:
	driver_mode = not driver_mode
	if target:
		target.set_driver_view(driver_mode)
	snap()


func snap() -> void:
	if target:
		_yaw = target.rotation.y
		_update(1.0)


func _process(delta: float) -> void:
	_update(minf(delta, 0.05))


func _update(delta: float) -> void:
	if target == null:
		return
	var spd := absf(target.speed)
	if driver_mode:
		near = 0.12
		global_transform = target.driver_view_transform()
		fov = 78.0
		_apply_shake(delta)
		return
	near = 0.4
	_yaw = lerp_angle(_yaw, target.rotation.y, clampf(5.0 * delta, 0.0, 1.0))
	var dist := 6.5 + spd * 0.04
	var off := Vector3(0.0, 2.4 + spd * 0.01, dist).rotated(Vector3.UP, _yaw)
	global_position = target.global_position + off
	var look_at_pt: Vector3 = target.global_position + Vector3(0.0, 1.1, 0.0) + Vector3(0.0, 0.0, -4.0).rotated(Vector3.UP, _yaw)
	look_at(look_at_pt, Vector3.UP)
	fov = lerpf(fov, 68.0 + minf(spd, 50.0) * 0.35, clampf(3.0 * delta, 0.0, 1.0))
	_apply_shake(delta)


func _apply_shake(delta: float) -> void:
	if shake > 0.0:
		global_position += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake * 0.12
		shake = maxf(0.0, shake - delta * 2.5)
