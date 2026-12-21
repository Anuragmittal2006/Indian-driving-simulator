extends Node3D
# Indian Driving Simulator - Phase 0: pipeline test.
# Car auto-drives forward. Touch left half = steer left, right half = steer right.
# (Keyboard A/D or arrows also work for desktop testing.)

const ROAD_HALF := 6.0
const MAX_SPEED := 25.0
const DASH_COUNT := 30
const DASH_GAP := 12.0
const POLE_COUNT := 20
const POLE_GAP := 20.0

var car: Node3D
var cam: Camera3D
var road: MeshInstance3D
var ground: MeshInstance3D
var dashes: Array = []
var poles: Array = []
var speed := 0.0
var steer_input := 0.0
var touch_points := {}
var info_label: Label


func _ready() -> void:
	_setup_environment()
	_build_world()
	_build_car()
	_build_camera()
	_build_ui()


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


func _box(size: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(color)
	return mi


func _setup_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.78, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.75)
	we.environment = env
	add_child(we)


func _build_world() -> void:
	ground = _box(Vector3(600.0, 0.1, 600.0), Color(0.45, 0.55, 0.30))
	ground.position = Vector3(0.0, -0.12, 0.0)
	add_child(ground)
	road = _box(Vector3(ROAD_HALF * 2.0, 0.1, 600.0), Color(0.22, 0.22, 0.24))
	road.position = Vector3(0.0, -0.05, 0.0)
	add_child(road)
	for i in DASH_COUNT:
		var d := _box(Vector3(0.25, 0.02, 3.0), Color(0.95, 0.95, 0.95))
		d.position = Vector3(0.0, 0.01, -float(i) * DASH_GAP)
		add_child(d)
		dashes.append(d)
	for i in POLE_COUNT:
		for side in [-1.0, 1.0]:
			var p := _box(Vector3(0.4, 3.0, 0.4), Color(0.85, 0.75, 0.2))
			p.position = Vector3(side * (ROAD_HALF + 2.0), 1.5, -float(i) * POLE_GAP)
			add_child(p)
			poles.append(p)


func _build_car() -> void:
	car = Node3D.new()
	add_child(car)
	var body := _box(Vector3(1.8, 0.7, 4.0), Color(0.85, 0.12, 0.12))
	body.position = Vector3(0.0, 0.55, 0.0)
	car.add_child(body)
	var cabin := _box(Vector3(1.6, 0.6, 2.0), Color(0.75, 0.85, 0.95))
	cabin.position = Vector3(0.0, 1.1, 0.3)
	car.add_child(cabin)
	for x in [-0.95, 0.95]:
		for z in [-1.3, 1.3]:
			var w := _box(Vector3(0.3, 0.6, 0.6), Color(0.05, 0.05, 0.05))
			w.position = Vector3(x, 0.3, z)
			car.add_child(w)


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.rotation_degrees = Vector3(-12.0, 0.0, 0.0)
	cam.fov = 70.0
	cam.far = 400.0
	add_child(cam)
	cam.current = true


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	info_label = Label.new()
	info_label.position = Vector2(30.0, 20.0)
	info_label.add_theme_font_size_override("font_size", 44)
	info_label.add_theme_color_override("font_color", Color.WHITE)
	info_label.add_theme_color_override("font_outline_color", Color.BLACK)
	info_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(info_label)
	var hint := Label.new()
	hint.text = "Touch left / right half of screen to steer"
	hint.position = Vector2(30.0, 1000.0)
	hint.add_theme_font_size_override("font_size", 34)
	hint.add_theme_color_override("font_color", Color.WHITE)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 6)
	layer.add_child(hint)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_points[event.index] = event.position
		else:
			touch_points.erase(event.index)
		_update_steer()
	elif event is InputEventScreenDrag:
		touch_points[event.index] = event.position
		_update_steer()


func _update_steer() -> void:
	var w: float = get_viewport().get_visible_rect().size.x
	var s := 0.0
	for p in touch_points.values():
		if p.x < w * 0.5:
			s -= 1.0
		else:
			s += 1.0
	steer_input = clampf(s, -1.0, 1.0)


func _process(delta: float) -> void:
	speed = move_toward(speed, MAX_SPEED, 6.0 * delta)
	var s := steer_input
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		s -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		s += 1.0
	s = clampf(s, -1.0, 1.0)

	car.position.x = clampf(car.position.x + s * 8.0 * delta, -ROAD_HALF + 1.2, ROAD_HALF - 1.2)
	car.position.z -= speed * delta
	car.rotation.y = lerp_angle(car.rotation.y, -s * 0.25, 8.0 * delta)

	# Endless world: ground and road follow the car
	ground.position.z = car.position.z
	road.position.z = car.position.z

	# Recycle markers that fell behind the car
	var limit := car.position.z + 15.0
	for d in dashes:
		if d.position.z > limit:
			d.position.z -= DASH_COUNT * DASH_GAP
	for p in poles:
		if p.position.z > limit:
			p.position.z -= POLE_COUNT * POLE_GAP

	cam.position = Vector3(car.position.x * 0.6, 3.6, car.position.z + 8.5)
	info_label.text = "Indian Driving Simulator  |  Phase 0\n%d km/h" % int(speed * 3.6)
