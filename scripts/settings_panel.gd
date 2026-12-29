extends Control
# Game-style settings screen with sub-screens (tabs): DISPLAY / CONTROLS / SOUND / HORN / WORLD.
# `values` is read by main.gd every frame, so every change is live (also while driving). Saved to user://settings.cfg.

const DEFAULTS := {
	"mirror": true, "show_fps": true, "show_stats": true,
	"tilt": 0, "tilt_flip": false, "tilt_sens": 1.0,
	"people_vol": 0.8, "engine_vol": 0.8, "horn_vol": 0.8,
	"h_master": 0.6, "h_bike_beep": 0.5, "h_bike_cont": 0.3, "h_car_beep": 0.5, "h_car_cont": 0.5, "h_needless": 0.3, "h_ped": 0.3,
	"night": 0, "traffic_amt": 1.0,
}
const TABS := ["DISPLAY", "CONTROLS", "SOUND", "HORN", "WORLD"]
const ITEMS := [
	[
		{"t": "toggle", "k": "mirror", "l": "Rear-view mirror"},
		{"t": "toggle", "k": "show_fps", "l": "Show FPS"},
		{"t": "toggle", "k": "show_stats", "l": "Show hit / crash counters"},
	],
	[
		{"t": "choice", "k": "tilt", "l": "Steering", "o": ["ARROWS", "TILT"]},
		{"t": "toggle", "k": "tilt_flip", "l": "Flip tilt direction"},
		{"t": "slider", "k": "tilt_sens", "l": "Tilt sensitivity", "min": 0.5, "max": 2.0, "x": true},
	],
	[
		{"t": "slider", "k": "people_vol", "l": "People / crowd sound", "min": 0.0, "max": 1.0},
		{"t": "slider", "k": "engine_vol", "l": "Car engine sound", "min": 0.0, "max": 1.0},
		{"t": "slider", "k": "horn_vol", "l": "Horn volume", "min": 0.0, "max": 1.0},
	],
	[
		{"t": "slider", "k": "h_master", "l": "Overall horn amount", "min": 0.0, "max": 1.0},
		{"t": "slider", "k": "h_ped", "l": "Honking at pedestrians", "min": 0.0, "max": 1.0},
		{"t": "slider", "k": "h_bike_beep", "l": "Bikes: beep-beep", "min": 0.0, "max": 1.0},
		{"t": "slider", "k": "h_bike_cont", "l": "Bikes: continuous horn", "min": 0.0, "max": 1.0},
		{"t": "slider", "k": "h_car_beep", "l": "Rash cars: beep-beep", "min": 0.0, "max": 1.0},
		{"t": "slider", "k": "h_car_cont", "l": "Rash cars: continuous", "min": 0.0, "max": 1.0},
		{"t": "slider", "k": "h_needless", "l": "Rash: needless honking", "min": 0.0, "max": 1.0},
		{"t": "info"},
	],
	[
		{"t": "choice", "k": "night", "l": "Time of day (trucks rash at night)", "o": ["DAY", "NIGHT"]},
		{"t": "slider", "k": "traffic_amt", "l": "Traffic amount", "min": 0.3, "max": 1.6},
	],
]

var values := DEFAULTS.duplicate()
var tab := 0
var live_horn := 0
var _drag := {}
var _font: Font
var _sb_panel: StyleBoxFlat
var _sb_idle: StyleBoxFlat
var _sb_sel: StyleBoxFlat
var _sb_cell: StyleBoxFlat


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_sb_panel = _style(Color(0.05, 0.06, 0.09, 0.88), 28, Color(1, 1, 1, 0.5), 3)
	_sb_idle = _style(Color(0, 0, 0, 0.45), 18, Color(1, 1, 1, 0.45), 2)
	_sb_sel = _style(Color(0.95, 0.75, 0.2, 0.92), 18, Color(1, 1, 1, 0.9), 2)
	_sb_cell = _style(Color(1, 1, 1, 0.08), 16, Color(1, 1, 1, 0.18), 2)


func _style(bg: Color, radius: int, border: Color, bw: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(bw)
	return s


func load_cfg() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") != OK:
		return
	for k in DEFAULTS:
		if cfg.has_section_key("v", k):
			values[k] = cfg.get_value("v", k)


func save_cfg() -> void:
	var cfg := ConfigFile.new()
	for k in values:
		cfg.set_value("v", k, values[k])
	cfg.save("user://settings.cfg")


func panel_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 560.0, 110.0, 1000.0, 660.0)


func _close_rect() -> Rect2:
	var pr := panel_rect()
	return Rect2(pr.end.x - 230.0, pr.position.y + 18.0, 200.0, 76.0)


func _tab_rect(i: int) -> Rect2:
	var pr := panel_rect()
	var w := (pr.size.x - 60.0) / float(TABS.size())
	return Rect2(pr.position.x + 30.0 + w * float(i), pr.position.y + 110.0, w - 8.0, 70.0)


