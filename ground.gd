extends Node3D
## Batch movement markings into one mesh when the available actions change.
var board := MeshInstance3D.new()
var mat := StandardMaterial3D.new()
var effects := Node3D.new()
var chip := BoxMesh.new()
var debris_mat := StandardMaterial3D.new()
var smoke: QuadMesh
var flash: QuadMesh

var circle := MeshInstance3D.new()
var solid_ring: Mesh
var dashed_ring: Mesh
var ring_material := StandardMaterial3D.new()

func ring_mesh(dashed:bool) -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 96:
		var a := Vector2.from_angle(i*TAU/96.)
		var b := Vector2.from_angle((i+(.63 if dashed else 1.))*TAU/96.)
		for v in [a*.997,a*1.003,b*1.003,a*.997,b*1.003,b*.997]:
			tool.add_vertex(Vector3(v.x,0,v.y))
	return tool.commit()

func show_range(game):
	var u:Dictionary = game.sim.units[game.selected]
	circle.visible = game.screen=="mission" and game.ready_for_orders() and u.hp>0 and u.ap>0
	if not circle.visible: return
	var hover_action:bool = game.button in ["attack","grenade"]
	var action:String = game.button if hover_action else game.mode
	var grenade:bool = action=="grenade" and u.grenades>0
	var move_preview:bool = not hover_action and not game.route.is_empty() and game.prediction.get("ok",false)
	var radius:float = game.sim.throw_range if grenade else game.sim.weapon_range
	var mesh := dashed_ring if move_preview else solid_ring
	if circle.mesh!=mesh: circle.mesh = mesh
	if circle.scale.x!=radius: circle.scale = Vector3(radius,1,radius)
	var center:Vector3 = game.point(game.hover if move_preview else u.pos)+Vector3.UP*.056
	if circle.position!=center: circle.position = center
	var aiming:bool = action=="attack" or game.chosen=="attack" and not hover_action
	var tint := Color("ffc16a99") if grenade else Color(1,1,1,.45 if aiming else (.36 if move_preview else .2))
	if ring_material.albedo_color!=tint: ring_material.albedo_color = tint

const Sim = preload("res://sim.gd")
func _ready():
	solid_ring = ring_mesh(false)
	dashed_ring = ring_mesh(true)
	ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	circle.material_override = ring_material
	circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	circle.hide()
	add_child(circle)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	board.material_override = mat
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(board)
	add_child(effects)
	chip.size = Vector3(.105,.13,.09)
	debris_mat.albedo_color = Color("b27b51")
	chip.material = debris_mat

