extends RefCounted
# The selectable bikes. Index is what goes over the network.

const REAR := preload("res://assets/rear.png")   # seen from behind, tinted per bike
const TINT := [Color(0.3, 0.3, 0.34), Color(1, 1, 1), Color(0.45, 0.62, 0.42), Color(0.6, 0.64, 0.72)]

static func rear_sprite(i: int, height: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(height * REAR.get_width() / REAR.get_height(), height)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/wheel.gdshader")
	mat.set_shader_parameter("tex", REAR)
	mat.set_shader_parameter("tint", TINT[i])
	quad.material = mat
	var m := MeshInstance3D.new()
	m.mesh = quad
	m.position.y = height / 2.0
	return m

# Call every frame: turns the wheel according to the bike's speed (m/s)
static func spin(bike: MeshInstance3D, speed: float, dt: float) -> void:
	var mat: ShaderMaterial = bike.mesh.material
	var old: float = bike.get_meta("phase", 0.0)
	var phase := fmod(old + minf(speed * 0.3, 9.0) * dt, 1.0)
	bike.set_meta("phase", phase)
	mat.set_shader_parameter("phase", phase)

const LIST := [
	{"name": "BLACK R", "tex": preload("res://assets/black.png"), "color": Color(0.08, 0.08, 0.1)},
	{"name": "M SPORT", "tex": preload("res://assets/rwb.png"), "color": Color(0.85, 0.85, 0.9)},
	{"name": "GREEN SS", "tex": preload("res://assets/green.png"), "color": Color(0.23, 0.3, 0.22)},
	{"name": "GREY H2", "tex": preload("res://assets/grey.png"), "color": Color(0.3, 0.32, 0.35)},
]
