extends Node3D

const Bikes := preload("res://scripts/bikes.gd")
const BIKE_WIDTH := 2.6      # metres

const SYNC_INTERVAL := 0.05   # server -> clients, 20Hz
const SEND_INTERVAL := 0.05   # client -> server, 20Hz (3x less traffic than per-frame)
const MAX_PENDING := 120      # client: unacknowledged inputs kept
const MAX_QUEUE := 12         # server: inputs waiting to be simulated
const RESEND := 6             # inputs repeated per packet (covers one lost packet)

var owner_id := 1
var bike := 0
var speed := 0.0
var dead := false
var score := 0.0
var safe_time := 0.0          # server: no crash right after respawn
var _hud: Label

# Own player on a client
var _seq := 0
var _pending: Array = []      # [seq, steer, gas]
var _send_accum := 0.0

# Server side, for remote players
var _queue: Array = []
var _last_queued := 0
var _ack := 0
var _sync_accum := 0.0

# Remote player on a client
var _target_pos: Vector3
var _target_speed := 0.0
var _has_target := false

# Touch controls
var _touches := {}
var _touch_buttons := {}

func _box(parent: Node, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	parent.add_child(m)
	return m

func _ready() -> void:
	add_to_group("players")
	var info: Dictionary = Bikes.LIST[bike]
	var tex: Texture2D = info.tex
	var body := Sprite3D.new()
	body.texture = tex
	body.pixel_size = BIKE_WIDTH / tex.get_width()
	body.position.y = tex.get_height() * body.pixel_size / 2.0
	body.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	body.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	add_child(body)
	if owner_id == multiplayer.get_unique_id():
		body.hide()
		var cam := Camera3D.new()
		cam.fov = 75
		cam.position.y = 1.7
		add_child(cam)
		cam.make_current()

		var rig := Node3D.new()
		cam.add_child(rig)
		_box(rig, Vector3(1.3, 0.07, 0.07), Vector3(0, -0.5, -1.1), Color(0.1, 0.1, 0.1))
		_box(rig, Vector3(0.5, 0.25, 0.3), Vector3(0, -0.62, -1.15), info.color)
		for s in [-1, 1]:
			_box(rig, Vector3(0.18, 0.14, 0.22), Vector3(s * 0.55, -0.48, -1.05), Color(0.05, 0.05, 0.05))
			_box(rig, Vector3(0.24, 0.12, 0.03), Vector3(s * 0.6, -0.28, -1.2), Color(0.7, 0.8, 0.9))

		_setup_hud()
		_setup_touch_controls()

func _setup_hud() -> void:
	var ui := CanvasLayer.new()
	ui.name = "HUD"
	add_child(ui)
	_hud = Label.new()
	_hud.position = Vector2(30, 20)
	_hud.add_theme_font_size_override("font_size", 36)
	ui.add_child(_hud)

	var pic := TextureRect.new()   # the bike you picked
	pic.texture = Bikes.LIST[bike].tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.position = Vector2(30, 120)
	pic.size = Vector2(180, 150)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(pic)

func _setup_touch_controls() -> void:
	var ui := CanvasLayer.new()
	ui.name = "LocalUI"
	add_child(ui)
	_make_button(ui, "left", "<", Vector2(30, -140))
	_make_button(ui, "right", ">", Vector2(180, -140))
	_make_button(ui, "brake", "BRAKE", Vector2(-300, -140))
	_make_button(ui, "gas", "GAS", Vector2(-150, -140))

func _make_button(ui: Node, key: String, text: String, offset: Vector2) -> void:
	var b := Button.new()
	b.text = text
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.anchor_left = 0.0 if offset.x >= 0 else 1.0
	b.anchor_right = b.anchor_left
	b.offset_left = offset.x
	b.offset_right = offset.x + 130
	b.offset_top = offset.y
	b.offset_bottom = offset.y + 100
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_font_size_override("font_size", 32)
	ui.add_child(b)
	_touch_buttons[key] = b

func _input(e: InputEvent) -> void:
	if owner_id != multiplayer.get_unique_id():
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if dead:
				_try_respawn()
				return
			_touches[e.index] = e.position
		else:
			_touches.erase(e.index)
	elif e is InputEventScreenDrag:
		_touches[e.index] = e.position

func _try_respawn() -> void:
	if multiplayer.is_server():
		_server_respawn()
	else:
		request_respawn.rpc_id(1)

func _held(key: String) -> bool:
	if not _touch_buttons.has(key):
		return false
	var rect: Rect2 = _touch_buttons[key].get_global_rect()
	for p in _touches.values():
		if rect.has_point(p):
			return true
	return false

func _physics_process(dt: float) -> void:
	var is_mine := owner_id == multiplayer.get_unique_id()
	var is_server := multiplayer.is_server()
	safe_time = maxf(0.0, safe_time - dt)

	if dead:
		_queue.clear()
		_pending.clear()
		_send_accum = 0.0
		if is_mine and Input.is_action_just_pressed("ui_accept"):
			_try_respawn()
	elif is_mine:
		var s := 0.0
		if _held("left") or Input.is_action_pressed("ui_left"): s -= 1.0
		if _held("right") or Input.is_action_pressed("ui_right"): s += 1.0
		var g := -0.25   # coasting
		if _held("gas") or Input.is_action_pressed("ui_up"): g = 1.0
		if _held("brake") or Input.is_action_pressed("ui_down"): g = -1.0
		_apply_movement(s, g, dt)   # host: authoritative, client: prediction
		# Score is added here only, never during input replay
		score += speed * dt * (2.0 if speed > 28.0 else 1.0)
		if not is_server:
			_seq += 1
			_pending.append([_seq, s, g])
			if _pending.size() > MAX_PENDING:
				_pending.pop_front()
			_send_accum += dt
			if _send_accum >= SEND_INTERVAL:
				_send_accum = 0.0
				send_input.rpc_id(1, _pending.slice(-RESEND))
	elif is_server:
		# One input per tick, two if a backlog has built up (batches are 3 inputs)
		var n := 2 if _queue.size() > 4 else 1
		for i in mini(n, _queue.size()):
			var cmd: Array = _queue.pop_front()
			_apply_movement(cmd[1], cmd[2], dt)
			_ack = cmd[0]

	if is_server:
		_sync_accum += dt
		if _sync_accum >= SYNC_INTERVAL:
			_sync_accum = 0.0
			sync_state.rpc(position, speed, _ack)

func _apply_movement(s: float, g: float, dt: float) -> void:
	speed = clampf(speed + g * 12.0 * dt, 0.0, 60.0)
	position.x = clampf(position.x + s * 8.0 * dt, -6.8, 6.8)
	position.z -= speed * dt

func _process(dt: float) -> void:
	if _hud:
		_hud.text = "SCORE %d\n%d km/h   %.2f km" % [int(score), int(speed * 3.6), maxf(0.0, -position.z) / 1000.0]
		if dead:
			_hud.text += "\n\nCRASH! Tap to respawn"
	if not _has_target or owner_id == multiplayer.get_unique_id():
		return
	# Move forward with the known speed, then correct smoothly (no trailing lag)
	_target_pos.z -= _target_speed * dt
	position.z -= _target_speed * dt
	var t := 1.0 - exp(-15.0 * dt)
	position = position.lerp(_target_pos, t)
	speed = _target_speed

@rpc("any_peer", "call_remote", "unreliable_ordered")
func send_input(cmds: Array) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != owner_id or cmds.size() > RESEND:
		return
	for c in cmds:
		if not (c is Array and c.size() == 3 and c[0] is int and c[1] is float and c[2] is float):
			continue
		if c[0] <= _last_queued or not is_finite(c[1]) or not is_finite(c[2]):
			continue
		_last_queued = c[0]
		_queue.append([c[0], clampf(c[1], -1.0, 1.0), clampf(c[2], -1.0, 1.0)])
	while _queue.size() > MAX_QUEUE:
		_queue.pop_front()

@rpc("authority", "call_remote", "unreliable_ordered")
func sync_state(p: Vector3, v: float, ack: int) -> void:
	if owner_id == multiplayer.get_unique_id():
		# Reconcile: take server state, then replay inputs it has not seen yet
		while not _pending.is_empty() and _pending[0][0] <= ack:
			_pending.pop_front()
		position = p
		speed = v
		var step := 1.0 / Engine.physics_ticks_per_second
		if dead:
			return
		for cmd in _pending:
			_apply_movement(cmd[1], cmd[2], step)
		return
	if not _has_target or position.distance_to(p) > 10.0:
		position = p
	_target_pos = p
	_target_speed = v
	_has_target = true

@rpc("authority", "call_local", "reliable")
func set_dead(v: bool) -> void:
	dead = v
	_pending.clear()
	_send_accum = 0.0
	if dead:
		speed = 0.0

@rpc("any_peer", "call_remote", "reliable")
func request_respawn() -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_remote_sender_id() != owner_id:
		return
	_server_respawn()

func _server_respawn() -> void:
	if not dead:
		return
	speed = 0.0
	safe_time = 2.0
	_queue.clear()
	position = Vector3(1.75, 0.0, position.z - 30.0)
	set_dead.rpc(false)
	sync_state.rpc(position, speed, _ack)
