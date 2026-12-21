## The ground anchor is the same for skinned actors and static objects.
extends RefCounted

const Form = preload("res://pieces/form.gd")
const Motion = preload("res://actors/motion.gd")
const Props = preload("res://pieces/props.gd")
var _paint := StandardMaterial3D.new()
var _shade := StandardMaterial3D.new()
var _motion := Motion.new()
var _shadow_mesh: PlaneMesh
var _contact_shader: Shader
var _props: Dictionary = {}
var _gantry: Node3D
var _carriage: Node3D
var _cable: Node3D


func _init() -> void:
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.roughness = .85
	_shade.vertex_color_use_as_albedo = true
	_shade.vertex_color_is_srgb = true
	_shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shade.render_priority = -3


func _attach(root: Node3D, mesh: ArrayMesh, mid: Vector3 = Vector3.ZERO, shadow: bool = false) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = mid
	if shadow:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(part)
	return part


func _contact(root:Node3D) -> MeshInstance3D:
	# One transparent surface produces all three soft lobes. Local positions
	# follow each sole, while the broad cast shadow stays aligned to the sun.
	if not _shadow_mesh:
		_shadow_mesh = PlaneMesh.new()
		_shadow_mesh.size = Vector2(1.74,1.74)
		_contact_shader = Shader.new()
		_contact_shader.code = """
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
uniform vec3 left_sole;
uniform vec3 right_sole;
uniform float prone;
varying vec2 actor_xz;
varying vec2 light_xz;
void vertex() {
	actor_xz = VERTEX.xz;
	vec2 p = (mat3(MODEL_MATRIX) * VERTEX).xz;
	light_xz = vec2(p.x+p.y,p.x-p.y)*0.7071;
}
float shade(vec2 p,vec2 extent) {
	vec2 d=p/extent;
	float fade=max(0.0,1.0-dot(d,d));
	return fade*fade;
}
float sole(vec3 foot) {
	float lift=smoothstep(.0,.18,foot.y);
	return shade(actor_xz-foot.xz,vec2(.129,.187)+lift*.068)*(.57-.54*lift);
}
void fragment() {
	// Keep a soft cast shadow even on presets with the sun atlas off.
	float penumbra=.26*shade(light_xz-vec2(.30,.0),vec2(.57,.245));
	float body=.24*shade(actor_xz,vec2(.385,.35));
	float grounded=body+penumbra+max(sole(left_sole),sole(right_sole));
	float lying=.42*shade(actor_xz,vec2(.304,.84));
	ALBEDO=vec3(.024,.032,.042);
	ALPHA=mix(min(grounded,.85),lying,prone);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _contact_shader
	mat.render_priority = -3
	var shadow := MeshInstance3D.new()
	shadow.mesh = _shadow_mesh
	shadow.material_override = mat
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position.y = .009
	root.add_child(shadow)
	return shadow


func soldier(role: String, team: int) -> Node3D:
	var root := Node3D.new()
	var shadow := _contact(root)
	_motion.attach(root,role,team,shadow)
	_update_contact(root)
	return root


func _update_contact(root: Node3D) -> void:
	var actor:Motion.Actor = root.get_meta(&"character")
	var shadow:MeshInstance3D = actor.shadow
	var material:ShaderMaterial = shadow.material_override
	# Motion encodes the fall in the legacy shadow length. The shader
	# handles stretching and projection, so keep the quad in actor space.
	material.set_shader_parameter(&"prone",clampf((shadow.scale.z-1.)/.8,0.,1.))
	shadow.basis = Basis.IDENTITY
	shadow.position = actor.rig.position+Vector3.UP*.009
	var offset := Vector3(0,-.063,-.028)
	for side in [&"foot_L",&"foot_R"]:
		var foot := actor.bones.get_bone_global_pose(actor.indices[side])
		material.set_shader_parameter(&"left_sole" if side==&"foot_L" else &"right_sole",(foot*offset)*actor.height)


func set_cover(root:Node3D,level:int,normal:Vector3,side:float,snap:bool,contact:=Vector3.ZERO):
	_motion.set_cover(root,level,normal,side,snap,contact)

func settle(root:Node3D,dt:float):
	_motion.settle(root,dt)

func muzzle(root:Node3D) -> Vector3:
	var a:Motion.Actor = root.get_meta(&"character")
	# Endpoint of the barrel relative to the carry joint in modeling/cast.py.
	return a.bones.global_transform*a.bones.get_bone_global_pose(a.indices.carry)*(Vector3(42,-2.5,-1)*Motion.U)

func chest(root:Node3D) -> Vector3:
	var a:Motion.Actor = root.get_meta(&"character")
	return a.bones.global_transform*a.bones.get_bone_global_pose(a.indices.chest).origin

func pose(root: Node3D, anim: String, t: float, peek:=Vector3.ZERO,stride:=1.) -> void:
	_motion.pose(root,anim,t,peek,stride)
	_update_contact(root)


func set_distance(root: Node3D, zoom: float) -> void:
	_motion.set_distance(root,zoom)


func lift(freight: Node3D) -> void:
	# Keep the projected shadow on the dock even while the crane hoists its cargo.
	var h := freight.position.y
	freight.get_child(1).position = Vector3(.59*h,-h,.59*h)
	if is_instance_valid(_gantry):
		_carriage.position.x = freight.position.x - _gantry.position.x
		_cable.scale.y = maxf(.02,3.119 - h - 1.471)


func prop(kind: String, axis: String, hp: int, max_hp: int, cell: Vector2i) -> Node3D:
	var root := Node3D.new()
	var variant := posmod(cell.x*47+cell.y*83+cell.x*cell.y, 5)
	var corner := 0
	if kind == "wall" and cell.x in [5,13] and cell.y in [6,13]:
		corner = 1 if cell.y == 6 else -1
	var key := str([kind, axis, hp, max_hp, variant, corner])
	if not _props.has(key):
		var artist := Props.new()
		artist.build(kind,axis,hp,max_hp,variant,corner)
		var meshes := []
		if not artist.m.positions.is_empty():
			meshes.append(artist.m.bake(_paint))
		if not artist.shadow.positions.is_empty():
			meshes.append(artist.shadow.bake(_shade))
		_props[key] = meshes
	var pieces: Array = _props[key]
	for i in pieces.size():
		_attach(root,pieces[i],Vector3.ZERO,i==1)
	if kind == "gantry":
		_gantry = root
		var crane := Props.new()
		crane.trolley()
		_carriage = _attach(root,crane.m.bake(_paint),Vector3(-2,3.119,0))
		_cable = _attach(_carriage,crane.cables().bake(_paint))
		_cable.scale.y = 1.648
	return root
