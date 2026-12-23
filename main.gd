extends Node3D
# Indian Driving Simulator - Phase 1A: player car + test map (see PROGRESS.md).

const WorldScript = preload("res://scripts/world.gd")
const CarScript = preload("res://scripts/player_car.gd")
const CamScript = preload("res://scripts/chase_camera.gd")
const HudScript = preload("res://scripts/hud.gd")
const PedsScript = preload("res://scripts/pedestrians.gd")
const AudioScript = preload("res://scripts/audio.gd")
const TrafficScript = preload("res://scripts/traffic.gd")

var world
var car
var cam
var hud
var peds
var audio
var traffic
var _horn_prev := false
var _horn_timer := 0.0
var spot_index := 0


func _ready() -> void:
	world = WorldScript.new()
	add_child(world)
	car = CarScript.new()
	car.world = world
	add_child(car)
	peds = PedsScript.new()
	peds.world = world
	peds.car = car
	add_child(peds)
	peds.accident.connect(_on_accident)
	traffic = TrafficScript.new()
	traffic.world = world
	traffic.car = car
	traffic.peds = peds
	add_child(traffic)
	traffic.crash.connect(_on_crash)
	cam = CamScript.new()
	cam.far = 1800.0
	cam.target = car
	add_child(cam)
	cam.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HudScript.new()
	layer.add_child(hud)
	hud.reset_pressed.connect(_respawn)
	hud.spot_pressed.connect(_next_spot)
	hud.camera_pressed.connect(cam.toggle_mode)
	hud.settings_saved.connect(_save_settings)
	_load_settings()
	audio = AudioScript.new()
	add_child(audio)
	_respawn()


func _respawn() -> void:
	var sp: Dictionary = world.spots[spot_index]
	car.transform = sp["transform"]
	car.reset_motion()
	cam.snap()
	traffic.reset()
	hud.show_toast(sp["name"])


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		hud.people_vol = float(cfg.get_value("audio", "people", 0.8))
		hud.engine_vol = float(cfg.get_value("audio", "engine", 0.8))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "people", hud.people_vol)
	cfg.set_value("audio", "engine", hud.engine_vol)
	cfg.save("user://settings.cfg")


func _on_crash() -> void:
	car.on_hit()
	cam.kick(1.0)
	hud.show_accident("Vehicle crash")
	audio.play_thud()


func _on_accident() -> void:
	car.on_hit()
	cam.kick(1.0)
	hud.show_accident()
	audio.play_thud()


func _next_spot() -> void:
	spot_index = (spot_index + 1) % world.spots.size()
	_respawn()


func _process(delta: float) -> void:
	car.throttle = hud.throttle
	car.brake = hud.brake
	car.steer_input = hud.steer_axis
	hud.speed_kmh = absf(car.speed) * 3.6
	if car.speed > 0.3:
		hud.gear_text = "D"
	elif car.speed < -0.3:
		hud.gear_text = "R"
	else:
		hud.gear_text = "N"
	hud.zone_text = world.zone_name(car.global_position)
	hud.stats_text = "Hit %d   Avoided %d   Crash %d   Vehicles %d (bikes %d)" % [peds.hits, peds.avoided_count, traffic.crashes, traffic.active_count(), traffic.bike_count()]
	# horn: people ahead react when honked at (repeat every 0.8 s while held)
	if hud.horn:
		_horn_timer += delta
		if not _horn_prev or _horn_timer > 0.8:
			peds.on_horn()
			_horn_timer = 0.0
	_horn_prev = hud.horn
	# market ambience gets louder close to the market road (west arm: s = -x, t = -z)
	var ms: float = -car.position.x
	var mt: float = -car.position.z
	var dx := maxf(maxf(12.0 - ms, ms - 1100.0), 0.0)
	var dz := maxf(absf(mt) - 12.0, 0.0)
	var mk := clampf(1.0 - sqrt(dx * dx + dz * dz) / 160.0, 0.0, 1.0)
	audio.update(absf(car.speed) * 3.6, car.throttle, hud.horn, mk, hud.people_vol, hud.engine_vol)