func _cell_rect(i: int) -> Rect2:
	var pr := panel_rect()
	var cw := (pr.size.x - 90.0) * 0.5
	return Rect2(pr.position.x + 30.0 + float(i % 2) * (cw + 30.0), pr.position.y + 205.0 + float(i / 2) * 110.0, cw, 98.0)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if not panel_rect().has_point(st.position):
				return
			if _close_rect().has_point(st.position):
				visible = false
				save_cfg()
				return
			for i in TABS.size():
				if _tab_rect(i).has_point(st.position):
					tab = i
					return
			var items: Array = ITEMS[tab]
			for i in items.size():
				if _cell_rect(i).has_point(st.position):
					_press_cell(i, st.position, st.index)
					return
		elif _drag.has(st.index):
			_drag.erase(st.index)
			save_cfg()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _drag.has(sd.index):
			_slide(int(_drag[sd.index]), sd.position.x)


func _press_cell(i: int, pos: Vector2, idx: int) -> void:
	var it: Dictionary = ITEMS[tab][i]
	var r := _cell_rect(i)
	match it["t"]:
		"slider":
			_drag[idx] = i
			_slide(i, pos.x)
		"toggle":
			values[it["k"]] = not bool(values[it["k"]])
			save_cfg()
		"choice":
			var opts: Array = it["o"]
			var bw := (r.size.x - 20.0) / float(opts.size())
			values[it["k"]] = clampi(int((pos.x - (r.position.x + 10.0)) / bw), 0, opts.size() - 1)
			save_cfg()


func _slide(i: int, x: float) -> void:
	var it: Dictionary = ITEMS[tab][i]
	var r := _cell_rect(i)
	var f := clampf((x - (r.position.x + 14.0)) / (r.size.x - 28.0), 0.0, 1.0)
	values[it["k"]] = lerpf(float(it["min"]), float(it["max"]), f)


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _txt(pos: Vector2, t: String, width: float, fs: int, col: Color = Color.WHITE, al: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string_outline(_font, pos, t, al, width, fs, 6, Color(0, 0, 0, 0.8))
	draw_string(_font, pos, t, al, width, fs, col)


func _draw() -> void:
	var pr := panel_rect()
	draw_style_box(_sb_panel, pr)
	_txt(Vector2(pr.position.x + 40.0, pr.position.y + 78.0), "Settings", 400.0, 54)
	var cr := _close_rect()
	draw_style_box(_sb_idle, cr)
	_txt(Vector2(cr.position.x, cr.position.y + 50.0), "DONE", cr.size.x, 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	for i in TABS.size():
		var tr := _tab_rect(i)
		draw_style_box(_sb_sel if i == tab else _sb_idle, tr)
		_txt(Vector2(tr.position.x, tr.position.y + 46.0), TABS[i], tr.size.x, 28, Color(0.1, 0.1, 0.1) if i == tab else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var items: Array = ITEMS[tab]
	for i in items.size():
		var it: Dictionary = items[i]
		var r := _cell_rect(i)
		draw_style_box(_sb_cell, r)
		match it["t"]:
			"slider":
				var v := float(values[it["k"]])
				var f := (v - float(it["min"])) / (float(it["max"]) - float(it["min"]))
				var vt := ("x%.1f" % v) if it.has("x") else ("%d%%" % int(round(v * 100.0)))
				_txt(Vector2(r.position.x + 14.0, r.position.y + 36.0), it["l"], r.size.x - 120.0, 28)
				_txt(Vector2(r.end.x - 130.0, r.position.y + 36.0), vt, 116.0, 28, Color(1.0, 0.85, 0.4), HORIZONTAL_ALIGNMENT_RIGHT)
				var tx := r.position.x + 14.0
				var tw := r.size.x - 28.0
				draw_rect(Rect2(tx, r.position.y + 68.0, tw, 12.0), Color(1, 1, 1, 0.25))
				draw_rect(Rect2(tx, r.position.y + 68.0, tw * f, 12.0), Color(1.0, 0.8, 0.3, 0.95))
				draw_circle(Vector2(tx + tw * f, r.position.y + 74.0), 17.0, Color(1.0, 0.9, 0.5))
			"toggle":
				var on := bool(values[it["k"]])
				_txt(Vector2(r.position.x + 14.0, r.position.y + 58.0), it["l"], r.size.x - 170.0, 30)
				var pill := Rect2(r.end.x - 150.0, r.position.y + 24.0, 130.0, 50.0)
				draw_style_box(_sb_sel if on else _sb_idle, pill)
				_txt(Vector2(pill.position.x, pill.position.y + 36.0), "ON" if on else "OFF", pill.size.x, 28, Color(0.1, 0.1, 0.1) if on else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			"choice":
				_txt(Vector2(r.position.x + 14.0, r.position.y + 34.0), it["l"], r.size.x - 20.0, 26)
				var opts: Array = it["o"]
				var bw := (r.size.x - 20.0) / float(opts.size())
				for j in opts.size():
					var br := Rect2(r.position.x + 10.0 + bw * float(j), r.position.y + 44.0, bw - 6.0, 46.0)
					var sel := int(values[it["k"]]) == j
					draw_style_box(_sb_sel if sel else _sb_idle, br)
					_txt(Vector2(br.position.x, br.position.y + 33.0), opts[j], br.size.x, 26, Color(0.1, 0.1, 0.1) if sel else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			"info":
				_txt(Vector2(r.position.x + 14.0, r.position.y + 38.0), "Honking right now: %d vehicle(s)" % live_horn, r.size.x - 20.0, 28, Color(1.0, 0.85, 0.4))
				_txt(Vector2(r.position.x + 14.0, r.position.y + 78.0), "Change sliders while driving and watch.", r.size.x - 20.0, 22, Color(0.85, 0.85, 0.85))
