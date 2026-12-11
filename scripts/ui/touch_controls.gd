class_name TouchControls
extends Control
## On-screen controls for phones: a floating left stick, a camera-drag area on
## the right and context buttons. All multitouch is handled here, and buttons
## simply press the same Input actions a keyboard or gamepad would, so the
## rest of the game never needs to know where input came from.
##
## Layout respects settings: button_scale, button_opacity, left_handed, steer_mode.

const STICK_RADIUS := 85.0

var enabled := true
var mode := "foot"   # foot | car

# Button: {id, label, action, pos (offset from the anchor corner), r, modes, kind, anchor}
var _buttons: Array = []
var _touch_button := {}       # touch index -> button id
var _toggled := {}            # button id -> bool
var _stick_touch := -1
var _stick_origin := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _look_touch := -1
var _font: Font


func _ready() -> void:
	Game.touch = self
	_fit_screen()
	get_viewport().size_changed.connect(_fit_screen)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_define_buttons()
	Events.player_entered_vehicle.connect(func(_v): _set_mode("car"))
	Events.player_exited_vehicle.connect(func(_v): _set_mode("foot"))
	Events.settings_changed.connect(queue_redraw)


## Cover the whole screen. (Anchors alone left this Control at 0x0 inside a
## CanvasLayer, which put every button off-screen in v0.1.)
func _fit_screen() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	queue_redraw()


func _define_buttons() -> void:
	# anchor: "br" bottom-right, "bl" bottom-left, "tr" top-right (mirrored when left-handed)
	_buttons = [
		{"id": "jump", "label": "JUMP", "action": "jump", "pos": Vector2(-105, -115), "r": 58.0, "modes": ["foot"], "kind": "hold", "anchor": "br"},
		{"id": "punch", "label": "PUNCH", "action": "attack", "pos": Vector2(-255, -235), "r": 48.0, "modes": ["foot"], "kind": "hold", "anchor": "br"},
		{"id": "sprint", "label": "RUN", "action": "sprint", "pos": Vector2(-245, -85), "r": 46.0, "modes": ["foot"], "kind": "toggle", "anchor": "br"},
		{"id": "enter", "label": "ENTER", "action": "interact", "pos": Vector2(-115, -265), "r": 50.0, "modes": ["foot"], "kind": "hold", "anchor": "br"},
		{"id": "gas", "label": "GAS", "action": "accelerate", "pos": Vector2(-100, -125), "r": 72.0, "modes": ["car"], "kind": "hold", "anchor": "br"},
		{"id": "brake", "label": "BRAKE", "action": "brake", "pos": Vector2(-255, -95), "r": 58.0, "modes": ["car"], "kind": "hold", "anchor": "br"},
		{"id": "handbrake", "label": "H.BRAKE", "action": "handbrake", "pos": Vector2(-115, -295), "r": 48.0, "modes": ["car"], "kind": "hold", "anchor": "br"},
		{"id": "exit", "label": "EXIT", "action": "interact", "pos": Vector2(-260, -245), "r": 42.0, "modes": ["car"], "kind": "hold", "anchor": "br"},
		{"id": "horn", "label": "HORN", "action": "horn", "pos": Vector2(-380, -80), "r": 36.0, "modes": ["car"], "kind": "hold", "anchor": "br"},
		{"id": "left", "label": "<", "action": "move_left", "pos": Vector2(105, -115), "r": 62.0, "modes": ["car_arrows"], "kind": "hold", "anchor": "bl"},
		{"id": "right", "label": ">", "action": "move_right", "pos": Vector2(255, -115), "r": 62.0, "modes": ["car_arrows"], "kind": "hold", "anchor": "bl"},
		{"id": "wpn", "label": "WPN", "action": "weapon_next", "pos": Vector2(-390, -270), "r": 36.0, "modes": ["foot"], "kind": "hold", "anchor": "br"},
		{"id": "talk", "label": "TALK", "action": "talk", "pos": Vector2(-380, -150), "r": 44.0, "modes": ["foot", "car"], "kind": "hold", "anchor": "br"},
		{"id": "gear", "label": "D", "action": "gear", "pos": Vector2(-385, -205), "r": 38.0, "modes": ["car"], "kind": "hold", "anchor": "br"},
		{"id": "phone", "label": "PHONE", "action": "phone", "pos": Vector2(-44, 120), "r": 34.0, "modes": ["foot", "car", "ride"], "kind": "hold", "anchor": "tr"},
		{"id": "skip", "label": "SKIP", "action": "skip", "pos": Vector2(-110, -120), "r": 60.0, "modes": ["ride"], "kind": "hold", "anchor": "br"},
		{"id": "rexit", "label": "EXIT", "action": "interact", "pos": Vector2(-250, -110), "r": 46.0, "modes": ["ride"], "kind": "hold", "anchor": "br"},
		{"id": "radio", "label": "RADIO", "action": "radio", "pos": Vector2(-44, 196), "r": 32.0, "modes": ["car"], "kind": "hold", "anchor": "tr"},
		{"id": "pause", "label": "II", "action": "pause", "pos": Vector2(-44, 44), "r": 30.0, "modes": ["foot", "car"], "kind": "hold", "anchor": "tr"},
	]


