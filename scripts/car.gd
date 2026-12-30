extends Node3D
# Traffic for SOLO play only. Real 3D cars built in code.
# Right lanes drive with you, left lanes come towards you.

const LANES := [-5.25, -1.75, 1.75, 5.25]
const HORN := preload("res://assets/horn.wav")
# Outlines seen from the side: x = length (front is negative), y = height
const SHAPES := [
	{ # green GT coupe
		"body": [Vector2(-2.3, 0.3), Vector2(-2.3, 0.65), Vector2(-1.9, 0.82), Vector2(-0.7, 0.98), Vector2(1.6, 1.02), Vector2(2.25, 0.95), Vector2(2.3, 0.3)],
		"glass": [Vector2(-0.75, 0.97), Vector2(0.0, 1.38), Vector2(0.7, 1.4), Vector2(1.65, 1.02)],
		"paint": Color(0.04, 0.38, 0.2), "trim": Color(0.03, 0.03, 0.035), "wing": 1.3},
	{ # black and orange prototype
		"body": [Vector2(-2.4, 0.22), Vector2(-2.3, 0.5), Vector2(-1.3, 0.78), Vector2(-0.6, 0.6), Vector2(0.9, 0.68), Vector2(2.2, 0.8), Vector2(2.3, 0.22)],
		"glass": [Vector2(-0.8, 0.62), Vector2(-0.2, 1.05), Vector2(0.45, 1.08), Vector2(1.2, 0.7)],
		"paint": Color(0.05, 0.05, 0.06), "trim": Color(1.0, 0.35, 0.02), "wing": 1.2},
	{ # red and white hatchback
		"body": [Vector2(-2.05, 0.32), Vector2(-2.05, 0.78), Vector2(-1.0, 1.02), Vector2(1.95, 1.08), Vector2(2.05, 0.32)],
		"glass": [Vector2(-1.0, 1.01), Vector2(-0.3, 1.55), Vector2(1.45, 1.55), Vector2(1.95, 1.07)],
		"paint": Color(0.75, 0.03, 0.04), "trim": Color(0.92, 0.92, 0.92), "wing": 1.65},
]

var speed := 10.0
var car_id := 0
var _wheels: Array = []
var _lamps: StandardMaterial3D
var _glows: Array = []
var _horn: AudioStreamPlayer3D
var _alert := 0.0      # seconds of flashing left
var _cooldown := 0.0

