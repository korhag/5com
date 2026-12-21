## Small modeling helper. All faces in a part share a material and draw call.
extends RefCounted

var positions := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var frame := Transform3D.IDENTITY
var finish := ""
static var _finishes := {}
static var _wash: ImageTexture


# Static props share these painted surfacing passes across all damage states.
# The atlas lookup is derived from object-space face coordinates. Neither the
# texture nor the weathering swims when the camera rotates or the crane moves.
static func _coating(kind: String) -> Material:
	if _finishes.has(kind):
		return _finishes[kind]
	if not _wash:
		var n := FastNoiseLite.new()
		n.seed = 13278
		n.frequency = .057
		n.fractal_octaves = 4
		var image := n.get_seamless_image(256,256)
		image.generate_mipmaps()
		_wash = ImageTexture.create_from_image(image)
	var material := ShaderMaterial.new()
	if _finishes.is_empty():
		material.shader = Shader.new()
		material.shader.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler2D wash : repeat_enable, filter_linear_mipmap;
uniform sampler2D lamps : repeat_disable, filter_linear;
uniform sampler2D sheet : source_color, repeat_disable, filter_linear_mipmap;
uniform vec2 region;
uniform float painted;
uniform float abrasion;
uniform float gloss;
varying float height;
varying vec2 street;
void vertex() {
	height = VERTEX.y;
	street = ((MODEL_MATRIX*vec4(VERTEX,1.)).xz+4.)* (6.0 / float(textureSize(lamps, 0).x));
}
void fragment() {
	vec2 coord = UV;
	vec2 quadrant = region + vec2(.015) + fract(coord*.38+vec2(.47,.72))*.47;
	vec3 painted_surface = texture(sheet,quadrant).rgb;
	float blotch = texture(wash,coord*.47).r;
	float grain = texture(wash,coord*vec2(2.15,.73)).r;
	float damp = smoothstep(.0,.46,height+.22*(blotch-.52));
	float brush = 1.0 + (grain-.5)*.36 + (blotch-.5)*.32;
	vec3 pigment = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) { pigment = pow(pigment,vec3(2.2)); }
	// Preserve authored local color and pick up exposed mineral or oxidized
	// steel texture without turning glass, dark hardware or cloth orange.
	float base = region.x>.1 ? .40 : .63;
	if (!OUTPUT_IS_SRGB) { base = pow(base,2.2); }
	vec3 worn = clamp(painted_surface/base,vec3(.36),vec3(1.48));
	pigment *= mix(vec3(1.),worn,painted);
	pigment *= mix(1.,brush,abrasion) * mix(.63,1.,damp);
	pigment *= vec3(1.,.975,.957) + vec3(-.024,.005,.028)*(1.-damp);
	ALBEDO = pigment;
	// Only upper surfaces catch the overhead light. Retain the local
	// grain and avoid a bright outline on every vertical face.
	float sky = clamp((INV_VIEW_MATRIX * vec4(NORMAL,0.)).y,0.,1.);
	EMISSION = texture(lamps,street).r*vec3(1.,.62,.36)*pigment*(.25+.32*sky);
	EMISSION += vec3(.012,.019,.026)*damp*(.33+.67*sky);
	ROUGHNESS = clamp(.90-.52*gloss+.06*grain,.68,.99);
	SPECULAR = .06+.3*gloss;
}
"""
	else:
		material.shader = _finishes.values()[0].shader
	material.set_shader_parameter("wash",_wash)
	material.set_shader_parameter("lamps",preload("res://harbor/lamps.gd").irradiance())
	var sheet := "res://art/materials.png"
	var use_sheet := ResourceLoader.exists(sheet)
	material.set_shader_parameter("sheet",load(sheet) if use_sheet else _wash)
	material.set_shader_parameter("region",Vector2(0,.5) if kind in ["wall","window","stall","crate"] else Vector2(.5,.5))
	var strength := .64 if kind in ["wall","window"] else (.52 if kind in ["container","gantry","fence"] else .32)
	material.set_shader_parameter("painted",strength if use_sheet else 0.)
	material.set_shader_parameter("abrasion",.7 if kind=="car" else 1.)
	material.set_shader_parameter("gloss",.32 if kind=="car" else .0)
	_finishes[kind] = material
	return material


func _vertex(point: Vector3, normal: Vector3, color: Color) -> void:
	positions.append(frame * point)
	normals.append(frame.basis * normal)
	colors.append(color)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, dark: float = 1.0) -> void:
	var n := (c - a).cross(b - a).normalized()
	var start := positions.size()
	var base := Color(col.r * dark, col.g * dark, col.b * dark, col.a)
	_vertex(a, n, base)
	_vertex(b, n, base)
	_vertex(c, n, col)
	_vertex(d, n, col)
	indices.append_array(PackedInt32Array([start, start+1, start+2, start, start+2, start+3]))


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	var start := positions.size()
	_vertex(a, n, col)
	_vertex(b, n, col)
	_vertex(c, n, col)
	indices.append_array(PackedInt32Array([start, start+1, start+2]))


func box(mid: Vector3, size: Vector3, col: Color, rot: Basis = Basis.IDENTITY, dark: float = .88) -> void:
	var x := rot.x * size.x * .5
	var y := rot.y * size.y * .5
	var z := rot.z * size.z * .5
	quad(mid-x-y-z, mid+x-y-z, mid+x+y-z, mid-x+y-z, col, dark)
	quad(mid+x-y+z, mid-x-y+z, mid-x+y+z, mid+x+y+z, col, dark)
	quad(mid-x-y+z, mid-x-y-z, mid-x+y-z, mid-x+y+z, col, dark)
	quad(mid+x-y-z, mid+x-y+z, mid+x+y+z, mid+x+y-z, col, dark)
	quad(mid-x+y-z, mid+x+y-z, mid+x+y+z, mid-x+y+z, col)
	quad(mid-x-y+z, mid+x-y+z, mid+x-y-z, mid-x-y-z, col.darkened(.15))


func bar(a: Vector3, b: Vector3, thick: float, depth: float, col: Color) -> void:
	var u := (b-a).normalized()
	var ref := Vector3.FORWARD if absf(u.z) < .98 else Vector3.UP
	var w := u.cross(ref).normalized()
	box((a+b)*.5, Vector3(thick, a.distance_to(b), depth), col, Basis(w, u, w.cross(u)))


# A chamfered rectangular loft. Profiles are [height, width, depth, z offset, x offset].
# Varying the chamfer produces anything from broad mechanical bevels to rounded clothing.
func loft(rows: Array, col: Color, chamfer: float = .25, shade: float = .88) -> void:
	var last_ring: Array[Vector3] = []
	for row in rows:
		var cx := float(row[4]) if row.size() > 4 else 0.
		var cz := float(row[3]) if row.size() > 3 else 0.
		var x := float(row[1]) * .5
		var z := float(row[2]) * .5
		var v := Vector3(cx, row[0], cz)
		var ring: Array[Vector3] = []
		for p in [Vector2(-1.+chamfer,-1),Vector2(1.-chamfer,-1),Vector2(1,-1.+chamfer),
				Vector2(1,1.-chamfer),Vector2(1.-chamfer,1),Vector2(-1.+chamfer,1),
				Vector2(-1,1.-chamfer),Vector2(-1,-1.+chamfer)]:
			ring.append(v + Vector3(p.x*x, 0, p.y*z))
		if last_ring.is_empty():
			for j in range(1, 7):
				tri(ring[0], ring[j+1], ring[j], col.darkened(.15))
		else:
			for j in 8:
				var k := (j+1)%8
				quad(last_ring[j], last_ring[k], ring[k], ring[j], col, shade)
		last_ring = ring
	for j in range(1, 7):
		tri(last_ring[0], last_ring[j], last_ring[j+1], col)


func disc(mid: Vector3, radius: Vector2, col: Color, rot: Basis = Basis.IDENTITY, sides: int = 12) -> void:
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i+1) / sides
		tri(mid, mid + rot*Vector3(cos(a)*radius.x,0,sin(a)*radius.y),
			mid + rot*Vector3(cos(b)*radius.x,0,sin(b)*radius.y), col)


func wheel(mid: Vector3, radius: float, depth: float, col: Color, rot: Basis = Basis.IDENTITY, sides: int = 12) -> void:
	var u := rot.y * depth * .5
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i+1) / sides
		var x := rot*Vector3(cos(a)*radius,0,sin(a)*radius)
		var y := rot*Vector3(cos(b)*radius,0,sin(b)*radius)
		quad(mid-u+x, mid-u+y, mid+u+y, mid+u+x, col)
		tri(mid+u, mid+u+x, mid+u+y, col)
		tri(mid-u, mid-u+y, mid-u+x, col)


func bake(material: Material) -> ArrayMesh:
	var data: Array = []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = positions
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	if not finish.is_empty():
		material = _coating(finish)
		var uvs := PackedVector2Array()
		uvs.resize(positions.size())
		for index in positions.size():
			var n := normals[index].abs()
			var p := positions[index]
			if n.y>=n.x and n.y>=n.z:
				uvs[index] = Vector2(p.x,p.z)
			else:
				uvs[index] = Vector2(p.z if n.x>n.z else p.x,-p.y)
		data[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.surface_set_material(0, material)
	return mesh