func _set_mode(m: String) -> void:
	mode = m
	release_all()
	queue_redraw()


## Release every action the touch layer may be holding (mode switches, menus).
func release_all() -> void:
	for b in _buttons:
		Input.action_release(b.action)
	for a in ["move_left", "move_right", "move_forward", "move_back", "sprint"]:
		Input.action_release(a)
	_touch_button.clear()
	_toggled.clear()
	_stick_touch = -1
	_look_touch = -1
	_stick_vec = Vector2.ZERO


func set_enabled(on: bool) -> void:
	enabled = on
	visible = on
	release_all()


func _steer_mode() -> String:
	# Planes always fly with the stick (up/down pitches, left/right banks).
	if _flying():
		return "stick"
	return str(Game.settings.steer_mode)


func _flying() -> bool:
	return mode == "car" and Game.player != null and Game.player.vehicle != null and Game.player.vehicle.kind() == "plane"


func _button_visible(b: Dictionary) -> bool:
	var modes: Array = b.modes
	if mode == "car" and _steer_mode() == "arrows" and modes.has("car_arrows"):
		return true
	if not modes.has(mode):
		return false
	if b.id == "enter":
		return Game.player != null and Game.player.nearby_vehicle != null
	if b.id == "talk" and mode == "car":
		return Game.player != null and not Game.player.drive_thru.is_empty()
	if b.id == "talk":
		return Game.player != null and Game.player.nearby_vehicle == null and (Game.player.nearby_npc != null or Game.player.at_home or not Game.player.nearby_shop.is_empty())
	if b.id == "gear":
		return Game.player != null and Game.player.vehicle != null and Game.player.vehicle.kind() in ["road", "boat"]
	return true


func _button_center(b: Dictionary) -> Vector2:
	var s: float = Game.settings.button_scale
	var vp := size
	var off: Vector2 = b.pos * s
	if b.id == "talk" and mode == "car":
		off = Vector2(-500, -150) * s   # clear of the pedals and the gear stick
	var left_handed: bool = Game.settings.left_handed
	var anchor: String = b.anchor
	if left_handed and anchor != "tr":
		anchor = "bl" if anchor == "br" else "br"
		off.x = -off.x
	match anchor:
		"br":
			return Vector2(vp.x + off.x, vp.y + off.y)
		"bl":
			return Vector2(off.x, vp.y + off.y)
		_:
			return Vector2(vp.x + off.x, off.y)


func _button_at(pos: Vector2) -> Dictionary:
	var s: float = Game.settings.button_scale
	for b in _buttons:
		if not _button_visible(b):
			continue
		if pos.distance_to(_button_center(b)) <= b.r * s * 1.1:
			return b
	return {}


func _button_by_id(id: String) -> Dictionary:
	for b in _buttons:
		if b.id == id:
			return b
	return {}


