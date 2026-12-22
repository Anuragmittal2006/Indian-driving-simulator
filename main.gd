extends Node3D
# Indian Driving Simulator - Phase 1A: player car + test map (see PROGRESS.md).

const WorldScript = preload("res://scripts/world.gd")
const CarScript = preload("res://scripts/player_car.gd")
const CamScript = preload("res://scripts/chase_camera.gd")
const HudScript = preload("res://scripts/hud.gd")
const PedsScript = preload("res://scripts/pedestrians.gd")

var world
var car
var cam
var hud
var peds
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
	_respawn()


func _respawn() -> void:
	var sp: Dictionary = world.spots[spot_index]
	car.transform = sp["transform"]
	car.reset_motion()
	cam.snap()
	hud.show_toast(sp["name"])


func _on_accident() -> void:
	car.on_hit()
	cam.kick(1.0)
	hud.show_accident()


func _next_spot() -> void:
	spot_index = (spot_index + 1) % world.spots.size()
	_respawn()


func _process(_delta: float) -> void:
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
	hud.stats_text = "Hit %d   Avoided %d" % [peds.hits, peds.avoided_count]
