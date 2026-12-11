class_name SnakeGame
extends Control
## The old phone classic. Swipe on the board, use the arrow buttons, the
## D-pad or the arrow keys. Gets faster as you eat. Every 5 points wins £2.

signal finished(score: int)

const W := 16
const H := 16
var best := 0
var _snake: Array = []
var _dir := Vector2i(1, 0)
var _next_dir := Vector2i(1, 0)
var _food := Vector2i(10, 8)
var _score := 0
var _t := 0.0
var _running := false
var _over := false
var _swipe_from := Vector2.INF
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _reset() -> void:
	_snake = [Vector2i(5, 8), Vector2i(4, 8), Vector2i(3, 8)]
	_dir = Vector2i(1, 0)
	_next_dir = _dir
	_score = 0
	_over = false
	_place_food()


func _place_food() -> void:
	while true:
		_food = Vector2i(_rng.randi_range(0, W - 1), _rng.randi_range(0, H - 1))
		if not _snake.has(_food):
			return


func press(what: String) -> void:
	match what:
		"UP": _turn(Vector2i(0, -1))
		"DOWN": _turn(Vector2i(0, 1))
		"LEFT": _turn(Vector2i(-1, 0))
		"RIGHT": _turn(Vector2i(1, 0))
		"GO":
			if _over or not _running:
				_reset()
				_running = true


func _turn(d: Vector2i) -> void:
	if not _running:
		_running = true
		if _over:
			_reset()
	if d + _dir != Vector2i.ZERO:
		_next_dir = d


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_swipe_from = event.position
			if not _running:
				press("GO")
		accept_event()
	elif event is InputEventScreenDrag and _swipe_from != Vector2.INF:
		var d: Vector2 = event.position - _swipe_from
		if d.length() > 30.0:
			if absf(d.x) > absf(d.y):
				_turn(Vector2i(signi(int(d.x)), 0))
			else:
				_turn(Vector2i(0, signi(int(d.y))))
			_swipe_from = event.position
		accept_event()


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	if Input.is_action_just_pressed("ui_up"): _turn(Vector2i(0, -1))
	if Input.is_action_just_pressed("ui_down"): _turn(Vector2i(0, 1))
	if Input.is_action_just_pressed("ui_left"): _turn(Vector2i(-1, 0))
	if Input.is_action_just_pressed("ui_right"): _turn(Vector2i(1, 0))
	if _running and not _over:
		_t += dt
		var step := maxf(0.06, 0.2 - _score * 0.006)
		if _t >= step:
			_t = 0.0
			_step()
	queue_redraw()


func _step() -> void:
	_dir = _next_dir
	var head: Vector2i = _snake[0] + _dir
	if head.x < 0 or head.y < 0 or head.x >= W or head.y >= H or _snake.has(head):
		_over = true
		_running = false
		if Game.audio:
			Game.audio.play("thud", -4.0)
		best = maxi(best, _score)
		finished.emit(_score)
		return
	_snake.push_front(head)
	if head == _food:
		_score += 1
		if Game.audio:
			Game.audio.play("click", -6.0, 1.6)
		_place_food()
	else:
		_snake.pop_back()


func _draw() -> void:
	var cell := floorf(minf(size.x / W, (size.y - 30.0) / H))
	var off := Vector2((size.x - cell * W) * 0.5, 30.0)
	draw_rect(Rect2(off, Vector2(cell * W, cell * H)), Color(0.55, 0.65, 0.3))
	for s in _snake:
		draw_rect(Rect2(off + Vector2(s) * cell + Vector2(1, 1), Vector2(cell - 2, cell - 2)), Color(0.08, 0.12, 0.05))
	draw_rect(Rect2(off + Vector2(_food) * cell + Vector2(3, 3), Vector2(cell - 6, cell - 6)), Color(0.15, 0.2, 0.08))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(off.x, 22), "Score %d   Best %d" % [_score, best], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	if not _running:
		var msg := "GAME OVER - tap or GO" if _over else "Tap or press GO to start"
		draw_string(font, off + Vector2(10, cell * H * 0.5), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.05, 0.08, 0.03))
