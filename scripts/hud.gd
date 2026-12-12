extends CanvasLayer

signal interact_pressed
signal light_pressed
signal restart_pressed

const JOY_R := 90.0

var move_vec := Vector2.ZERO
var look_accum := Vector2.ZERO
var sprint_held := false
var touch_mode := false
var batt := 100.0
var stam := 100.0

var _joy_id := -1
var _joy_origin := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _look_id := -1
var _btn_ids := {}
var _canvas: Control
var _fuse: Label
var _msg: Label
var _prompt: Label
var _flash: ColorRect
var _hide_top: ColorRect
var _hide_bot: ColorRect
var _end: ColorRect
var _end_title: Label
var _end_sub: Label

func _ready() -> void:
	touch_mode = DisplayServer.is_touchscreen_available()
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_on_draw)
	add_child(_canvas)
	_fuse = _label(Control.PRESET_TOP_LEFT, 28)
	_fuse.position = Vector2(20, 12)
	_msg = _label(Control.PRESET_TOP_WIDE, 30)
	_msg.offset_top = 14
	_msg.offset_bottom = 70
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt = _label(Control.PRESET_BOTTOM_WIDE, 26)
	_prompt.offset_top = -210
	_prompt.offset_bottom = -160
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hide_top = _rect(0.0, 0.0, 1.0, 0.43, Color.BLACK)
	_hide_bot = _rect(0.0, 0.57, 1.0, 1.0, Color.BLACK)
	_hide_top.visible = false
	_hide_bot.visible = false
	_flash = _rect(0.0, 0.0, 1.0, 1.0, Color(0.7, 0.0, 0.0, 0.0))
	_end = _rect(0.0, 0.0, 1.0, 1.0, Color(0, 0, 0, 0.85))
	_end.mouse_filter = Control.MOUSE_FILTER_STOP
	_end.visible = false
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_end.add_child(box)
	_end_title = Label.new()
	_end_title.add_theme_font_size_override("font_size", 56)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_end_title)
	_end_sub = Label.new()
	_end_sub.add_theme_font_size_override("font_size", 26)
	_end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_end_sub)
	var btn := Button.new()
	btn.text = "Jogar de novo"
	btn.add_theme_font_size_override("font_size", 34)
	btn.custom_minimum_size = Vector2(320, 90)
	btn.pressed.connect(func(): restart_pressed.emit())
	box.add_child(btn)