func refresh(game):
	board.visible = game.screen=="mission"
	if not board.visible: return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sim = game.sim
	var layout = preload("res://layout.gd")
	board.position = Vector3(-layout.UP.x,layout.RISE,0) if game.upper_view else Vector3.ZERO
	var one := Color("99dbdf")
	var two := Color("e7b96c")
	var colors := [one,one,two]
	var offsets = [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
	if sim.exchange and not game.upper_view and sim.search_hint()!=game.INVALID:
		var center:Vector2i = sim.search_hint()
		for i in 12:
			for j in [-6,5]:
				for offset in [Vector2i(i-6,j),Vector2i(j,i-6)]:
					rect(tool,Vector2(center+offset),Vector2(.64,.64),Color("e7b96c70"),.015)
	if not game.upper_view:
		for exit in sim.exits: rect(tool,Vector2(exit),Vector2(.95,.95),Color("d3b36992"),.019)
	if sim.exchange and sim.concealed and game.ready_for_orders() and not game.reachable.is_empty():
		var danger:Dictionary = sim.danger_tiles()
		for tile in danger:
			if not game.on_floor(tile): continue
			rect(tool,Vector2(tile),Vector2(.96,.96),Color("ff674725"),.026)
			# The inset dashed perimeter remains distinct from the solid AP line.
			for d in offsets:
				if tile+d in danger: continue
				var extent := Vector2(.66,.064) if d.x==0 else Vector2(.064,.66)
				rect(tool,Vector2(tile)+Vector2(d)*.414,extent,Color("ff8966e5"),.035)
	for c in game.reachable:
		if game.reachable[c]>0:
			var cost: int = game.reachable[c]
			var tint: Color = colors[cost]
			# A tiny center pip preserves the art and the legibility of each tile.
			rect(tool,Vector2(c),Vector2(.066,.066),Color(tint,.69),.045)
			for i in 4:
				var n: Vector2i = c+offsets[i]
				var adjacent: int = game.reachable.get(n,0)
				if adjacent==cost or (adjacent==1 and cost==2): continue
				# Leave allies' footprints open so the outline only describes
				# the range and the physical obstacles within it.
				var occupant:int = sim.unit_at(n)
				if occupant>=0 and sim.units[occupant].team==0: continue
				var dims := Vector2(.98,.034) if i%2==0 else Vector2(.034,.98)
				var edge := Vector2(c)+Vector2(offsets[i])*.482
				rect(tool,edge,dims+Vector2(.032,.032),Color(.03,.04,.05,.48),.043)
				rect(tool,edge,dims,Color(tint,.88),.045)
	board.mesh = tool.commit()

func rect(tool:SurfaceTool,c:Vector2,s:Vector2,col:Color,y:float):
	tool.set_color(col)
	var a := c-s*.5
	var b := c+s*.5
	for v in [Vector3(a.x,y,a.y),Vector3(b.x,y,a.y),Vector3(b.x,y,b.y),Vector3(a.x,y,a.y),Vector3(b.x,y,b.y),Vector3(a.x,y,b.y)]:
		tool.add_vertex(v)

func clear_fx():
	for child in effects.get_children(): child.queue_free()

func _mist_card(luminous: bool) -> QuadMesh:
	var cloud := Image.create(64,64,false,Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = .12
	noise.fractal_octaves = 3
	for y in 64:
		for x in 64:
			var radius := Vector2(x-31.5,y-31.5).length()/32.0
			var grain := noise.get_noise_2d(x,y)
			var alpha := (1.-smoothstep(.12,.99,radius))*(.8+.36*grain)
			if luminous:
				alpha = pow(1.-minf(radius,1.),2.)*(1.35+grain)
			cloud.set_pixel(x,y,Color(1.,1.,1.,clampf(alpha,0.,1.)))
	cloud.generate_mipmaps()
	var pigment := StandardMaterial3D.new()
	pigment.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pigment.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pigment.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pigment.billboard_keep_scale = true
	pigment.albedo_texture = ImageTexture.create_from_image(cloud)
	if luminous:
		pigment.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		pigment.render_priority = 1
	var card := QuadMesh.new()
	card.material = pigment
	return card

func muzzle_flash(p:Vector3):
	if not flash: flash = _mist_card(true)
	var spark := MeshInstance3D.new()
	spark.mesh = flash
	spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tint := flash.material.duplicate() as StandardMaterial3D
	spark.material_override = tint
	spark.position = p
	effects.add_child(spark)
	var spill := OmniLight3D.new()
	spill.light_color = Color("ffaf54")
	spill.omni_range = 2.55
	spark.add_child(spill)
	var fade := func(t:float):
		spill.light_energy = 3.1*(1.-t)*(1.-t)
		spark.scale = Vector3.ONE*(.61+.34*t)
		tint.albedo_color = Color(1.,.84-.5*t,.39-.24*t,1.-t)
	fade.call(0.)
	var tween := spark.create_tween()
	tween.tween_method(fade,0.,1.,.092)
	tween.tween_callback(spark.queue_free)

func blast(p: Vector3):
	# Share geometry and texture between effects. Each little cloud gets
	# its own opacity since the Compatibility renderer lacks instance fade.
	if not smoke:
		smoke = _mist_card(false)
		flash = _mist_card(true)
	burst(p)
	for i in 6:
		var light := i==0
		var sprite := MeshInstance3D.new()
		sprite.mesh = flash if light else smoke
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pigment := sprite.mesh.surface_get_material(0).duplicate() as StandardMaterial3D
		sprite.material_override = pigment
		effects.add_child(sprite)
		var angle := TAU*i/5.
		var drift := Vector3(cos(angle)*.8+.3,.5+.16*(i%3),sin(angle)*.8)
		var duration := .23 if light else .86+i*.054
		var animate := func(t: float):
			if light:
				sprite.position = p+Vector3.UP*.45
				sprite.scale = Vector3.ONE*(1.1+3.*smoothstep(0.,.84,t))
				pigment.albedo_color = Color(1.,.76-.43*t,.38-.24*t,1.-t)
			else:
				sprite.position = p+Vector3.UP*.27+drift*(1.-pow(1.-t,2.))
				sprite.scale = Vector3.ONE*(.44+1.65*sqrt(t))
				pigment.albedo_color = Color(.25,.235,.22,.75*(1.-smoothstep(.11,1.,t)))
		animate.call(0.)
		var tween := sprite.create_tween()
		tween.tween_method(animate,0.,1.,duration)
		tween.tween_callback(sprite.queue_free)

func burst(p: Vector3):
	for i in 9:
		var node := MeshInstance3D.new()
		node.mesh = chip
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		effects.add_child(node)
		var velocity := Vector3(randf_range(-1.2,1.2),randf_range(1.4,3.1),randf_range(-1.2,1.2))
		var update := func(t:float):
			node.position = p+velocity*t+Vector3.UP*(.38-5*t*t)
			node.rotation = Vector3(7,12,-8)*t
			node.scale = Vector3.ONE*(1.0-smoothstep(.4,.65,t))
		var tween := node.create_tween()
		tween.tween_method(update,0.0,.65,.65)
		tween.tween_callback(node.queue_free)