func _mat(color: Color, metal := 0.0, rough := 0.6, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		m.emission_enabled = true
		m.emission = color
	return m

func _add(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node = self) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(b, mat, pos, parent)

# Pushes a side outline out to the car width; the top is narrower than the bottom
func _solid(outline: Array, width: float, top_width: float, mat: Material) -> void:
	var lo := INF
	var hi := -INF
	for p in outline:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var at := func(p: Vector2, side: float) -> Vector3:
		return Vector3(side * lerpf(width, top_width, (p.y - lo) / (hi - lo)) / 2.0, p.y, p.x)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tris := Geometry2D.triangulate_polygon(PackedVector2Array(outline))
	for side in [-1.0, 1.0]:
		for i in tris:
			st.add_vertex(at.call(outline[i], side))
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		for v in [at.call(a, -1.0), at.call(a, 1.0), at.call(b, 1.0), at.call(a, -1.0), at.call(b, 1.0), at.call(b, -1.0)]:
			st.add_vertex(v)
	st.generate_normals()
	_add(st.commit(), mat, Vector3.ZERO)

func _wheel(pos: Vector3) -> void:
	var w := Node3D.new()
	w.position = pos
	add_child(w)
	_wheels.append(w)
	for part in [[0.37, 0.3, Color(0.03, 0.03, 0.03), 0.0], [0.23, 0.32, Color(0.35, 0.36, 0.38), 0.8]]:
		var c := CylinderMesh.new()
		c.top_radius = part[0]
		c.bottom_radius = part[0]
		c.height = part[1]
		c.radial_segments = 20
		_add(c, _mat(part[2], part[3], 0.5), Vector3.ZERO, w).rotation.z = PI / 2
	var spoke := _mat(Color(0.05, 0.05, 0.05), 0.5, 0.4)
	for k in 3:
		_box(Vector3(0.34, 0.42, 0.05), Vector3.ZERO, spoke, w).rotation.x = k * PI / 3

func _ready() -> void:
	var s: Dictionary = SHAPES[car_id % SHAPES.size()]
	var paint := _mat(s.paint, 0.45, 0.28)
	var trim := _mat(s.trim, 0.3, 0.35)
	var dark := _mat(Color(0.02, 0.02, 0.025), 0.2, 0.4)
	_solid(s.body, 1.95, 1.75, paint)
	_solid(s.glass, 1.68, 1.25, _mat(Color(0.08, 0.12, 0.17), 0.7, 0.08))
	var g: Array = s.glass
	_box(Vector3(1.28, 0.06, g[2].x - g[1].x + 0.1), Vector3(0, g[2].y + 0.02, (g[1].x + g[2].x) / 2.0), trim)
	var front: float = s.body[0].x
	var back: float = s.body[s.body.size() - 1].x
	_box(Vector3(1.97, 0.14, back - front - 0.1), Vector3(0, 0.33, (front + back) / 2.0), dark)
	_box(Vector3(0.45, 0.03, 1.0), Vector3(0, 0.88, front + 1.2), trim).rotation.x = 0.13
	_box(Vector3(1.85, 0.06, 0.35), Vector3(0, s.wing, back - 0.2), dark)
	for x in [-0.6, 0.6]:
		_box(Vector3(0.07, s.wing - 0.85, 0.12), Vector3(x, (s.wing + 0.85) / 2.0, back - 0.2), dark)
	_box(Vector3(0.9, 0.2, 0.05), Vector3(0, 0.45, front - 0.02), dark)
	for x in [-0.95, 0.95]:
		for z in [front + 0.75, back - 0.7]:
			_wheel(Vector3(x, 0.37, z))
	_lamps = _mat(Color(1.0, 0.97, 0.85), 0.0, 0.2, true)
	var tail := _mat(Color(1.0, 0.04, 0.02), 0.0, 0.3, true)
	for x in [-0.66, 0.66]:
		_box(Vector3(0.38, 0.12, 0.06), Vector3(x, 0.63, front - 0.02), _lamps)
		_box(Vector3(0.45, 0.11, 0.06), Vector3(x, 0.78, back + 0.01), tail)
		var glow := Sprite3D.new()   # bright star while flashing
		glow.texture = _glow_texture()
		glow.pixel_size = 0.02
		glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glow.position = Vector3(x, 0.65, front - 0.15)
		glow.visible = false
		add_child(glow)
		_glows.append(glow)
	_horn = AudioStreamPlayer3D.new()
	_horn.stream = HORN
	_horn.unit_size = 18.0
	_horn.max_distance = 160.0
	add_child(_horn)

func _glow_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 0.9, 1), Color(1, 0.95, 0.7, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	return tex

func oncoming() -> bool:
	return position.x < 0.0

# Put the car in a lane, facing the way it drives
func place(x: float, z: float) -> void:
	position = Vector3(x, 0, z)
	rotation.y = PI if x < 0.0 else 0.0
	speed = 14.0 if x < 0.0 else 10.0
	_alert = 0.0

func _physics_process(dt: float) -> void:
	position.z += speed * dt if oncoming() else -speed * dt
	for p in get_tree().get_nodes_in_group("players"):
		var dx := absf(p.position.x - position.x)
		var ahead: float = p.position.z - position.z   # > 0: car is in front of the rider
		if not p.dead and p.safe_time <= 0.0 and dx < 1.4 and absf(ahead) < 2.8:
			p.position.z = position.z + 8.0
			p.set_dead.rpc(true)
		# Flash and honk at a rider who is in this lane and getting close
		var reach := 90.0 if oncoming() else 28.0
		if not p.dead and dx < 1.8 and ahead > 4.0 and ahead < reach and _cooldown <= 0.0:
			_alert = 1.2
			_cooldown = 3.0
			_horn.play()
		if ahead < -15.0 or ahead > 320.0:
			var z: float = p.position.z - randf_range(150, 300)
			place(LANES.pick_random(), z)

func _process(dt: float) -> void:
	for w in _wheels:
		w.rotation.x = fmod(w.rotation.x - speed * dt / 0.37, TAU)
	_alert = maxf(0.0, _alert - dt)
	_cooldown = maxf(0.0, _cooldown - dt)
	var flash := _alert > 0.0 and fmod(_alert, 0.3) > 0.15
	_lamps.emission_energy_multiplier = 4.0 if flash else 0.6
	for g in _glows:
		g.visible = flash