func _label(preset: int, size: int) -> Label:
	var l := Label.new()
	l.set_anchors_preset(preset)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _rect(al: float, at: float, ar: float, ab: float, c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.anchor_left = al
	r.anchor_top = at
	r.anchor_right = ar
	r.anchor_bottom = ab
	r.offset_left = 0
	r.offset_top = 0
	r.offset_right = 0
	r.offset_bottom = 0
	r.color = c
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r

# ---------- API ----------
func set_fuses(n: int, total: int) -> void:
	_fuse.text = "Fusíveis: %d/%d" % [n, total]

func set_msg(t: String) -> void:
	_msg.text = t

func set_prompt(t: String) -> void:
	_prompt.text = t

func set_hidden(b: bool) -> void:
	_hide_top.visible = b
	_hide_bot.visible = b

func jumpscare() -> void:
	_flash.color = Color(0.8, 0.0, 0.0, 0.95)
	var tw := create_tween()
	tw.tween_property(_flash, "color:a", 0.35, 1.6)

func show_end(won: bool, sub: String) -> void:
	_end_title.text = "VOCÊ ESCAPOU!" if won else "O CÃO PEGOU VOCÊ"
	_end_title.add_theme_color_override("font_color", Color(0.4, 1.0, 0.4) if won else Color(0.9, 0.1, 0.1))
	_end_sub.text = sub
	_end.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ---------- desenho dos controles ----------
func _btn_defs() -> Dictionary:
	var s := get_viewport().get_visible_rect().size
	return {
		"interact": {"c": Vector2(s.x - 120, s.y - 150), "r": 62.0, "t": "AGIR"},
		"sprint": {"c": Vector2(s.x - 280, s.y - 95), "r": 52.0, "t": "CORRER"},
		"light": {"c": Vector2(s.x - 120, s.y - 310), "r": 50.0, "t": "LUZ"},
	}

func _process(_d: float) -> void:
	_canvas.queue_redraw()

func _on_draw() -> void:
	var font := ThemeDB.fallback_font
	# barras de bateria e energia
	_canvas.draw_rect(Rect2(20, 56, 200, 14), Color(0, 0, 0, 0.6))
	_canvas.draw_rect(Rect2(20, 56, 200.0 * batt / 100.0, 14), Color(1.0, 0.9, 0.4))
	_canvas.draw_string(font, Vector2(228, 69), "Lanterna", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	_canvas.draw_rect(Rect2(20, 78, 200, 10), Color(0, 0, 0, 0.6))
	_canvas.draw_rect(Rect2(20, 78, 200.0 * stam / 100.0, 10), Color(0.4, 0.8, 1.0))
	_canvas.draw_string(font, Vector2(228, 88), "Energia", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	if not touch_mode:
		return
	var defs := _btn_defs()
	for k in defs:
		var c: Vector2 = defs[k]["c"]
		var pressed := _btn_ids.has(k)
		_canvas.draw_circle(c, defs[k]["r"], Color(1, 1, 1, 0.28 if pressed else 0.12))
		_canvas.draw_arc(c, defs[k]["r"], 0, TAU, 32, Color(1, 1, 1, 0.5), 3.0)
		_canvas.draw_string(font, c + Vector2(-60, 7), defs[k]["t"], HORIZONTAL_ALIGNMENT_CENTER, 120, 18)
	var base := _joy_origin if _joy_id != -1 else Vector2(170, get_viewport().get_visible_rect().size.y - 150)
	_canvas.draw_circle(base, JOY_R, Color(1, 1, 1, 0.1))
	_canvas.draw_arc(base, JOY_R, 0, TAU, 32, Color(1, 1, 1, 0.4), 3.0)
	var knob := _joy_pos if _joy_id != -1 else base
	if _joy_id != -1:
		knob = base + (_joy_pos - base).limit_length(JOY_R)
	_canvas.draw_circle(knob, 34.0, Color(1, 1, 1, 0.35))

# ---------- entrada ----------
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		touch_mode = true
		if e.pressed:
			_touch_down(e.index, e.position)
		else:
			_touch_up(e.index)
	elif e is InputEventScreenDrag:
		_touch_drag(e.index, e.position, e.relative)
	elif e is InputEventMouseMotion and not touch_mode and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_accum += e.relative
	elif e is InputEventMouseButton and e.pressed and not touch_mode and not _end.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_E:
			interact_pressed.emit()
		elif e.keycode == KEY_F:
			light_pressed.emit()

func _touch_down(id: int, p: Vector2) -> void:
	if _end.visible:
		return
	var defs := _btn_defs()
	for k in defs:
		if p.distance_to(defs[k]["c"]) <= defs[k]["r"] + 14.0:
			_btn_ids[k] = id
			if k == "interact":
				interact_pressed.emit()
			elif k == "light":
				light_pressed.emit()
			elif k == "sprint":
				sprint_held = true
			return
	var s := get_viewport().get_visible_rect().size
	if p.x < s.x * 0.45:
		if _joy_id == -1:
			_joy_id = id
			_joy_origin = p
			_joy_pos = p
	elif _look_id == -1:
		_look_id = id

func _touch_up(id: int) -> void:
	for k in _btn_ids.keys():
		if _btn_ids[k] == id:
			_btn_ids.erase(k)
			if k == "sprint":
				sprint_held = false
	if id == _joy_id:
		_joy_id = -1
		move_vec = Vector2.ZERO
	if id == _look_id:
		_look_id = -1

func _touch_drag(id: int, p: Vector2, rel: Vector2) -> void:
	if id == _joy_id:
		_joy_pos = p
		var v := (p - _joy_origin).limit_length(JOY_R) / JOY_R
		move_vec = v if v.length() > 0.15 else Vector2.ZERO
	elif id == _look_id:
		look_accum += rel
