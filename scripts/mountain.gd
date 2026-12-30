extends Node3D
# A mountain across the road with a tunnel through it. Front face is at z = 0.

const LENGTH := 160.0
const ROCK := [Vector2(-280, -0.3), Vector2(-190, 45), Vector2(-130, 32), Vector2(-55, 88), Vector2(-15, 62), Vector2(35, 105),
	Vector2(95, 48), Vector2(150, 60), Vector2(280, -0.3)]
# tunnel opening, right to left
const HOLE := [Vector2(10.2, -0.3), Vector2(10.2, 6), Vector2(7, 9.5), Vector2(-7, 9.5), Vector2(-10.2, 6), Vector2(-10.2, -0.3)]

func _color_at(y: float) -> Color:
	if y < 45.0:
		return Color(0.1, 0.2, 0.13).lerp(Color(0.27, 0.2, 0.19), clampf(y / 45.0, 0.0, 1.0))
	return Color(0.27, 0.2, 0.19).lerp(Color(0.78, 0.55, 0.45), clampf((y - 45.0) / 60.0, 0.0, 1.0))

func _flat(color := Color.WHITE, vertex := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = vertex
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true   # so it can be seen from far away
	return m

func _commit(st: SurfaceTool, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)

func _quad(st: SurfaceTool, a: Vector2, b: Vector2, color_a: Color, color_b: Color) -> void:
	for v in [[a, 0.0, color_a], [b, 0.0, color_b], [b, -LENGTH, color_b], [a, 0.0, color_a], [b, -LENGTH, color_b], [a, -LENGTH, color_a]]:
		st.set_color(v[2])
		st.add_vertex(Vector3(v[0].x, v[0].y, v[1]))

func _box(size: Vector3, pos: Vector3, mat: Material, roll := 0.0) -> void:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation.z = roll
	add_child(mi)

func _ready() -> void:
	var outline: Array = ROCK + HOLE
	var rock := SurfaceTool.new()
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris := Geometry2D.triangulate_polygon(PackedVector2Array(outline))
	for z in [0.0, -LENGTH]:
		for i in tris:
			var p: Vector2 = outline[i]
			rock.set_color(_color_at(p.y))
			rock.add_vertex(Vector3(p.x, p.y, z))
	for i in ROCK.size() - 1:   # slopes
		var shade := 0.85 if i % 2 == 0 else 1.1
		_quad(rock, ROCK[i], ROCK[i + 1], _color_at(ROCK[i].y) * shade, _color_at(ROCK[i + 1].y) * shade)
	_commit(rock, _flat(Color.WHITE, true))

	var inside := SurfaceTool.new()
	inside.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in HOLE.size() - 1:
		var c := Color(0.2, 0.19, 0.2) if i % 2 == 0 else Color(0.14, 0.13, 0.15)
		_quad(inside, HOLE[i], HOLE[i + 1], c, c)
	_commit(inside, _flat(Color.WHITE, true))

	# concrete portal at both ends, lamps along the roof
	var concrete := _flat(Color(0.55, 0.53, 0.52))
	for z in [0.3, -LENGTH - 0.3]:
		for s in [-1.0, 1.0]:
			_box(Vector3(1.2, 6.6, 0.6), Vector3(s * 10.7, 3.0, z), concrete)
			_box(Vector3(5.6, 1.2, 0.6), Vector3(s * 8.9, 8.1, z), concrete, -s * 0.83)
		_box(Vector3(15.0, 1.2, 0.6), Vector3(0, 10.0, z), concrete)
	var lamp := _flat(Color(1.0, 0.82, 0.45))
	for k in int(LENGTH / 10.0):
		for s in [-1.0, 1.0]:
			_box(Vector3(0.5, 0.15, 2.5), Vector3(s * 4.5, 9.35, -5.0 - k * 10.0), lamp)
