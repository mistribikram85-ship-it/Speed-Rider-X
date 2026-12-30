extends Node3D

const Player := preload("res://scripts/player.gd")
const Bikes := preload("res://scripts/bikes.gd")
const LANES := [1.75, -1.75, 5.25, -5.25]

var players: MultiplayerSpawner
var _holders := {}
var _scenery: Array = []
var _sky: MeshInstance3D
var _my_bike := 0
var _menu_bg: CanvasLayer
var _picker: Control
var _spawned := {}   # server: peer id -> true
var _mat_cache := {}

func _box(parent: Node, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var key := color.to_html()
	if not _mat_cache.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_mat_cache[key] = mat
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _mat_cache[key]
	m.position = pos
	parent.add_child(m)
	return m

func _tree(pos: Vector3) -> Node3D:
	var tree := Node3D.new()
	tree.position = pos
	add_child(tree)
	var h := randf_range(5, 10)
	_box(tree, Vector3(0.5, 2, 0.5), Vector3(0, 1, 0), Color(0.3, 0.18, 0.1))
	for k in 4:
		var w := 3.2 - k * 0.7
		_box(tree, Vector3(w, h / 4.0, w), Vector3(0, 2 + k * h / 4.0, 0), Color(0.08, 0.25, 0.14))
	return tree

# Sunset picture far ahead; it moves with the player so it never gets closer
func _make_sky() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(700, 700.0 * 300 / 1408)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = preload("res://assets/sky.jpg")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_fog = true
	quad.material = mat
	var m := MeshInstance3D.new()
	m.mesh = quad
	m.position = Vector3(0, quad.size.y / 2.0 - 12, -250)
	add_child(m)
	return m

func _make_spawner(title: String, fn: Callable) -> MultiplayerSpawner:
	var holder := Node3D.new()
	holder.name = title
	add_child(holder)
	_holders[title] = holder
	var sp := MultiplayerSpawner.new()
	sp.name = title + "Spawner"
	sp.spawn_function = fn
	add_child(sp)
	sp.spawn_path = sp.get_path_to(holder)
	return sp

# z position of the rearmost player, so late joiners start near the others
func _rear_z() -> float:
	var z := -INF
	for p in _holders["Players"].get_children():
		z = maxf(z, p.position.z)
	return z if z > -INF else 0.0

func _ready() -> void:
	players = _make_spawner("Players", func(data):
		var p := Player.new()
		p.name = str(data[0])
		p.owner_id = data[0]
		p.bike = data[2]
		p.position = Vector3(data[3], 0, data[1])
		return p)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.44, 0.46, 0.53)
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.42, 0.4)
	env.fog_density = 0.004
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)

	_box(self, Vector3(300, 0.1, 100000), Vector3(0, -0.2, -49000), Color(0.25, 0.45, 0.2))
	_box(self, Vector3(15, 0.1, 100000), Vector3(0, -0.1, -49000), Color(0.18, 0.18, 0.2))

	for i in 25:
		for lx in [-3.5, 0.0, 3.5]:
			_scenery.append(_box(self, Vector3(0.2, 0.02, 4), Vector3(lx, 0, -i * 10), Color.WHITE))
		for side in [-1.0, 1.0]:
			var kerb := Color(0.8, 0.05, 0.05) if i % 2 == 0 else Color.WHITE
			_scenery.append(_box(self, Vector3(0.5, 0.06, 10), Vector3(side * 7.75, -0.03, -i * 10), kerb))
			_scenery.append(_box(self, Vector3(0.4, 1.0, 9.8), Vector3(side * 9.5, 0.4, -i * 10), Color(0.6, 0.6, 0.62)))
			for row in [12.0, 17.0]:
				_scenery.append(_tree(Vector3(side * (row + randf_range(-1, 1)), 0, -i * 10 - randf_range(0, 6))))

	_sky = _make_sky()

	_menu_bg = CanvasLayer.new()
	_menu_bg.layer = -1
	add_child(_menu_bg)
	var bg := TextureRect.new()
	bg.texture = preload("res://assets/menu.jpg")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_menu_bg.add_child(bg)

	var ui := CanvasLayer.new()
	add_child(ui)
	_picker = _make_picker()
	ui.add_child(_picker)
	var box := VBoxContainer.new()
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.offset_left = -420
	box.offset_right = -20
	box.offset_top = 20
	box.offset_bottom = 220
	ui.add_child(box)
	var info := Label.new()
	var ip := LineEdit.new()
	ip.placeholder_text = "Host IP or wss:// URL"
	ip.text = Net.SERVER_URL
	var h := Button.new()
	h.text = "HOST"
	var j := Button.new()
	j.text = "JOIN"
	for n in [info, ip, h, j]:
		box.add_child(n)
	h.pressed.connect(func(): Net.host())
	j.pressed.connect(func(): _try_join(ip.text))
	Net.status.connect(func(t):
		info.text = t
		var on: bool = t in ["Hosting", "Connected"]
		for n in [ip, h, j, _picker]:
			n.visible = not on
		_menu_bg.visible = not on)

	# A player is spawned only once we know which bike they picked
	Net.player_joined.connect(func(id):
		if id == multiplayer.get_unique_id():
			_spawn_player(id, _my_bike))

	multiplayer.connected_to_server.connect(func():
		choose_bike.rpc_id(1, _my_bike))

	Net.player_left.connect(func(id):
		_spawned.erase(id)
		var p := get_node_or_null("Players/%d" % id)
		if p:
			p.queue_free())

	Net.disconnected.connect(func():
		_spawned.clear()
		for holder in _holders.values():
			for child in holder.get_children():
				child.queue_free())

	# Online server: godot --headless -- --server
	if "--server" in OS.get_cmdline_user_args():
		Engine.max_fps = 60
		Net.host(true)