func _in_stick_zone(pos: Vector2) -> bool:
	if mode == "car" and _steer_mode() != "stick":
		return false
	var left_handed: bool = Game.settings.left_handed
	var on_side := pos.x < size.x * 0.42 if not left_handed else pos.x > size.x * 0.58
	return on_side and pos.y > size.y * 0.3


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if Game.using_gamepad and not (event is InputEventScreenTouch and event.pressed):
		return
	if event is InputEventScreenTouch:
		_on_touch(make_input_local(event) as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_on_drag(make_input_local(event) as InputEventScreenDrag)


func _on_touch(te: InputEventScreenTouch) -> void:
	var pos := te.position
	if te.pressed:
		var b := _button_at(pos)
		if not b.is_empty():
			_touch_button[te.index] = b.id
			if b.kind == "toggle":
				var on: bool = not _toggled.get(b.id, false)
				_toggled[b.id] = on
				if on:
					Input.action_press(b.action)
				else:
					Input.action_release(b.action)
			else:
				Input.action_press(b.action)
			get_viewport().set_input_as_handled()
			queue_redraw()
			return
		if _stick_touch == -1 and _in_stick_zone(pos):
			_stick_touch = te.index
			_stick_origin = pos
			_stick_vec = Vector2.ZERO
		elif _look_touch == -1:
			_look_touch = te.index
		return
	if _touch_button.has(te.index):
		var b2 := _button_by_id(_touch_button[te.index])
		_touch_button.erase(te.index)
		if b2.kind != "toggle":
			# Only release if no other finger holds the same action.
			var still_held := false
			for idx in _touch_button.keys():
				if _button_by_id(_touch_button[idx]).action == b2.action:
					still_held = true
			if not still_held:
				Input.action_release(b2.action)
		queue_redraw()
	elif te.index == _stick_touch:
		_stick_touch = -1
		_stick_vec = Vector2.ZERO
		_apply_stick()
	elif te.index == _look_touch:
		_look_touch = -1


func _on_drag(de: InputEventScreenDrag) -> void:
	if de.index == _stick_touch:
		var d := de.position - _stick_origin
		var r := STICK_RADIUS * float(Game.settings.button_scale)
		if d.length() > r:
			# Let the stick base follow the finger so it never "runs out".
			_stick_origin = de.position - d.normalized() * r
			d = d.normalized() * r
		_stick_vec = d / r
		_apply_stick()
	elif de.index == _look_touch:
		Game.look_delta += de.relative


func _apply_stick() -> void:
	var v := _stick_vec
	# Small dead zone.
	if v.length() < 0.12:
		v = Vector2.ZERO
	_set_axis("move_left", "move_right", v.x)
	if mode == "car" and not _flying():
		Input.action_release("move_forward")
		Input.action_release("move_back")
	else:
		_set_axis("move_forward", "move_back", v.y)
	queue_redraw()


func _set_axis(neg: String, pos: String, value: float) -> void:
	if value < -0.01:
		Input.action_press(neg, -value)
		Input.action_release(pos)
	elif value > 0.01:
		Input.action_press(pos, value)
		Input.action_release(neg)
	else:
		Input.action_release(neg)
		Input.action_release(pos)


func _process(_delta: float) -> void:
	# Redraw when the ENTER button appears or disappears.
	if mode != "car" or Input.is_action_just_pressed("gear"):
		queue_redraw()


func _draw() -> void:
	if not enabled or Game.using_gamepad:
		return
	var alpha: float = Game.settings.button_opacity
	var s: float = Game.settings.button_scale
	# Stick.
	if mode == "foot" or _steer_mode() == "stick":
		var left_handed: bool = Game.settings.left_handed
		var rest := Vector2(160 * s, size.y - 160 * s)
		if left_handed:
			rest.x = size.x - 160 * s
		var base := _stick_origin if _stick_touch != -1 else rest
		var r := STICK_RADIUS * s
		draw_circle(base, r, Color(0, 0, 0, 0.25 * alpha))
		draw_arc(base, r, 0, TAU, 48, Color(1, 1, 1, 0.6 * alpha), 3.0, true)
		var knob := base + _stick_vec * r
		if mode == "car" and not _flying():
			knob = base + Vector2(_stick_vec.x * r, 0)
		draw_circle(knob, r * 0.42, Color(1, 1, 1, 0.55 * alpha))
	# Buttons.
	for b in _buttons:
		if not _button_visible(b):
			continue
		var c := _button_center(b)
		var r2: float = b.r * s
		var pressed: bool = _touch_button.values().has(b.id) or _toggled.get(b.id, false)
		var fill := Color(1, 1, 1, 0.45 * alpha) if pressed else Color(0.05, 0.06, 0.08, 0.35 * alpha)
		if b.id == "enter" and Game.player and Game.player.nearby_vehicle and Game.player.nearby_vehicle.locked:
			fill = Color(0.6, 0.2, 0.1, 0.5 * alpha)
		draw_circle(c, r2, fill)
		draw_arc(c, r2, 0, TAU, 40, Color(1, 1, 1, 0.75 * alpha), 2.5, true)
		var label: String = b.label
		if b.id == "gear" and Game.player and Game.player.vehicle:
			label = "R" if Game.player.vehicle.gear < 0 else "D"
			if Game.player.vehicle.gear < 0:
				fill = Color(0.85, 0.3, 0.1, 0.55 * alpha)
				draw_circle(c, r2, fill)
		if b.id == "enter" and Game.player and Game.player.nearby_vehicle and Game.player.nearby_vehicle.locked:
			label = "STEAL"
		if b.id == "talk" and Game.player and Game.player.nearby_npc == null:
			label = "HOME" if Game.player.at_home else "SHOP"
			if mode == "car":
				label = "ORDER"
		if b.id == "punch" and Game.player:
			label = "SHOOT" if WeaponData.is_gun(Game.player.weapon) else ("PUNCH" if Game.player.weapon == "fists" else "HIT")
		var fs := int(clampf(r2 * 0.36, 14, 30))
		var tw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(_font, c + Vector2(-tw * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, minf(1.0, alpha + 0.35)))
