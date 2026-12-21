extends RefCounted
## The same small, fixed irradiance map drives wet paving, costumes and
## destructible props. No extra scene lights or shadow passes are needed.
const Batch := preload("res://harbor/batch.gd")
const LIGHTS := [
	Vector2(8.49,24.49), Vector2(14.48,18.51), Vector2(4.51,14.52),
	Vector2(14.47,6.47), Vector2(18.52,24.47), Vector2(18.52,12.51),
	Vector2(28.52,5.46)
]
const METAL := Color("2c3437")
const TRIM := Color("615445")
static var field:ImageTexture
static var district := false
static var poles := LIGHTS.duplicate()

static var resolution := 624
static var deck := []

static func configure(large:bool,sim=null):
	district = large
	resolution = ((sim.extent if sim else 32)+8)*6
	poles = LIGHTS.duplicate()
	deck = [Vector2(24.6,-.75),Vector2(10.6,-.75)]
	if district:
		var layout = preload("res://layout.gd")
		var bases:Array = layout.district_lamps(sim) if sim.layout.is_empty() else sim.board.lamps
		poles.clear()
		for cell in bases:
			# Offset within the tile to leave its walking centre clear.
			poles.append(Vector2(cell)+Vector2(.29,.29))
		deck.clear()
		if sim.mission=="case" and sim.exit_kind=="ferry":
			var x:float = sim.exits[0].x
			deck = [Vector2(x+1.6,-.75),Vector2(x-12.4,-.75)]
		else:
			# The emissive batches also work on all-indoor maps.
			for p in sim.exits: deck.append(Vector2(p))
		if not sim.layout.is_empty():
			for o in sim.layout.objects.values():
				if o.kind=="room": deck.append(Vector2(o.p)+Vector2(o.span)*.5)
	_bake()

static func irradiance() -> ImageTexture:
	if not field: _bake()
	return field

static func _bake() -> void:
	var image := Image.create(resolution,resolution,false,Image.FORMAT_R8)
	image.fill(Color.BLACK)
	for pt in poles + deck:
		var center:Vector2 = (pt+Vector2(4,4))*6.
		for y in range(maxi(0,int(center.y)-24),mini(resolution,int(center.y)+25)):
			for x in range(maxi(0,int(center.x)-24),mini(resolution,int(center.x)+25)):
				var distance := (Vector2(x+.5,y+.5)-center).length()/6.
				var light := 1.-smoothstep(.2,3.72,distance)
				image.set_pixel(x,y,Color(light*light,0,0))
	if field: field.set_image(image)
	else: field = ImageTexture.create_from_image(image)

static func install(parent:Node3D, bulbs:Batch, shadows:Batch, metal:Material):
	var m := Batch.new()
	var haze := StandardMaterial3D.new()
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	haze.render_priority = -1
	var halo := Image.create(96,96,false,Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var d := Vector2(x-47.5,y-47.5).length()/48.0
			var glow := .53*exp(-d*d*100.)+.13*exp(-d*d*11.)+.032*(1.-smoothstep(.3,1.,d))
			halo.set_pixel(x,y,Color(1.,.57,.24,glow))
	haze.albedo_texture = ImageTexture.create_from_image(halo)
	var card := QuadMesh.new()
	card.size = Vector2(2.17,2.17)
	card.material = haze
	for pos in poles:
		m.place(pos.x,0,pos.y)
		shadows.place(pos.x,0,pos.y)
		bulbs.place(pos.x,0,pos.y)
		shadows.drum(.03,-.011,.03,.25,.25,.002,Color(.055,.057,.06,.35),12)
		m.drum(0,.095,0,.114,.099,.255,METAL)
		m.drum(0,.465,0,.076,.053,.54,TRIM)
		m.drum(0,1.37,0,.044,.032,1.82,METAL)
		m.drum(0,.68,0,.063,.063,.05,Color("ae894d"))
		m.drum(0,2.125,0,.065,.133,.088,METAL)
		bulbs.drum(0,2.26,0,.115,.15,.186,Color("ffe7ab"))
		m.drum(0,2.373,0,.179,.17,.065,TRIM)
		m.drum(0,2.46,0,.194,.041,.13,METAL)
		for j in 4:
			m.place(pos.x,0,pos.y,j*PI/2)
			m.beam(Vector3(.11,2.16,0),Vector3(.158,2.36,0),.015,.015,METAL)
		var light := MeshInstance3D.new()
		light.mesh = card
		light.position = Vector3(pos.x,2.26,pos.y)
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(light)
	if not poles.is_empty(): m.finish(parent,"Quayside lanterns",metal)
	shadows.place()
	bulbs.place()
