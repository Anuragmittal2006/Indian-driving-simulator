extends Control
# On-screen controls (multi-touch) + speed / road info.

signal reset_pressed
signal spot_pressed
signal camera_pressed
signal settings_saved
signal mirror_pressed
signal settings_pressed
signal night_toggled(on: bool)
signal look_delta(rel: Vector2)
signal look_released

const CONTROL_BTNS := ["left", "right", "gas", "brake", "horn"]
const TAP_BTNS := ["cam", "spot", "reset", "mir"]

var throttle := 0.0
var brake := 0.0
var steer_axis := 0.0
var horn := false
var people_vol := 0.8
var engine_vol := 0.8
var settings_open := false
var tilt_mode := false      # steer by tilting the phone (accelerometer) instead of the arrow buttons
var night_mode := false
var ui_block := Rect2()           # screen area covered by the settings panel (no driving / look-around touches there)
var show_fps := true
var show_stats := true
var tilt_sens := 1.0
var tilt_flip := false      # reverse the tilt direction (in case it feels backwards on a device)
var speed_kmh := 0.0
var gear_text := "N"
var zone_text := ""
var stats_text := ""
var _acc_time := 0.0
var _acc_text := "Pedestrian hit"

var _toast := ""
var _toast_time := 0.0
var _touch_btn := {}
var _style_idle: StyleBoxFlat
var _style_down: StyleBoxFlat
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_style_idle = _make_style(Color(0, 0, 0, 0.38))
	_style_down = _make_style(Color(1, 1, 1, 0.38))