func _spawn_player(id: int, bike: int) -> void:
	if _spawned.has(id):
		return
	_spawned[id] = true
	# First free lane, so nobody starts inside another bike
	var used := []
	for p in _holders["Players"].get_children():
		if not p.is_queued_for_deletion():
			used.append(snappedf(p.position.x, 0.01))
	var x: float = LANES[0]
	for lane in LANES:
		if not lane in used:
			x = lane
			break
	players.spawn([id, _rear_z(), clampi(bike, 0, Bikes.LIST.size() - 1), x])

@rpc("any_peer", "call_remote", "reliable")
func choose_bike(bike: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id in multiplayer.get_peers():
		_spawn_player(id, bike)

func _make_picker() -> Control:
	var row := HBoxContainer.new()
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.anchor_right = 1.0
	row.offset_left = 20
	row.offset_right = -20
	row.offset_top = -250
	row.offset_bottom = -20
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	var group := ButtonGroup.new()
	for i in Bikes.LIST.size():
		var b := Button.new()
		b.text = Bikes.LIST[i].name
		b.icon = Bikes.LIST[i].tex
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size = Vector2(270, 230)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == _my_bike
		b.add_theme_font_size_override("font_size", 28)
		var on := StyleBoxFlat.new()
		on.bg_color = Color(0.1, 0.35, 0.5, 0.9)
		on.border_color = Color(0.3, 0.9, 1.0)
		on.set_border_width_all(6)
		b.add_theme_stylebox_override("pressed", on)
		b.pressed.connect(func(): _my_bike = i)
		row.add_child(b)
	return row

func _try_join(text: String) -> void:
	var addr := text.strip_edges()
	if addr == "":
		addr = Net.SERVER_URL
	if addr == "":
		Net.status.emit("Enter a server address")
		return
	Net.join(addr)

# Scenery stays in the world; it is only recycled around the local player
func _process(_dt: float) -> void:
	var local_p := get_node_or_null("Players/%d" % multiplayer.get_unique_id())
	if local_p == null:
		return
	var z: float = local_p.position.z
	for s in _scenery:
		s.position.z = wrapf(s.position.z, z - 230.0, z + 20.0)
	_sky.position.z = z - 250.0
