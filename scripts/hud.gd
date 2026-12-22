extends Control
# On-screen controls (multi-touch) + speed / road info.

signal reset_pressed
signal spot_pressed
signal camera_pressed

const CONTROL_BTNS := ["left", "right", "gas", "brake"]
const TAP_BTNS := ["cam", "spot", "reset"]

var throttle := 0.0
var brake := 0.0
var steer_axis := 0.0
var speed_kmh := 0.0
var gear_text := "N"
var zone_text := ""
var stats_text := ""
var _acc_time := 0.0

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


func show_accident() -> void:
	_acc_time = 2.5


func show_toast(t: String) -> void:
	_toast = t
	_toast_time = 2.5


func _rects() -> Dictionary:
	var w := size.x
	var h := size.y
	var m := 36.0
	var bs := 180.0
	var pw := 165.0
	var ph := 290.0
	var r := {}
	r["left"] = Rect2(m, h - bs - m, bs, bs)
	r["right"] = Rect2(m + bs + 24.0, h - bs - m, bs, bs)
	r["gas"] = Rect2(w - m - pw, h - ph - m, pw, ph)
	r["brake"] = Rect2(w - m - pw * 2.0 - 28.0, h - ph * 0.66 - m, pw * 1.15, ph * 0.66)
	r["reset"] = Rect2(w - 40.0 - 135.0, 24.0, 135.0, 80.0)
	r["spot"] = Rect2(w - 40.0 - 135.0 * 2.0 - 14.0, 24.0, 135.0, 80.0)
	r["cam"] = Rect2(w - 40.0 - 135.0 * 3.0 - 28.0, 24.0, 135.0, 80.0)
	return r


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
	return d


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			var b := _hit(st.position)
			_touch_btn[st.index] = b
			if b == "cam":
				camera_pressed.emit()
			elif b == "spot":
				spot_pressed.emit()
			elif b == "reset":
				reset_pressed.emit()
		else:
			_touch_btn.erase(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		var cur: String = _touch_btn.get(sd.index, "")
		if cur in CONTROL_BTNS:
			var nb := _hit(sd.position)
			_touch_btn[sd.index] = nb if nb in CONTROL_BTNS else ""


func _process(delta: float) -> void:
	var d := _down_set()
	steer_axis = (1.0 if d.has("right") else 0.0) - (1.0 if d.has("left") else 0.0)
	throttle = 1.0 if d.has("gas") else 0.0
	brake = 1.0 if d.has("brake") else 0.0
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
	for k in rects:
		var r: Rect2 = rects[k]
		draw_style_box(_style_down if down.has(k) else _style_idle, r)
		var c := r.get_center()
		match k:
			"left":
				var s := r.size.x * 0.28
				draw_colored_polygon(PackedVector2Array([Vector2(c.x - s, c.y), Vector2(c.x + s * 0.6, c.y - s), Vector2(c.x + s * 0.6, c.y + s)]), Color.WHITE)
			"right":
				var s2 := r.size.x * 0.28
				draw_colored_polygon(PackedVector2Array([Vector2(c.x + s2, c.y), Vector2(c.x - s2 * 0.6, c.y - s2), Vector2(c.x - s2 * 0.6, c.y + s2)]), Color.WHITE)
			"gas":
				_text(Vector2(r.position.x, c.y + 14.0), "GAS", r.size.x, 44)
			"brake":
				_text(Vector2(r.position.x, c.y + 14.0), "BRAKE", r.size.x, 40)
			"cam":
				_text(Vector2(r.position.x, c.y + 12.0), "CAM", r.size.x, 34)
			"spot":
				_text(Vector2(r.position.x, c.y + 12.0), "SPOT", r.size.x, 34)
			"reset":
				_text(Vector2(r.position.x, c.y + 12.0), "RESET", r.size.x, 34)
	# speedometer
	var cx := size.x * 0.5
	_text(Vector2(cx - 150.0, size.y - 70.0), str(int(speed_kmh)), 300.0, 120)
	_text(Vector2(cx - 150.0, size.y - 25.0), "km/h   " + gear_text, 300.0, 36)
	# info
	_text(Vector2(30.0, 54.0), zone_text, 900.0, 36, Color(1, 0.95, 0.6), HORIZONTAL_ALIGNMENT_LEFT)
	_text(Vector2(30.0, 100.0), "FPS " + str(Engine.get_frames_per_second()), 300.0, 30, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	_text(Vector2(30.0, 146.0), stats_text, 700.0, 30, Color(1.0, 0.85, 0.85), HORIZONTAL_ALIGNMENT_LEFT)
	if _toast_time > 0.0:
		_text(Vector2(cx - 500.0, 170.0), _toast, 1000.0, 46, Color(0.7, 1.0, 0.7))
	if _acc_time > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.0, 0.0, 0.30 * minf(1.0, _acc_time)))
		_text(Vector2(cx - 600.0, size.y * 0.42), "ACCIDENT!", 1200.0, 150, Color(1.0, 0.25, 0.2))
		_text(Vector2(cx - 600.0, size.y * 0.42 + 70.0), "Pedestrian hit", 1200.0, 54, Color.WHITE)