func _make_style(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(28)
	s.border_color = Color(1, 1, 1, 0.55)
	s.set_border_width_all(3)
	return s


func show_accident(text := "Pedestrian hit") -> void:
	_acc_text = text
	_acc_time = 2.5


func show_toast(t: String) -> void:
	_toast = t
	_toast_time = 2.5


func _rects() -> Dictionary:
	var w := size.x
	var h := size.y
	var mx := w * 0.085           # keep controls away from the screen corners
	var mb := 70.0
	var bs := 230.0
	var pw := 220.0
	var ph := 340.0
	var r := {}
	if not tilt_mode:
		r["left"] = Rect2(mx, h - bs - mb, bs, bs)
		r["right"] = Rect2(mx + bs + 36.0, h - bs - mb, bs, bs)
	r["gas"] = Rect2(w - mx - pw, h - ph - mb, pw, ph)
	r["brake"] = Rect2(w - mx - pw - 40.0 - 260.0, h - 250.0 - mb, 260.0, 250.0)
	r["horn"] = Rect2(w - mx - pw - 40.0 - 260.0, h - 250.0 - mb - 200.0, 260.0, 170.0)
	var tw := 170.0
	var th := 100.0
	r["reset"] = Rect2(w - mx - tw, 40.0, tw, th)
	r["spot"] = Rect2(w - mx - tw * 2.0 - 16.0, 40.0, tw, th)
	r["cam"] = Rect2(w - mx - tw * 3.0 - 32.0, 40.0, tw, th)
	r["set"] = Rect2(w - mx - tw * 3.0 - 32.0 - 116.0, 40.0, 100.0, th)
	r["mir"] = Rect2(w - mx - tw * 3.0 - 32.0 - 116.0 - 186.0, 40.0, 170.0, th)
	if settings_open:
		var pn := _panel_rect()
		r["close"] = Rect2(pn.end.x - 200.0, pn.position.y + 20.0, 170.0, 80.0)
		r["sl_people"] = Rect2(pn.position.x + 70.0, pn.position.y + 170.0, pn.size.x - 140.0, 90.0)
		r["sl_engine"] = Rect2(pn.position.x + 70.0, pn.position.y + 320.0, pn.size.x - 140.0, 90.0)
		r["ctl_arrows"] = Rect2(pn.position.x + 70.0, pn.position.y + 505.0, 250.0, 90.0)
		r["ctl_tilt"] = Rect2(pn.position.x + 340.0, pn.position.y + 505.0, 250.0, 90.0)
		r["ctl_flip"] = Rect2(pn.position.x + 610.0, pn.position.y + 505.0, 280.0, 90.0)
		r["tm_day"] = Rect2(pn.position.x + 70.0, pn.position.y + 665.0, 250.0, 90.0)
		r["tm_night"] = Rect2(pn.position.x + 340.0, pn.position.y + 665.0, 250.0, 90.0)
	return r


func _panel_rect() -> Rect2:
	var pw := 960.0
	var ph := 800.0
	return Rect2(size.x * 0.5 - pw * 0.5, size.y * 0.5 - ph * 0.5, pw, ph)


func _hit(pos: Vector2) -> String:
	var rects := _rects()
	for k in rects:
		var r: Rect2 = rects[k]
		if r.has_point(pos):
			return k
	return ""


func _down_set() -> Dictionary:
	var d := {}
	for v in _touch_btn.values():
		d[v] = true
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		d["left"] = true
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		d["right"] = true
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		d["gas"] = true
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		d["brake"] = true
	if Input.is_key_pressed(KEY_H) or Input.is_key_pressed(KEY_SPACE):
		d["horn"] = true
	return d


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and ui_block.has_point(st.position):
			_touch_btn[st.index] = "ui"
			return
		if st.pressed:
			var b := _hit(st.position)
			_touch_btn[st.index] = b
			if b == "set":
				settings_pressed.emit()
			elif b == "close":
				settings_open = false
				settings_saved.emit()
			elif b.begins_with("sl_"):
				_slider_set(b, st.position.x)
			elif b == "ctl_arrows":
				tilt_mode = false
				settings_saved.emit()
			elif b == "ctl_tilt":
				tilt_mode = true
				settings_saved.emit()
			elif b == "ctl_flip":
				tilt_flip = not tilt_flip
				settings_saved.emit()
			elif b == "tm_day" or b == "tm_night":
				night_mode = b == "tm_night"
				night_toggled.emit(night_mode)
				settings_saved.emit()
			if b == "mir":
				mirror_pressed.emit()
			if b == "cam":
				camera_pressed.emit()
			elif b == "spot":
				spot_pressed.emit()
			elif b == "reset":
				reset_pressed.emit()
		else:
			var old: String = _touch_btn.get(st.index, "")
			_touch_btn.erase(st.index)
			if old.begins_with("sl_"):
				settings_saved.emit()
			elif old == "":
				look_released.emit()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		var cur: String = _touch_btn.get(sd.index, "")
		if cur.begins_with("sl_"):
			_slider_set(cur, sd.position.x)
		elif cur == "" and not settings_open:
			look_delta.emit(sd.relative)
		if cur in CONTROL_BTNS:
			var nb := _hit(sd.position)
			_touch_btn[sd.index] = nb if nb in CONTROL_BTNS else ""


func _slider_set(name: String, x: float) -> void:
	var rects := _rects()
	if not rects.has(name):
		return
	var r: Rect2 = rects[name]
	var v := clampf((x - r.position.x) / r.size.x, 0.0, 1.0)
	if name == "sl_people":
		people_vol = v
	else:
		engine_vol = v


func _process(delta: float) -> void:
	var d := _down_set()
	var raw := (1.0 if d.has("right") else 0.0) - (1.0 if d.has("left") else 0.0)
	if tilt_mode:
		# phone held like a steering wheel in landscape: turning it clockwise = steer right
		var acc := Input.get_accelerometer()
		var tv := -acc.x / (4.5 / maxf(tilt_sens, 0.2))
		if tilt_flip:
			tv = -tv
		if absf(tv) < 0.06:
			tv = 0.0
		raw = clampf(raw + tv, -1.0, 1.0)
	steer_axis = raw
	throttle = 1.0 if d.has("gas") else 0.0
	brake = 1.0 if d.has("brake") else 0.0
	horn = d.has("horn")
	if _toast_time > 0.0:
		_toast_time -= delta
	if _acc_time > 0.0:
		_acc_time -= delta
	queue_redraw()


func _text(pos: Vector2, txt: String, width: float, fsize: int, col: Color = Color.WHITE, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string_outline(_font, pos, txt, align, width, fsize, 8, Color(0, 0, 0, 0.8))
	draw_string(_font, pos, txt, align, width, fsize, col)


func _draw() -> void:
	var rects := _rects()
	var down := _down_set()
	if settings_open:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
		draw_style_box(_style_idle, _panel_rect())
		var pn := _panel_rect()
		_text(Vector2(pn.position.x + 70.0, pn.position.y + 90.0), "Settings", 500.0, 56, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		_text(Vector2(pn.position.x + 70.0, pn.position.y + 485.0), "Steering control", 600.0, 40, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		_text(Vector2(pn.position.x + 70.0, pn.position.y + 645.0), "Time of day (trucks drive rashly at night)", 800.0, 36, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		down["tm_night" if night_mode else "tm_day"] = true
		down["ctl_tilt" if tilt_mode else "ctl_arrows"] = true
		if tilt_flip:
			down["ctl_flip"] = true
	for k in rects:
		if k.begins_with("sl_"):
			continue
		var r: Rect2 = rects[k]
		draw_style_box(_style_down if down.has(k) else _style_idle, r)
		var c := r.get_center()
		match k:
			"mir":
				_text(Vector2(r.position.x, c.y + 12.0), "REAR", r.size.x, 38)
			"set":
				draw_arc(c, 24.0, 0.0, TAU, 32, Color.WHITE, 6.0)
				for gi in 8:
					var ga := TAU * float(gi) / 8.0
					draw_line(c + Vector2(cos(ga), sin(ga)) * 26.0, c + Vector2(cos(ga), sin(ga)) * 38.0, Color.WHITE, 8.0)
			"close":
				_text(Vector2(r.position.x, c.y + 14.0), "DONE", r.size.x, 40)
			"tm_day":
				_text(Vector2(r.position.x, c.y + 14.0), "DAY", r.size.x, 40)
			"tm_night":
				_text(Vector2(r.position.x, c.y + 14.0), "NIGHT", r.size.x, 40)
			"ctl_arrows":
				_text(Vector2(r.position.x, c.y + 14.0), "ARROWS", r.size.x, 40)
			"ctl_tilt":
				_text(Vector2(r.position.x, c.y + 14.0), "TILT", r.size.x, 40)
			"ctl_flip":
				_text(Vector2(r.position.x, c.y + 14.0), "FLIP TILT: " + ("ON" if tilt_flip else "OFF"), r.size.x, 34)
			"left":
				var s := r.size.x * 0.28
				draw_colored_polygon(PackedVector2Array([Vector2(c.x - s, c.y), Vector2(c.x + s * 0.6, c.y - s), Vector2(c.x + s * 0.6, c.y + s)]), Color.WHITE)
			"right":
				var s2 := r.size.x * 0.28
				draw_colored_polygon(PackedVector2Array([Vector2(c.x + s2, c.y), Vector2(c.x - s2 * 0.6, c.y - s2), Vector2(c.x - s2 * 0.6, c.y + s2)]), Color.WHITE)
			"gas":
				_text(Vector2(r.position.x, c.y + 14.0), "GAS", r.size.x, 52)
			"brake":
				_text(Vector2(r.position.x, c.y + 14.0), "BRAKE", r.size.x, 44)
			"horn":
				_text(Vector2(r.position.x, c.y + 14.0), "HORN", r.size.x, 46, Color(1.0, 0.9, 0.4))
			"cam":
				_text(Vector2(r.position.x, c.y + 12.0), "CAM", r.size.x, 38)
			"spot":
				_text(Vector2(r.position.x, c.y + 12.0), "SPOT", r.size.x, 38)
			"reset":
				_text(Vector2(r.position.x, c.y + 12.0), "RESET", r.size.x, 38)
	if settings_open:
		var pn2 := _panel_rect()
		for sl in ["sl_people", "sl_engine"]:
			var sr: Rect2 = rects[sl]
			var val := people_vol if sl == "sl_people" else engine_vol
			var label := "People / crowd sound" if sl == "sl_people" else "Car engine sound"
			_text(Vector2(sr.position.x, sr.position.y - 4.0), "%s   %d%%" % [label, int(round(val * 100.0))], 700.0, 40, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
			var ty := sr.position.y + sr.size.y * 0.62
			draw_rect(Rect2(sr.position.x, ty - 8.0, sr.size.x, 16.0), Color(1, 1, 1, 0.25))
			draw_rect(Rect2(sr.position.x, ty - 8.0, sr.size.x * val, 16.0), Color(1.0, 0.8, 0.3, 0.9))
			draw_circle(Vector2(sr.position.x + sr.size.x * val, ty), 30.0, Color(1.0, 0.9, 0.5))
	if tilt_mode:
		# steering-wheel indicator shows how far the phone is tilted
		var wc := Vector2(size.x * 0.085 + 250.0, size.y - 70.0 - 125.0)
		var ang := steer_axis * 1.1
		draw_arc(wc, 95.0, 0.0, TAU, 48, Color(1, 1, 1, 0.8), 14.0)
		for si in 3:
			var sa := ang + TAU * float(si) / 3.0 - PI * 0.5
			draw_line(wc, wc + Vector2(cos(sa), sin(sa)) * 90.0, Color(1, 1, 1, 0.8), 12.0)
		draw_circle(wc, 22.0, Color(1.0, 0.8, 0.3))
		_text(Vector2(wc.x - 150.0, wc.y + 150.0), "TILT STEERING", 300.0, 30)
	# speedometer
	var cx := size.x * 0.5
	_text(Vector2(cx - 150.0, size.y - 70.0), str(int(speed_kmh)), 300.0, 120)
	_text(Vector2(cx - 150.0, size.y - 25.0), "km/h   " + gear_text, 300.0, 36)
	# info
	_text(Vector2(30.0, 54.0), zone_text, 900.0, 36, Color(1, 0.95, 0.6), HORIZONTAL_ALIGNMENT_LEFT)
	if show_fps:
		_text(Vector2(30.0, 100.0), "FPS " + str(Engine.get_frames_per_second()), 300.0, 30, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	if show_stats:
		_text(Vector2(30.0, 146.0), stats_text, 700.0, 30, Color(1.0, 0.85, 0.85), HORIZONTAL_ALIGNMENT_LEFT)
	if _toast_time > 0.0:
		_text(Vector2(cx - 500.0, 290.0), _toast, 1000.0, 46, Color(0.7, 1.0, 0.7))
	if _acc_time > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.0, 0.0, 0.30 * minf(1.0, _acc_time)))
		_text(Vector2(cx - 600.0, size.y * 0.42), "ACCIDENT!", 1200.0, 150, Color(1.0, 0.25, 0.2))
		_text(Vector2(cx - 600.0, size.y * 0.42 + 70.0), _acc_text, 1200.0, 54, Color.WHITE)
