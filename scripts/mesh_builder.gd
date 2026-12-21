extends RefCounted
# Collects coloured quads/boxes into ONE mesh (vertex colours) -> very cheap to draw.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()


# a,b,c,d must go around the quad's perimeter. n = outward normal. Winding is fixed automatically.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	var base := _v.size()
	_v.push_back(a)
	_v.push_back(b)
	_v.push_back(c)
	_v.push_back(d)
	for k in 4:
		_n.push_back(n)
		_c.push_back(col)
	var g := (b - a).cross(c - a)
	if g.dot(n) > 0.0:
		_i.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))
	else:
		_i.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


func box_minmax(mn: Vector3, mx: Vector3, col: Color, top_col = null) -> void:
	var tc: Color = col
	if top_col != null:
		tc = top_col
	quad(Vector3(mn.x, mx.y, mn.z), Vector3(mx.x, mx.y, mn.z), Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z), Vector3.UP, tc)
	quad(Vector3(mx.x, mn.y, mn.z), Vector3(mx.x, mx.y, mn.z), Vector3(mx.x, mx.y, mx.z), Vector3(mx.x, mn.y, mx.z), Vector3.RIGHT, col)
	quad(Vector3(mn.x, mn.y, mn.z), Vector3(mn.x, mx.y, mn.z), Vector3(mn.x, mx.y, mx.z), Vector3(mn.x, mn.y, mx.z), Vector3.LEFT, col)
	quad(Vector3(mn.x, mn.y, mx.z), Vector3(mx.x, mn.y, mx.z), Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z), Vector3.BACK, col)
	quad(Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z), Vector3(mx.x, mx.y, mn.z), Vector3(mn.x, mx.y, mn.z), Vector3.FORWARD, col)


func box(center: Vector3, size: Vector3, col: Color, top_col = null) -> void:
	box_minmax(center - size * 0.5, center + size * 0.5, col, top_col)


func build() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_INDEX] = _i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mesh.surface_set_material(0, mat)
	return mesh
