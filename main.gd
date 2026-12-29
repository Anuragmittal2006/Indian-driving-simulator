extends Node3D
# Indian Driving Simulator - Phase 1A: player car + test map (see PROGRESS.md).

const WorldScript = preload("res://scripts/world.gd")
const CarScript = preload("res://scripts/player_car.gd")
const CamScript = preload("res://scripts/chase_camera.gd")
const HudScript = preload("res://scripts/hud.gd")
const PedsScript = preload("res://scripts/pedestrians.gd")
const AudioScript = preload("res://scripts/audio.gd")
const TrafficScript = preload("res://scripts/traffic.gd")
const PanelScript = preload("res://scripts/settings_panel.gd")

var world
var car
var cam
var hud
var peds
var audio
var traffic
var mirror_vp: SubViewport
var mirror_cam: Camera3D
var mirror_tex: TextureRect
var mirror_frame: ColorRect
var mirror_on := true
var panel
var _night_applied := false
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
	peds.traffic = traffic
	add_child(traffic)
	traffic.crash.connect(_on_crash)
	cam = CamScript.new()
	cam.far = 1800.0
	cam.target = car
	add_child(cam)
	cam.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	_build_mirror(layer)
	hud = HudScript.new()
	layer.add_child(hud)
	hud.reset_pressed.connect(_respawn)
	hud.spot_pressed.connect(_next_spot)
	hud.camera_pressed.connect(cam.toggle_mode)
	hud.look_delta.connect(func(rel: Vector2): cam.add_look(rel.x, rel.y))
	hud.look_released.connect(cam.release_look)
	panel = PanelScript.new()
	layer.add_child(panel)
	panel.visible = false
	panel.load_cfg()
	hud.settings_pressed.connect(func(): panel.visible = not panel.visible)
	hud.mirror_pressed.connect(func():
		panel.values["mirror"] = not bool(panel.values["mirror"])
		panel.save_cfg())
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


func _build_mirror(layer: CanvasLayer) -> void:
	# rear-view mirror: a second camera looking backwards, drawn small at the top centre (flipped like a real mirror)
	mirror_vp = SubViewport.new()
	mirror_vp.size = Vector2i(560, 190)
	mirror_vp.msaa_3d = Viewport.MSAA_DISABLED
	mirror_vp.gui_disable_input = true
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(mirror_vp)
	mirror_cam = Camera3D.new()
	mirror_cam.fov = 70.0
	mirror_cam.near = 0.3
	mirror_cam.far = 400.0
	mirror_vp.add_child(mirror_cam)
	mirror_cam.current = true
	mirror_frame = ColorRect.new()
	mirror_frame.color = Color(0.05, 0.05, 0.06, 0.95)
	mirror_frame.size = Vector2(580, 210)
	layer.add_child(mirror_frame)
	mirror_tex = TextureRect.new()
	mirror_tex.texture = mirror_vp.get_texture()
	mirror_tex.flip_h = true
	mirror_tex.size = Vector2(560, 190)
	layer.add_child(mirror_tex)


func _update_mirror() -> void:
	var vis := mirror_on
	mirror_tex.visible = vis
	mirror_frame.visible = vis
	if not vis:
		mirror_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var w: float = hud.size.x
	# keep the mirror clear of the top buttons (it sits to the left of them) and of the info text
	var btn_left: float = hud._rects()["mir"].position.x
	var mx := clampf(minf(w * 0.5 - 290.0, btn_left - 610.0), 500.0, w)
	mirror_frame.position = Vector2(mx, 20.0)
	mirror_tex.position = Vector2(mx + 10.0, 30.0)
	mirror_cam.global_transform = car.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.35, 1.9))
	# render it every second frame to save GPU time
	if Engine.get_frames_drawn() % 2 == 0:
		mirror_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _apply_settings() -> void:
	var v: Dictionary = panel.values
	hud.ui_block = panel.panel_rect() if panel.visible else Rect2()
	hud.tilt_mode = int(v["tilt"]) == 1
	hud.tilt_flip = bool(v["tilt_flip"])
	hud.tilt_sens = float(v["tilt_sens"])
	hud.show_fps = bool(v["show_fps"])
	hud.show_stats = bool(v["show_stats"])
	mirror_on = bool(v["mirror"])
	traffic.density_scale = float(v["traffic_amt"])
	traffic.horn_vol = float(v["horn_vol"])
	var hc: Dictionary = traffic.horn_cfg
	hc["master"] = float(v["h_master"])
	hc["bike_beep"] = float(v["h_bike_beep"])
	hc["bike_cont"] = float(v["h_bike_cont"])
	hc["car_beep"] = float(v["h_car_beep"])
	hc["car_cont"] = float(v["h_car_cont"])
	hc["needless"] = float(v["h_needless"])
	hc["ped"] = float(v["h_ped"])
	var night := int(v["night"]) == 1
	if night != _night_applied:
		_night_applied = night
		_set_night(night)
	panel.live_horn = traffic.horn_active_count()


func _set_night(on: bool) -> void:
	world.set_night(on)
	car.set_headlights(on)
	traffic.set_night(on)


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
	var sv: Dictionary = panel.values
	audio.update(absf(car.speed) * 3.6, car.throttle, hud.horn, mk, float(sv["people_vol"]), float(sv["engine_vol"]), float(sv["horn_vol"]))
	_apply_settings()
	_update_mirror()
