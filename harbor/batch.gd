## Lightweight mesh builder for grouped, static, painted scenery.
## All coordinates are local to the current placement, so a single batch can
## contain many different oriented pieces without adding nodes or draw calls.
extends RefCounted

var origin := Vector3.ZERO
var axes := Basis.IDENTITY
var points := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()


func place(x := 0.0, y := 0.0, z := 0.0, yaw := 0.0) -> void:
	origin = Vector3(x, y, z)
	axes = Basis(Vector3.UP, yaw)


func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, base := 1.0) -> void:
	var first := points.size()
	var n := axes * (c - a).cross(b - a).normalized()
	var shade := Color(color.r * base, color.g * base, color.b * base, color.a)
	points.append(origin + axes * a)
	points.append(origin + axes * b)
	points.append(origin + axes * c)
	points.append(origin + axes * d)
	normals.append(n)
	normals.append(n)
	normals.append(n)
	normals.append(n)
	colors.append(shade)
	colors.append(shade)
	colors.append(color)
	colors.append(color)
	indices.append(first)
	indices.append(first+1)
	indices.append(first+2)
	indices.append(first)
	indices.append(first+2)
	indices.append(first+3)


## Axis-aligned box. Bottoms are optional because most pieces sit on the ground.
func block(x: float, y: float, z: float, w: float, h: float, d: float, color: Color,
		base := 0.87, bottom := false) -> void:
	var a := Vector3(x-w/2, y-h/2, z-d/2)
	var b := Vector3(x+w/2, a.y, a.z)
	var c := Vector3(b.x, a.y, z+d/2)
	var e := Vector3(a.x, a.y, c.z)
	var up := Vector3(0, h, 0)
	face(a+up, b+up, c+up, e+up, color)
	face(a, b, b+up, a+up, color, base)
	face(b, c, c+up, b+up, color, base)
	face(c, e, e+up, c+up, color, base)
	face(e, a, a+up, e+up, color, base)
	if bottom:
		face(e, c, b, a, color)


func tile(x: float, z: float, w: float, d: float, y: float, color: Color) -> void:
	var a := Vector3(x-w/2, y, z-d/2)
	var c := Vector3(x+w/2, y, z+d/2)
	face(a, Vector3(c.x, y, a.z), c, Vector3(a.x, y, c.z), color)


func beam(a: Vector3, b: Vector3, width: float, depth: float, color: Color) -> void:
	var dv := (b-a).normalized()
	var across := dv.cross(Vector3.UP).normalized()
	if across.length_squared() < 0.5:
		across = Vector3.RIGHT
	var lift := across.cross(dv)
	var old_axes := axes
	var old_origin := origin
	origin += axes * ((a+b)*0.5)
	axes = axes * Basis(across, dv, lift)
	block(0,0,0,width,a.distance_to(b),depth,color,1,true)
	origin = old_origin
	axes = old_axes


## Tapered drum, also used in stacked rings for faceted foliage.
func drum(x: float, y: float, z: float, r_bottom: float, r_top: float,
		h: float, color: Color, sides := 8, z_scale := 1.0) -> void:
	var start := Vector3(x,y-h/2,z)
	var end := Vector3(x,y+h/2,z)
	var prev := Vector3.RIGHT
	for i in range(1, sides+1):
		var angle := TAU * i / sides
		var next := Vector3(cos(angle), 0, sin(angle) * z_scale)
		var a := start + prev * r_bottom
		var b := start + next * r_bottom
		var c := end + next * r_top
		var d := end + prev * r_top
		if r_bottom > 0.0:
			face(a,b,c,d,color,0.85)
		else:
			face(c,d,a,a,color,1.15)
		if r_top > 0.0:
			face(end,d,c,c,color)
		prev = next


func finish(parent: Node3D, label: String, material: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	if material is StandardMaterial3D and material.albedo_texture:
		var uv := PackedVector2Array()
		uv.resize(points.size())
		for i in points.size():
			var point := points[i]
			uv[i] = Vector2(point.x+point.y*0.7,point.z+point.y*0.7)*0.13
		arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	parent.add_child(node)
	return node
