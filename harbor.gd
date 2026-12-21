## The permanent scenery has no collision or gameplay logic. The board can
## change without rebaking lighting or moving any of its decorative meshes.
extends Node3D

const Batch = preload("res://harbor/batch.gd")
const COBBLE := Color("9b9381")
const STONE := Color("b6a98e")
const GRANITE := Color("7d7a74")
const TAR := Color("595e60")
const PAINT := Color("afa795")
const OCHRE := Color("ba8240")
const RED := Color("7b4633")
const TEAL := Color("36555b")
const NAVY := Color("293844")
const IRON := Color("333d45")
const GLASS := Color("253641")
const TILE := Color("765141")
const TIMBER := Color("745340")
const BONE := Color("dbd6c5")

var _rng := RandomNumberGenerator.new()
var _mat := StandardMaterial3D.new()
var _paving: ShaderMaterial
var _limestone: ShaderMaterial
var _asphalt: ShaderMaterial
var _terracotta: ShaderMaterial
var _marine: ShaderMaterial
var _shade_mat := StandardMaterial3D.new()
var _roof: MeshInstance3D
var _hulls: Array[MeshInstance3D] = []
var _quality := 0
var _sea: ShaderMaterial
var _clock := 0.0
var _cargo: MeshInstance3D
var _detail: MeshInstance3D
var _lights := Batch.new()
var _bulbs: MeshInstance3D
var _light_material := StandardMaterial3D.new()


var buildings := []
var district := false

var board_width := 32
var roofs := {}
var upper_decks := {}
const L = preload("res://layout.gd")

func build(large:=false,sim=null) -> void:
	district = large
	board_width = sim.extent if sim else 32
	preload("res://harbor/lamps.gd").configure(large,sim)
	_rng.seed = 13247
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 0.92
	_paving = ShaderMaterial.new()
	_paving.shader = preload("res://harbor/surface.gdshader")
	_paving.set_shader_parameter("lamps",preload("res://harbor/lamps.gd").irradiance())
	var stain := FastNoiseLite.new()
	stain.seed = 8049
	stain.frequency = 0.063
	stain.fractal_octaves = 5
	var mask := stain.get_seamless_image(256,256)
	mask.generate_mipmaps()
	_paving.set_shader_parameter("wear",ImageTexture.create_from_image(mask))
	const ATLAS = "res://art/materials.png"
	if ResourceLoader.exists(ATLAS):
		var paint := load(ATLAS) as Texture2D
		if paint:
			_paving.set_shader_parameter("paint",paint)
			_paving.set_shader_parameter("has_paint",true)
	_limestone = _finish_for(1)
	_asphalt = _finish_for(2)
	_terracotta = _finish_for(3)
	_marine = _finish_for(4)
	_shade_mat.vertex_color_use_as_albedo = true
	_shade_mat.vertex_color_is_srgb = true
	_shade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shade_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var shadows := Batch.new()
	if district and not sim.layout.is_empty():
		_generated(sim,shadows)
	elif district:
		_district(shadows)
	else:
		_quay()
		_roads()
		_office()
		_dock()
		_town(shadows)
		_ships(shadows)
		_weathering(shadows)
		_storm_barriers(shadows)
		_aftermath(shadows)
	preload("res://harbor/lamps.gd").install(self,_lights,shadows,_mat)
	if not district or sim.layout.is_empty() or sim.layout.setting!="indoor": _water()
	if not shadows.points.is_empty(): shadows.finish(self, "Contact shadows and rainwater", _shade_mat).cast_shadow = 0
	_light_material.vertex_color_use_as_albedo = true
	_light_material.vertex_color_is_srgb = true
	_light_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bulbs = _lights.finish(self,"Blackout lamps",_light_material)
	_bulbs.cast_shadow = 0
	set_quality(_quality)


func _ferry(shadows:Batch,offset:float) -> void:
	# Move the gangway, boats, deck lamps and their contact patches as one.
	var start := get_child_count()
	_dock()
	_ships(shadows)
	for i in range(start,get_child_count()): get_child(i).position.x += offset
	for batch in [_lights,shadows]:
		for j in batch.points.size(): batch.points[j].x += offset
		batch.place()

func _district(shadows:Batch) -> void:
	_ferry(shadows,51.)
	var paving := Batch.new()
	var asphalt := Batch.new()
	var street := Batch.new()
	var trim := Batch.new()
	street.block(47.5,-.39,47.5,96,.69,96,GRANITE)
	for z in 6:
		for x in 6:
			_pave(paving,7.5+16*x,7.5+16*z,16,16,14,14,-.033,_tone(COBBLE,.084))
	for axis in 2:
		var roads:Array = preload("res://layout.gd").STREETS[axis]
		for pos in roads:
			for m in [asphalt,trim]:
				m.place(47.5 if axis==0 else pos,0,pos if axis==0 else 47.5,axis*PI*.5)
			asphalt.tile(0,0,96,4.1,-.028+axis*.001,TAR)
			for j in range(-47,48):
				var crossing := (j+47.5) if axis==0 else (47.5-j)
				var join := false
				for lane in preload("res://layout.gd").STREETS[1-axis]:
					if absf(lane-crossing)<2.5: join = true
				if join: continue
				if j%3==0: trim.tile(j,0,1.24,.061,-.018,PAINT)
				for side in [-1,1]:
					trim.tile(j,side*2.01,.98,.12,-.015,_tone(STONE,.09))
					trim.tile(j,side*1.79,.99,.038,-.02,OCHRE)
				if j%7==0: trim.tile(j,-1.62,.48,.24,-.012,IRON)
	trim.place()
	_pave(paving,48,44.5,13,12,13,12,-.011,STONE)
	for x in [43,53]:
		trim.tile(x,44.5,.11,10,-.005,TEAL)
	for x in [60.5,64.5]:
		for side in [-1,1]: trim.tile(x,27.5+side,4,.084,-.007,OCHRE)
	for i in range(0,96,2):
		trim.tile(i+.5,-.41,1.94,.18,-.012,STONE)
		if i%6==0 and i!=54:
			street.drum(i,.11,-.4,.12,.09,.28,IRON)
			street.drum(i,.25,-.4,.14,.14,.06,OCHRE)
	for i in 11:
		trim.tile(73.6+i*.38,1.27,.18,1.15,-.006,BONE)
	for b in preload("res://exchange.gd").BLOCKS:
		_warehouse(b,shadows)
	for i in 115:
		var x := _rng.randf_range(1,95)
		var z := _rng.randf_range(2,94)
		shadows.place(x,0,z)
		shadows.drum(0,-.007,0,_rng.randf_range(.3,1.6),.42,.001,Color(.06,.11,.15,.24),11,.5)
		for j in 3:
			trim.tile(x+_rng.randf(),z+_rng.randf(),.14,.09,-.004,_tone(STONE,.18))
	shadows.place()
	street.finish(self,"Seawall and bollards",_limestone)
	paving.finish(self,"Market and meeting hall",_paving).cast_shadow = 0
	asphalt.finish(self,"Haul roads",_asphalt).cast_shadow = 0
	trim.finish(self,"Crossings and loading bays",_mat).cast_shadow = 0

func _warehouse(b:Array,shadows:Batch) -> void:
	var m := Batch.new()
	var w:float = b[2]
	var d:float = b[3]
	var x:float = b[0]+w*.5-.5
	var z:float = b[1]+d*.5-.5
	var h := _rng.randf_range(1.72,2.56)
	var color:Color = [RED,TEAL,GRANITE,TILE,STONE][_rng.randi_range(0,4)]
	shadows.place(x,0,z)
	shadows.tile(.28,.28,w+.68,d+.68,-.006,Color(.04,.06,.09,.48))
	m.place(x,0,z)
	m.block(0,h*.5,0,w,h,d,color)
	m.block(0,.11,0,w+.015,.28,d+.015,IRON)
	m.block(0,h,0,w+.1,.12,d+.1,STONE)
	m.block(0,h+.063,0,w-.19,.04,d-.19,NAVY)
	for i in range(1,int(w*2)):
		m.block(i*.5-w*.5,h+.086,0,.035,.03,d-.22,GRANITE)
	for i in range(1,int(w),4):
		m.block(i-w*.5,h+.18,.3,1.03,.28,1.32,TEAL)
		m.drum(i-w*.5,h+.34,.3,.41,.41,.06,IRON,12)
	for k in 4:
		var length := d if k%2 else w
		var face := -(w if k%2 else d)*.5-.026
		m.place(x,0,z,k*PI*.5)
		for j in range(1,int(length),2):
			var at := j-length*.5
			m.block(at,1.18,face,1.35,.77,.069,IRON)
			m.block(at,1.2,face-.05,1.23,.62,.023,GLASS if j%3 else OCHRE)
			m.block(at,1.2,face-.075,.071,.67,.03,BONE)
			m.block(at,.82,face-.064,1.46,.085,.11,STONE)
			m.block(at-.91,h*.5,face,.131,h,.09,color.darkened(.25))
	buildings.append(m.finish(self,"Bonded warehouse",_limestone))

func _finish_for(area: int) -> ShaderMaterial:
	var mat: ShaderMaterial = _paving.duplicate()
	mat.set_shader_parameter("area",area)
	return mat


func lightning(strength:float) -> void:
	for material in [_paving,_asphalt,_limestone,_marine,_sea]:
		if material: material.set_shader_parameter("lightning",strength)

func set_roof(show_roof: bool) -> void:
	if _roof:
		_roof.visible = show_roof


func set_quality(level: int) -> void:
	_quality = level
	if _sea:
		_sea.set_shader_parameter("fine_wave", 0.0 if level == 0 else 1.0)
	if _detail:
		_detail.visible = level > 0
	if _cargo:
		_cargo.visible = level > 0


func _process(delta: float) -> void:
	_clock += delta
	for i in _hulls.size():
		var t := _clock * (0.86 + i * 0.05) + i
		_hulls[i].position.y = sin(t) * (0.015 if i == 0 else 0.035)
		_hulls[i].rotation.z = sin(t * 0.65) * (0.003 if i == 0 else 0.025)


func _tone(color: Color, spread: float) -> Color:
	var tint := _rng.randf_range(1.0-spread, 1.0+spread)
	return Color(color.r*tint, color.g*tint, color.b*tint)


## Stagger joints to keep the visual tile pattern distinct from the gameplay grid.
func _pave(m: Batch, x: float, z: float, w: float, d: float, cols: int, rows: int,
		h: float, color: Color, variation := 0.055) -> void:
	m.tile(x,z,w,d,h-0.004,color.darkened(0.16))
	var left := x-w/2
	var top := z-d/2
	var width := w/cols
	var depth := d/rows
	for j in rows:
		var offset := 0.5 if j%2 == 0 else 0.0
		for i in range(-1,cols):
			var lo := maxf(left, left+(i+offset)*width)
			var hi := minf(left+w, left+(i+offset+1)*width)
			if hi-lo > 0.02:
				m.tile((lo+hi)*0.5,top+(j+0.5)*depth,hi-lo-0.015,depth-0.012,h,_tone(color,variation))


func _quay() -> void:
	var m := Batch.new()
	m.block(4.45,-0.95,27.0,54.1,1.75,55.0,GRANITE)
	# Warm market stones, concrete loading apron and the waterside promenade.
	_pave(m,7,15.5,15,32,21,65,-0.04,COBBLE,0.084)
	_pave(m,25,15.5,13,32,5,14,-0.04,Color("848685"),0.096)
	_pave(m,15.5,0.8,32,2.6,24,4,-0.03,Color("a5a599"))
	_pave(m,30.85,16.8,1.3,29.4,2,23,-0.03,Color("a5a599"))
	# Border stones and a pavement medallion in the empty south-west plaza.
	for i in 35:
		m.tile(0.24,2.52+i*0.83,0.27,0.78,-0.022,_tone(STONE,0.055))
	for i in 16:
		m.tile(1.0+i*0.83,15.32,0.78,0.3,-0.022,_tone(STONE,0.055))
	_compass(m,5,20,2.4)
	for i in 36:
		m.tile(0.3+i*0.84,2.19,0.74,0.09,-0.022,PAINT)
	# Salt and wear along the edge, recesses between the quay stones.
	for dir in 2:
		if dir == 0:
			m.place(-0.5,0,-0.5)
		else:
			m.place(31.5,0,-0.5,-PI/2)
		for i in range(-14 if dir==0 else 0,32 if dir==0 else 46):
			m.block(i+0.5,-0.49,0.055,0.985,0.81,0.27,_tone(Color("988c7e"),0.11))
			m.block(i+0.5,-0.07,0.075,0.99,0.09,0.35,_tone(STONE,0.075))
			if i%4 == 0 or i%4 == 1:
				m.tile(i+0.5,0.32,0.94,0.08,-0.018,OCHRE if i%2 == 0 else IRON)
			if i%3 == 0:
				m.block(i+0.42,-0.4,-0.153,0.19,0.61,0.21,Color("343f42"))
			if i%6 == 1:
				m.drum(i+0.55,0.022,0.085,0.106,0.092,0.13,IRON)
				m.drum(i+0.55,0.122,0.085,0.128,0.128,0.078,OCHRE)
	m.finish(self,"Limestone and concrete",_limestone)


func _compass(m: Batch, x: float, z: float, radius: float) -> void:
	m.drum(x,-0.036,z,radius,radius,0.014,Color("7c6759"),32)
	m.drum(x,-0.033,z,radius*0.97,radius*0.97,0.016,STONE,32)
	m.drum(x,-0.03,z,radius*0.87,radius*0.87,0.018,Color("a69479"),32)
	for i in 8:
		m.place(x,-0.017,z,i*PI/4)
		var end := Vector3(0,0,radius*(0.89 if i%2 == 0 else 0.58))
		var left := Vector3(-radius*0.094,0,0.24*radius)
		var right := Vector3(radius*0.094,0,0.24*radius)
		m.face(Vector3.ZERO,right,end,end,STONE)
		m.face(Vector3.ZERO,end,left,left,Color("95755f"))
	m.place()


func _roads() -> void:
	var m := Batch.new()
	# Both streets carry a dashed divider, tactile edges, drains and curb paint.
	for horizontal in [false,true]:
		if horizontal:
			m.place(-21,0,26.5,PI/2)
		else:
			m.place(16.5,0,2.7)
		var length := 52.0
		var junction := 37.5 if horizontal else 23.8
		var h := -0.035 if horizontal else -0.032
		m.tile(0,length/2,4.0,length,h,TAR)
		for i in range(0,52):
			if absf(i-junction) < 2.6:
				continue
			for side in [-1,1]:
				m.tile(side*1.82,i+0.5,0.052,0.989,-0.026,_tone(PAINT,0.1))
				m.tile(side*1.96,i+0.5,0.11,0.989,-0.026,_tone(GRANITE,0.07))
				if i%9 == 0:
					m.tile(side*1.68,i+0.37,0.19,0.4,-0.022,IRON)
					for j in 6:
						m.tile(side*1.68,i+0.205+j*0.065,0.17,0.02,-0.018,GRANITE)
			if i%2 == 0 and absf(i-junction) > 4.2:
				m.tile(0,i+0.54,0.07,0.93,-0.023,PAINT)
			if i%13 == 4:
				m.drum(-1,-0.028,i+0.45,0.22,0.22,0.01,IRON,12)
				m.drum(-1,-0.025,i+0.45,0.172,0.172,0.012,GRANITE,12)
			m.tile(_rng.randf_range(-1.6,1.6),i+0.37,0.032,0.61,-0.029,_tone(TAR,0.1))
		for side in [-1,1]:
			for j in 10:
				m.tile(-1.67+j*0.37,junction+3.0*side,0.201,0.77,-0.025,_tone(PAINT,0.04))
			m.tile(-0.9*side,junction+3.6*side,1.6,0.08,-0.024,PAINT)
	# A subtle ring of painted traffic islands and loading markings.
	m.place()
	for j in 2:
		var center := 22.5+j*4
		for side in [-1,1]:
			for edge in [-1,1]:
				m.tile(center+side*1.65,9.5+edge*1.21,0.76,0.079,-0.023,OCHRE)
				m.tile(center+side*1.99,9.5+edge*0.94,0.08,0.56,-0.023,OCHRE)
		_bay_number(m,center,11.49,j+1)
	for i in 19:
		m.tile(19.31,4.46+i*0.96,0.09,0.84,-0.022,OCHRE)
		m.tile(29.78,4.46+i*0.96,0.09,0.84,-0.022,OCHRE)
	for z in [4.0,15.0,22.0]:
		for i in 10:
			m.tile(19.92+i*1.01,z,0.74,0.07,-0.022,PAINT)
	# Ferry approach.
	for side in [-1,1]:
		for i in 6:
			m.tile(24.5+side*2.18,0.29+i*0.53,0.11,0.45,-0.018,PAINT)
	for x in [23.5,25.5]:
		m.tile(x,1.26,0.115,0.77,-0.018,PAINT)
		m.face(Vector3(x, -0.017, 0.45),Vector3(x+0.35,-0.017,0.99),
			Vector3(x-0.35,-0.017,0.99),Vector3(x-0.35,-0.017,0.99),PAINT)
	# Loose bits of plaster, chips in paint and short, irregular road seams.
	for i in 133:
		var on_street := i%2 == 1
		var x := _rng.randf_range(0.0,30.8)
		var z := _rng.randf_range(0.7,30.7)
		if z<14.0 and z>5.0 and x>4.0 and x<14.0:
			continue
		if on_street:
			if i%4==1:
				x = _rng.randf_range(14.7,18.3)
			else:
				z = _rng.randf_range(24.6,28.3)
		var tint := TAR if on_street else (COBBLE if x<14.5 else GRANITE)
		for j in range(2,6):
			m.place(x+_rng.randf_range(-0.26,0.26),-0.015,z+_rng.randf_range(-0.22,0.22),j*1.31)
			m.tile(0,0,_rng.randf_range(0.06,0.19),0.046,0,_tone(tint,0.13))
	m.place()
	m.finish(self,"Port streets and markings",_asphalt)


func _bay_number(m: Batch,x: float,z: float,n: int) -> void:
	var segments := [
		Vector2(-0.3,0),Vector2(0.0,-0.3),Vector2(0.0,0.3),
		Vector2(0.3,0),Vector2(0.0,0),Vector2(-0.3,-0.15),Vector2(0.3,0.15)]
	for i in 2:
		var center := x-0.39 if i == 0 else x+0.39
		if i == 0:
			for seg in [0,1,2,3]:
				var p: Vector2 = segments[seg]
				m.tile(center+p.x,z+p.y,0.081 if p.x else 0.58,0.68 if p.x else 0.08,-0.022,PAINT)
		elif n == 1:
			m.tile(center,z,0.086,0.67,-0.022,PAINT)
			m.tile(center-0.08,z-0.28,0.22,0.08,-0.022,PAINT)
		else:
			for dz in [-0.30,0,0.30]:
				m.tile(center,z+dz,0.57,0.08,-0.022,PAINT)
			m.tile(center+0.25,z-0.15,0.08,0.33,-0.022,PAINT)
			m.tile(center-0.25,z+0.15,0.08,0.33,-0.022,PAINT)


func _office() -> void:
	var m := Batch.new()
	_pave(m,9,9.5,8.1,7.1,14,12,-0.026,Color("bab5a5"),0.047)
	for side in [-1,1]:
		m.tile(9+side*3.66,9.5,0.13,6.36,-0.021,TEAL)
		m.tile(9+side*3.51,9.5,0.045,6.36,-0.021,TEAL)
		m.tile(9,9.5+side*3.11,7.3,0.13,-0.021,TEAL)
		m.tile(9,9.5+side*2.96,7.3,0.045,-0.021,TEAL)
	for p in [Vector2(9,12.46),Vector2(6,6.54),Vector2(12.42,10)]:
		m.tile(p.x,p.y,0.74,0.74,-0.017,Color("815c42"))
		m.tile(p.x,p.y,0.65,0.65,-0.013,Color("ad8055"))
	# Painted customs insignia on the floor, aligned under the case.
	m.drum(9,-0.025,9,1.1,1.1,0.011,TEAL,24)
	m.drum(9,-0.022,9,1.02,1.02,0.012,STONE,24)
	m.drum(9,-0.019,9,0.87,0.87,0.014,TEAL,24)
	m.finish(self,"Customs mosaic",_paving)
	m = Batch.new()
	m.place(9,1.62,9.5)
	m.block(0,0.032,0,8.57,0.074,7.6,STONE,0.76,true)
	_roof_tiles(m,8.8,7.74,1.12,0.08,0.19,TILE)
	# A white roof vent and raised lantern skylight on the ridge.
	m.block(-2.62,1.23,0,0.51,0.48,0.54,STONE)
	m.block(-2.62,1.5,0,0.62,0.12,0.68,TIMBER)
	for i in 2:
		m.drum(-2.76+0.3*i,1.69,0,0.104,0.11,0.3,TILE)
	m.block(0.61,1.19,0,2.38,0.35,0.7,TEAL)
	m.block(0.61,1.38,0,2.54,0.07,0.86,STONE)
	for i in 6:
		m.block(-0.35+i*0.386,1.426,0,0.338,0.035,0.75,Color("73a2a4"))
	_roof = m.finish(self,"Customs roof",_terracotta)


func _roof_tiles(m: Batch, w: float, d: float, rise: float, eave: float,
		step: float, color: Color) -> void:
	var half := w/2
	var depth := d/2
	var tip := eave+rise
	var ridge := maxf(0.1, half-depth*0.74)
	var a := Vector3(-half,eave,-depth)
	var b := Vector3(half,eave,-depth)
	var c := Vector3(half,eave,depth)
	var e := Vector3(-half,eave,depth)
	var l := Vector3(-ridge,tip,0)
	var r := Vector3(ridge,tip,0)
	m.face(a,b,r,l,color,0.9)
	m.face(b,c,r,r,color,0.9)
	m.face(c,e,l,r,color,0.9)
	m.face(e,a,l,l,color,0.9)
	if step <= 0.0:
		return
	for ends in [[a,l],[b,r],[c,r],[e,l],[l,r]]:
		m.beam(ends[0],ends[1],0.107,0.11,color.lightened(0.09))
	# Ridged clay courses in diminishing lengths over each sloping roof plane.
	var count := ceili(half*2 / step)
	for i in count:
		var x := (i+0.5)*w/count-half
		var part := clampf((absf(x)-ridge)/(half-ridge),0.0,1.0)
		var tint := _tone(color.lightened(0.06),0.045)
		for side in [-1,1]:
			var ver := Vector3(x,eave,side*depth)
			m.beam(ver,Vector3(x,tip-rise*part,side*depth*part),0.055,0.052,tint)
	for i in range(1,ceili(depth/step)):
		var z := i*step
		for side in [-1,1]:
			for dir in [-1,1]:
				var edge := Vector3(side*half,eave,z*dir)
				m.beam(edge,Vector3(side*lerpf(ridge,half,z/depth),tip-rise*z/depth,z*dir),0.055,0.052,color.lightened(0.07))


func _dock() -> void:
	var m := Batch.new()
	# Movable-looking gangway attached to the stationary land, with guardrails.
	m.block(24.5,-0.105,-1.16,4.25,0.18,1.59,TIMBER)
	for i in 12:
		m.tile(24.5,-0.58-i*0.12,4.13,0.104,0.002,_tone(Color("ca9561"),0.09))
	for side in [-1,1]:
		var x: float = 24.5+side*2.03
		m.block(x,0.075,-1.2,0.11,0.15,1.53,OCHRE)
		m.block(x,0.61,-1.2,0.043,0.058,1.53,PAINT,1,true)
		for i in 4:
			m.block(x,0.31,-0.54-i*0.45,0.053,0.63,0.053,TEAL)
	# Fishing pier and stacks of plastic fish crates.
	m.block(7.05,-0.21,-3.23,1.73,0.26,5.57,TIMBER)
	for i in 30:
		m.tile(7.05,-0.60-i*0.181,1.75,0.172,-0.071,_tone(Color("bd8a56"),0.07))
	for x in [6.27,7.83]:
		for i in 4:
			m.drum(x,-0.375,-0.83-i*1.64,0.094,0.108,1.31,TIMBER)
			m.drum(x,0.21,-0.83-i*1.64,0.123,0.123,0.08,BONE)
	for i in 4:
		m.block(7.4,0.022+i*0.175,-2.8,0.48,0.132,0.58,TEAL if i%2 else RED)
		m.block(7.4,0.094+i*0.175,-2.8,0.51,0.056,0.61,STONE)
	m.finish(self,"Boarding and fishing piers",_marine)


## Townhouses along the two inland streets, away from the playable perimeter.
func _town(shadows: Batch) -> void:
	var m := Batch.new()
	var detail := Batch.new()
	_pave(m,-3,16,4.94,32.9,5,37,-0.052,Color("9f9e94"))
	_pave(m,14,34,35,4.95,32,5,-0.052,Color("9f9e94"))
	for side in 2:
		var origin := Vector3(-7.35,0,31.5) if side == 0 else Vector3(-0.5,0,38.38)
		var yaw := PI*0.5 if side == 0 else PI
		# Local positive Z always points from the façade to the playable area.
		if side == 1:
			origin.x = 31.5
		var basis := Basis(Vector3.UP,yaw)
		var front := Batch.new()
		var x := 0.0
		while x < 31.6:
			var width := minf(32.0-x,_rng.randf_range(3.5,5.4))
			if side == 1 and x<13.0 and x+width>13.0:
				width = 13.0-x
			if side == 0 and x<3.0 and x+width>3.0:
				width = 3.0-x
			if width>1.5:
				front.axes = basis
				front.origin = origin+basis*Vector3(x+width/2,0,0)
				var levels := _rng.randi_range(2,3)
				var damaged:bool = (side==1 and x>=17. and x<22.) or (side==0 and x>6. and x<11.5)
				if damaged:
					_ruin(front,shadows,width-.07)
				else:
					_house(front,width-0.06,levels)
			x += width
			if (side == 1 and absf(x-13.0)<0.1) or (side == 0 and absf(x-3.0)<0.1):
				x += 4.0
		front.finish(self,"West terraces" if side==0 else "South terraces",_paving)
		# Distant blocks omit individual roof tiles. Preserve both streets
		# beyond the playable map, even on the lowest graphics preset.
		for row in 2:
			var outlying := Batch.new() if row==0 else detail
			for i in range(-2 if side==0 else 0,7):
				var center := i*4.48+2.2
				var junction := 15.0 if side==1 else 5.0
				if absf(junction-center)<3.45:
					continue
				outlying.axes = basis
				outlying.origin = origin+basis*Vector3(center,0,-5.54-row*5.7)
				var h := _rng.randf_range(2.46,4.9)
				outlying.block(0,h/2,0,4.34,h,4.1,_tone(STONE,0.11))
				outlying.block(-0.89,h+0.72,0.85,0.42,0.96,0.4,STONE)
				_roof_tiles(outlying,4.58,4.35,0.86,h,0.0,_tone(TILE,0.17))
				for j in 3:
					outlying.block(j-1,h-0.81,2.075,0.51,0.81,0.1,GLASS)
					outlying.block(j-1,h-0.81,-2.075,0.51,0.81,0.1,GLASS)
			if row==0:
				outlying.finish(self,"West streets" if side==0 else "South streets",_paving)
		for i in range(3,34,4):
			if (side == 1 and absf(i-15)<3) or (side == 0 and absf(i-5)<3):
				continue
			var p := origin+basis*Vector3(i,-0.047,4.32)
			for group in [m,shadows]:
				group.axes = basis
				group.origin = p
			if i%12==3: _fallen(m,shadows)
			else: _tree(m,shadows)
			m.block(1.19,0.31,-0.14,1.09,0.096,0.41,TIMBER)
			for j in [-1,1]:
				m.block(1.19+j*0.36,0.17,-0.14,0.083,0.32,0.28,IRON)
			if i%8==3:
				_lamp(m,1.94,0.1)
			elif i%8==7:
				m.block(.38,.22,-.22,.26,.55,.22,IRON)
			_wash(shadows,1.26,-.14,.89,.43,.45,0.,.034)
		_wires(m,basis,origin)
		# Segmented, subtly shaded out-of-bounds curb.
		m.axes = basis
		m.origin = origin+basis*Vector3(0,-0.06,6.72)
		for i in 32:
			if (side == 1 and i>=13 and i<=16) or (side == 0 and i>=3 and i<=6):
				continue
			m.block(i+0.5,0,0,0.98,0.1,0.21,_tone(STONE,0.09))
	m.finish(self,"Esplanade",_limestone)
	_detail = detail.finish(self,"Rooftops beyond the plaza",_paving)
	shadows.place()
	shadows.tile(-4.11,15.39,3.58,31.64,-0.015,Color(0.1,0.14,0.21,0.17))
	shadows.tile(15.61,36.17,31.9,1.13,-0.015,Color(0.1,0.14,0.21,0.15))


func _house(m: Batch,w: float,levels: int) -> void:
	_lights.origin = m.origin
	_lights.axes = m.axes
	var stucco: Color = [Color("b89269"), Color("beb1a1"), Color("ba7b60"), Color("8c9a88"), Color("b8a277")][_rng.randi_range(0,4)]
	var shutter: Color = [TEAL,Color("476b55"),Color("416d8b")][_rng.randi_range(0,2)]
	var h := levels*1.57+0.21
	m.block(0,h/2-0.045,0,w,h,4,stucco,0.8)
	m.block(0,0.15,0,w+0.04,0.37,4.08,GRANITE)
	m.block(0,h,0,w+0.15,0.17,4.17,BONE)
	m.block(w*0.42,h+0.27,0.67,0.34,0.97,0.34,STONE)
	m.block(w*0.42,h+0.79,0.67,0.46,0.096,0.46,RED)
	_roof_tiles(m,w+0.24,4.27,0.83,h+0.1,0.29,_tone(TILE,0.16))
	# Bare copper drainpipes, broken downspout, damp beneath the eaves.
	for z in [-2.1,2.1]:
		m.block(-w*.46,h*.51,z,.08,h-.3,.09,Color("554c3d"))
		m.block(0,h-.18,z*.97,w,.176,.084,stucco.darkened(.45),1.27)
		for k in 5:
			m.block(-w*.46,.42+k*.51,z,.115,.049,.105,GRANITE)
		m.beam(Vector3(-w*.46,.22,z),Vector3(-w*.46,.11,z*1.12),.08,.09,IRON)
		if _rng.randf()>.32:
			var x := _rng.randf_range(-w*.4,w*.4)
			m.block(x,h*.5,z,.57,.42,.24,GRANITE)
			m.block(x,h*.5,z*1.059,.48,.34,.019,IRON)
			for k in 7:
				m.block(x-.20+k*.066,h*.5,z*1.067,.027,.32,.021,Color("726e64"))
	# Loft antenna and drifting weathered roof patches.
	if _rng.randf()>.45:
		m.block(-.59,h+1.51,.1,.044,1.85,.048,IRON)
		m.block(-.59,h+2.29,.1,.98,.032,.039,IRON)
		for k in 4:
			m.block(-.94+.24*k,h+2.31,.1,.025,.026,.77-.097*k,IRON)
	var cols := maxi(2,int(w/1.22))
	for j in levels:
		var y := 0.83+j*1.57
		if j>0:
			m.block(0,y-0.76,2.035,w+0.04,0.091,0.115,BONE,0.78,true)
		for side in [-1,1]:
			for z in [-0.96,0.96]:
				m.block(side*(w/2+0.023),y,z,0.061,0.87,0.67,STONE)
				m.block(side*(w/2+0.061),y,z,0.044,0.75,0.55,GLASS)
				m.block(side*(w/2+0.083),y,z+0.36,0.049,0.75,0.17,shutter)
				m.block(side*(w/2+0.083),y-0.4,z,0.17,0.08,0.66,STONE)
		for i in cols:
			var x := (i+0.5)*w/cols-w/2
			# The reverse angle sees the back of this row.
			m.block(x,y,-2.027,0.58,0.82,0.058,BONE)
			m.block(x,y,-2.065,0.47,0.73,0.045,GLASS)
			m.block(x+0.35,y,-2.052,0.18,0.74,0.076,shutter)
			m.block(x,y-0.38,-2.096,0.66,0.082,0.23,STONE)
			if (i+j+roundi(m.origin.x+m.origin.z))%6==0:
				_lights.block(x,y,-2.097,0.39,0.63,0.032,Color("db8744"))
				m.block(x,y,-2.129,0.036,0.74,0.021,IRON)
			elif (i-j)%3==0:
				m.beam(Vector3(x-0.32,y+0.34,-2.124),Vector3(x+0.32,y-0.22,-2.124),0.083,0.11,TIMBER)
				m.beam(Vector3(x-0.32,y-0.23,-2.152),Vector3(x+0.32,y+0.24,-2.152),0.068,0.096,Color("997654"))
			if j==0 and i==0:
				m.block(x,0.67,2.06,0.84,1.41,0.08,STONE)
				m.block(x,0.62,2.11,0.71,1.32,0.052,shutter)
				m.block(x,1,2.134,0.56,0.38,0.04,GLASS)
			else:
				m.block(x,y,2.038,0.62,0.94,0.1,BONE)
				m.block(x,y,2.09,0.5,0.82,0.049,GLASS)
				if (i+j+roundi(m.origin.x+m.origin.z))%5==1:
					_lights.block(x,y,2.112,0.46,0.75,0.023,Color("ffc05f"))
				elif (i+j)%3==0:
					m.beam(Vector3(x-0.33,y-0.21,2.15),Vector3(x+0.33,y+0.24,2.15),0.074,0.14,TIMBER)
					m.beam(Vector3(x-0.33,y+0.31,2.18),Vector3(x+0.33,y+0.1,2.18),0.077,0.12,Color("a57c52"))
				m.block(x,y,2.12,0.034,0.81,0.022,STONE)
				m.block(x,y-0.45,2.106,0.72,0.091,0.26,STONE)
				for side in [-1,1]:
					m.block(x+side*0.405,y,2.065,0.21,0.8,0.066,shutter)
					m.block(x+side*0.405,y+0.28,2.106,0.19,0.035,0.028,shutter.lightened(0.2))
	if _rng.randf()>0.4:
		# Collapsed shop canvas. Torn sections and uncovered steel frames
		# distinguish this row from the usable market stalls.
		var canvas := _tone(Color("736651"),.16)
		m.block(0,1.48,2.08,w*.96,.075,.15,IRON)
		for i in 13:
			var left := (i/13.0-0.5)*w*0.94
			var right := left+w*0.94/13
			var tint := _tone(canvas,.07)
			if i%4==0:
				m.beam(Vector3(left,1.5,2.04),Vector3(left,1.15,2.86),.052,.044,IRON)
			if i==2 or i==8: continue
			var d := _rng.randf_range(.24,.61) if i in [1,3,7] else .79
			var y := 1.22-.012*i+_rng.randf_range(-.05,.03)
			m.face(Vector3(left,1.51,2.06),Vector3(right,1.51,2.06),Vector3(right,y,2.06+d),Vector3(left,y+.03,2.06+d),tint)
			m.block((left+right)/2,y-.04,2.06+d,right-left,.121 if i!=7 else .42,.041,tint)
	else:
		m.block(0,1.71,2.21,w*0.7,0.14,0.68,STONE,0.8,true)
		m.block(0,2.18,2.52,w*0.7,0.037,0.038,IRON)
		for i in 16:
			m.block((i/15.0-0.5)*w*0.7,1.97,2.52,0.028,0.44,0.028,IRON)


func _wires(m:Batch, basis:Basis, p:Vector3) -> void:
	m.axes = basis
	m.origin = p
	for i in 5:
		var x := i*7.2+.62
		var top := 3.3+.11*sin(i)
		m.block(x,top*.5,3.12,.083,top,.086,TIMBER)
		m.block(x,top,3.12,.057,.05,.64,IRON)
		if i>3: continue
		for k in 2:
			if k==0 and i==1: continue
			var z := 2.88+.44*k
			var last := Vector3(x,top,z)
			for j in range(1,8):
				var t := j/7.
				var next := Vector3(x+7.2*t,lerpf(top,3.3+.11*sin(i+1),t)-sin(t*PI)*(.46+.12*k),z)
				m.beam(last,next,.015,.016,IRON)
				last = next


func _ruin(m:Batch, shadow:Batch, w:float) -> void:
	# A broken apartment stack. Leave irregular wall returns, scorched roof
	# timbers, a surviving stair and small pockets of exposed floor tile.
	shadow.axes = m.axes
	shadow.origin = m.origin
	_wash(shadow,0,2.2,w*.82,1.36,.69)
	m.block(0,.13,0,w,.32,4,GRANITE)
	m.block(0,1.48,-1.88,w,2.96,.21,Color("71665a"))
	m.block(.12,1.66,.03,w*.91,.15,3.74,Color("756963"),.64,true)
	m.block(-w*.3,.81,-1.72,.69,1.36,.11,IRON)
	m.block(w*.18,1.18,-1.71,.74,.68,.15,GLASS)
	for i in 13:
		m.block(-w*.42,.27+i*.11,1.5-i*.15,.63,.12,.16,GRANITE)
	for side in [-1,1]:
		for i in 9:
			var h := 2.96-.196*i+_rng.randf_range(-.41,.44)
			m.block(w*.47*side,h*.5,-1.82+i*.437,.205,h,.44,_tone(Color("9c826a"),.19))
			m.block(w*.47*side,h+.061,-1.82+i*.437,.167,.135,.29,RED)
		for i in 5:
			var h := _rng.randf_range(.55,1.49)-i*.079
			m.block(w*.085*side*(5.26-i),h*.5,1.92,w*.088,h,.24,_tone(STONE,.29))
			m.block(w*.085*side*(5.26-i),h+.051,1.9,.164,.122,.15,RED)
	for i in 5:
		var x := -w*.39+i*w*.19
		m.beam(Vector3(x,3.14,-1.96),Vector3(x+.109*i,_rng.randf_range(1.53,2.17),.48+i*.29),.094,.119,Color("413a33"))
	for i in 57:
		var x := _rng.randf_range(-w*.41,w*.43)
		var z := _rng.randf_range(1.63,3.7)
		var a := m.axes
		var p := m.origin
		m.origin += m.axes*Vector3(x,maxf(.015,.35-(z-1.6)*.19),z)
		m.axes *= Basis(Vector3.UP,_rng.randf_range(-1.41,1.74))*Basis(Vector3.RIGHT,_rng.randf_range(-.57,.47))
		var tint:Color = [GRANITE,RED,STONE,IRON,TIMBER][i%5]
		m.block(0,0,0,_rng.randf_range(.13,.45),.14,.22,tint,.73,true)
		m.axes = a
		m.origin = p
	for z in [-2.043,-2.09]:
		m.block(.16,1.65,z,w*.87,.11,.064,GRANITE)
		for i in 3:
			m.block((i-1)*w*.31,1.12 if z< -2.05 else 2.36,z,.67,.89,.07,GLASS)
			m.block((i-1)*w*.31,.65 if z< -2.05 else 1.91,z,.76,.094,.23,GRANITE)


func _fallen(m:Batch,shadow:Batch) -> void:
	_wash(shadow,0,0,1.57,.86,.62,0.,.034)
	for i in 12:
		var x := _rng.randfn(-.34,.63)
		var z := _rng.randfn(0,.21)
		m.block(x,.11,z,.18,.24,.28,_tone(GRANITE,.31))
	m.beam(Vector3(-1.4,.26,.19),Vector3(.42,.32,.06),.23,.31,TIMBER)
	m.beam(Vector3(-1.15,.24,.12),Vector3(-1.48,.81,-.3),.057,.066,TIMBER)
	m.beam(Vector3(-.57,.22,.12),Vector3(-1.06,.49,.56),.05,.06,TIMBER)


func _tree(m: Batch,shadow: Batch) -> void:
	m.drum(0,.1,0,.47,.47,.23,GRANITE,9)
	m.drum(0,.2,0,.404,.4,.03,Color("443931"),9)
	m.drum(0,0.73,0,0.14,0.068,1.28,TIMBER,7)
	var sun := shadow.axes.inverse()*Vector3(1.05,0,1.05)
	shadow.drum(0,0.03,0,0.47,0.47,0.001,Color(0.1,0.13,0.18,0.35),10)
	shadow.face(Vector3(-0.09,0.029,0),Vector3(0.09,0.029,0),
		Vector3(sun.x+0.09,0.029,sun.z),Vector3(sun.x-0.09,0.029,sun.z),Color(0.1,0.14,0.21,0.21))
	_wash(shadow,sun.x,sun.z,1.27,1.12,.39,0.,.031)
	for i in 8:
		var a := i*2.4
		var rad := _rng.randf_range(.41,.95)
		var branch := Vector3(cos(a)*rad,_rng.randf_range(1.58,2.96),sin(a)*rad)
		var joint := Vector3(branch.x*.4,branch.y*.64,branch.z*.39)
		m.beam(Vector3(0,.83,0),joint,.081,.079,Color("473c34"))
		m.beam(joint,branch,.043,.044,TIMBER)
		for j in 3:
			var mid := joint.lerp(branch,.42+.21*j)
			var end := mid+Vector3(sin(a+2.6*j)*.37,.35,cos(a+2.6*j)*.39)
			m.beam(mid,end,.022,.024,Color("473c34"))
			if _rng.randf()>.36:
				var r := _rng.randf_range(.097,.324)
				var tint := _tone(Color("52543b"),.39)
				m.drum(end.x,end.y,end.z,r*.73,r,.19,tint,5)
				m.drum(end.x,end.y+.156,end.z,r,r*.38,.132,tint.lightened(.035),5)


func _lamp(m: Batch,x: float,z: float) -> void:
	m.drum(x,0.23,z,0.123,0.092,0.49,IRON,6)
	m.drum(x,1.16,z,0.06,0.043,1.91,IRON,6)
	_lights.origin = m.origin
	_lights.axes = m.axes
	_lights.drum(x,2.12,z,0.106,0.17,0.29,Color("ffbf60"),6)
	m.drum(x,2.33,z,0.21,0.02,0.17,IRON,6)


func _ships(shadows: Batch) -> void:
	_lights.place(24.5,0,-3.68)
	var m := Batch.new()
	# Three rings make the red waterline, white gunwale, and teal rub rail.
	_hull(m,-0.91,-0.39,5.18,5.41,1.75,1.92,Color("ac3e30"))
	_hull(m,-0.39,-0.06,5.41,5.47,1.92,1.96,BONE)
	_hull(m,-0.06,0.037,5.47,5.51,1.96,2.00,TEAL)
	_hull(m,0.037,0.062,5.51,5.48,2.00,1.94,Color("ceab75"))
	shadows.place(24.84,-0.59,-3.49)
	shadows.drum(0,0,0,6.08,6.08,0.001,Color(0.02,0.12,0.15,0.51),16,0.414)
	shadows.tile(0,0,10.64,4.38,0.01,Color(0.02,0.14,0.18,0.25))
	shadows.tile(-17.53,0.33,2.04,5.27,0.01,Color(0.02,0.14,0.18,0.55))
	shadows.place(24.5,0,-3.68)
	shadows.tile(0.17,0.76,8.08,1.29,0.078,Color(0.08,0.13,0.16,0.28))
	shadows.tile(3.92,-0.08,0.73,2.13,0.077,Color(0.08,0.13,0.16,0.23))
	for i in 23:
		m.tile(-4.67+0.364*i,1.33,0.353,1.16,0.069,_tone(Color("c59668"),0.05))
	# Cabin with wraparound windows and stepped observation deck.
	m.block(-0.29,0.69,-0.46,7.82,1.31,2.26,BONE)
	m.block(-0.29,1.38,-0.46,8.04,0.15,2.53,PAINT,1.0,true)
	m.block(-0.73,1.48,-0.46,4.04,0.09,2.07,TEAL)
	for side in [-1,1]:
		for i in 12:
			m.block(-3.82+i*0.645,0.99,-0.46+side*1.136,0.52,0.48,0.067,GLASS)
			if i in [1,2,7,9,11]:
				_lights.block(-3.82+i*0.645,0.989,-0.46+side*1.175,0.47,0.32,0.023,Color("ffbc5b"))
			m.block(-3.82+i*0.645,0.859,-0.46+side*1.174,0.52,0.065,0.016,TEAL)
		for i in 3:
			m.block(-0.29+side*3.928,0.98,-1.16+i*0.7,0.064,0.5,0.54,GLASS)
		for j in range(-4,4):
			if side==1 and absf(j)<2.65:
				continue
			m.block(j,0.336,side*1.876,0.043,0.56,0.043,TEAL)
			if j<3 and not (side==1 and j==-3):
				m.block(j+0.5,0.589,side*1.876,1.0,0.039,0.045,BONE)
		var line: Array[Vector3] = [Vector3(3,0.589,side*1.876),Vector3(4.67,0.589,side*1.17),Vector3(5.55,0.589,0)]
		for k in range(1,3):
			m.beam(line[k-1],line[k],0.051,0.051,BONE)
			m.block(line[k].x,0.336,line[k].z,0.043,0.56,0.043,TEAL)
		m.drum(-2.11+side*0.35,1.97,-0.53,0.26,0.24,1.11,RED,10)
		m.drum(-2.11+side*0.35,2.43,-0.53,0.264,0.264,0.17,IRON,10)
		m.drum(-2.11+side*0.35,2.26,-0.53,0.258,0.258,0.11,PAINT,10)
	for i in 2:
		m.block(-0.45,0.55,0.70,1.34,1.03,0.09,NAVY)
		m.block(-0.8+i*0.69,0.55,0.761,0.47,0.93,0.067,TIMBER)
		m.block(-0.8+i*0.69,0.77,0.812,0.32,0.38,0.052,Color("538f9a"))
		m.drum(-3.73,1.58,-0.98+i*0.92,0.34,0.36,0.23,OCHRE,12)
		m.drum(-3.73,1.728,-0.98+i*0.92,0.36,0.23,0.086,BONE,12)
	m.block(2.3,1.81,-0.5,1.65,0.78,1.59,BONE)
	m.block(2.3,1.94,-0.5,1.7,0.35,1.62,GLASS)
	m.block(2.3,2.23,-0.5,1.96,0.09,1.86,BONE)
	m.drum(1,2.44,-0.44,0.071,0.03,2.09,PAINT)
	m.block(1,2.93,-0.44,1.19,0.057,0.06,IRON)
	m.block(0.68,3.26,-0.44,0.62,0.31,0.031,RED)
	m.block(0.68,3.27,-0.44,0.64,0.091,0.038,BONE)
	# The roof remains in view from above, including life-raft canisters,
	# service hatches, a radio mast, companionway and roof rails.
	for j in 3:
		m.block(-.85+j*.63,1.57,-1.04,.53,.105,.49,IRON)
		for k in 6:
			m.block(-1.044+j*.63+k*.078,1.629,-1.04,.042,.026,.43,GRANITE)
	for side in [-1,1]:
		var z:float = -.44+side*1.19
		m.block(-.39,1.78,z,7.62,.024,.028,IRON)
		for i in 12:
			m.block(-4.19+i*.69,1.61,z,.021,.35,.022,IRON)
		m.beam(Vector3(-3.66,1.54,z),Vector3(1,3.16,-.44),.014,.014,IRON)
		m.beam(Vector3(1,3.16,-.44),Vector3(3.37,1.54,z),.017,.017,IRON)
		for i in 6:
			m.block(1.53+.31*i,1.96,-.5+.821*side,.031,.36,.046,BONE)
		for i in range(-4,4):
			if i in [-2,-1,0,1,2] and side==1: continue
			var at := Vector3(i,-.28,side*1.995)
			_lifering(m,at,.235,IRON)
			m.beam(at+Vector3(.09,0,0),Vector3(i+.21,.44,side*1.9),.021,.025,TIMBER)
		for x in [-3.55,2.81]:
			_lifering(m,Vector3(x,.58,z+.038*side),.19,Color("b35a31"))
	m.block(2.4,2.46,-.78,.055,.54,.071,IRON)
	m.block(2.4,2.75,-.78,.78,.066,.109,BONE)
	m.drum(2.4,2.89,-.78,.049,.046,.19,RED)
	for j in 3:
		m.block(-.47+j*.64,1.655,.122,.52,.24,.49,BONE)
		for s in [-1,1]: m.block(-.47+j*.64+s*.121,1.671,.122,.044,.27,.51,Color("635747"))
	for j in 8:
		m.block(1.26,.14+j*.18,.82,.37,.043,.04,GRANITE)
	for x in [1.063,1.46]:
		m.block(x,.94,.82,.04,1.75,.043,IRON)
	for i in 3:
		m.block(-4.32,.12+.07*i,.79,.71,.07,.65,TIMBER)
		m.block(-4.26,.397+i*.17,.87,.47,.13,.32,RED)
		m.block(-4.26,.466+i*.17,.87,.48,.039,.33,Color("5e3f31"))
	var ferry := m.finish(self,"Last ferry",_marine)
	ferry.position = Vector3(24.5,0,-3.68)
	_hulls.append(ferry)
	for i in 5:
		var at: Vector3 = [Vector3(4.46,0,-3.13),Vector3(9.68,0,-3.4),
			Vector3(34.13,0,21.4),Vector3(34.04,0,15.22),Vector3(15.12,0,-7.34)][i]
		m = Batch.new()
		var paint: Color = [RED,TEAL,Color("3c626d"),RED,OCHRE][i]
		_hull(m,-0.81,-0.29,1.52,1.93,0.5,0.76,paint)
		_hull(m,-0.29,-0.19,1.93,1.97,0.76,0.8,BONE)
		m.tile(-0.06,0,2.59,1.23,-0.17,TIMBER)
		for j in 3:
			m.block(-1.09+j*0.85,-0.121,0,0.27,0.085,1.21,STONE)
		m.block(-1.85,-0.05,0,0.42,0.35,0.36,IRON)
		if i%2 == 1:
			m.block(-0.43,0.32,0,1.13,0.92,1.04,BONE)
			m.block(-0.43,0.56,0,1.19,0.31,1.08,GLASS)
			m.block(-0.43,0.82,0,1.34,0.13,1.16,paint)
			m.drum(-0.54,1.33,0,0.033,0.018,1.14,IRON)
			m.block(-.54,1.62,0,.025,.027,1.68,IRON)
			for side in [-1,1]:
				m.beam(Vector3(-.54,1.61,side*.77),Vector3(1.01,.02,side*.68),.022,.024,TIMBER)
				m.beam(Vector3(-.54,1.61,side*.77),Vector3(-1.79,.02,side*.53),.017,.019,TIMBER)
				for k in 3:
					m.block(-.96+k*.51,.55,side*.547,.054,.34,.048,BONE)
				_lifering(m,Vector3(-.9,.21,side*.566),.155,RED)
		else:
			# Canvas covers and hanging floats on the idle fishing fleet.
			var cloth := _tone(Color("53615c"),.24)
			for s in [-1,1]:
				var v:float = .64*s
				var a := Vector3(-1.36,-.07,v)
				var b := Vector3(.36,.012,v)
				var c := Vector3(.51,.25,0.)
				var d := Vector3(-1.39,.168,0.)
				if s==1: m.face(a,d,c,b,cloth)
				else: m.face(a,b,c,d,cloth)
				for k in 4:
					var x := -1.32+k*.55
					m.beam(Vector3(x,-.11,v*1.14),Vector3(x,.21+k*.024,0),.019,.026,TIMBER)
					m.drum(x,-.247,s*.801,.088,.079,.21,Color("886044"),6)
		m.block(1.06,-.044,0,.37,.23,.48,TIMBER)
		m.block(1.06,.058,0,.39,.056,.51,GRANITE)
		m.beam(Vector3(1.62,-.19,0),Vector3(1.67,.44,.09),.022,.024,IRON)
		m.block(1.54,.36,.08,.24,.137,.027,paint)
		var boat := m.finish(self,"Fishing trawler",_marine)
		if district and at.z>0: at = Vector3(-33+i*6,0,-4)
		boat.position = at
		boat.rotation.y = [1.42,1.7,0.8,1.53,0.21][i]
		shadows.place(at.x+0.19,-0.59,at.z+0.11,boat.rotation.y)
		shadows.drum(0,0,0,2.11,2.11,0.001,Color(0.02,0.12,0.15,0.5),12,0.46)
		_hulls.append(boat)
	m = Batch.new()
	for i in 13:
		var x := _rng.randf_range(-10.0,48.0)
		var z := _rng.randf_range(-12,-7.0)
		if i>6 and not district:
			x = _rng.randf_range(38,45)
			z = _rng.randf_range(-6,36)
		m.drum(x,-0.51,z,0.22,0.175,0.31,RED)
		m.drum(x,-0.286,z,0.175,0.098,0.15,BONE)
		m.drum(x,-0.168,z,0.1,0.065,0.098,RED)
	_cargo = m.finish(self,"Channel markers",_mat)


func _lifering(m:Batch, p:Vector3, radius:float, rubber:Color) -> void:
	var last := p+Vector3(radius,0,0)
	for i in range(1,13):
		var a := i*PI/6.
		var next := p+Vector3(cos(a)*radius,sin(a)*radius,0)
		m.beam(last,next,radius*.28,radius*.31,BONE if i%3==0 and rubber!=IRON else rubber)
		last = next


func _hull(m: Batch, low:float, high:float, len_a:float, len_b:float, width_a:float,
		width_b:float, color:Color) -> void:
	var shape := [Vector2(-1,-0.69), Vector2(-0.87,-1), Vector2(0.58,-1),
		Vector2(0.88,-0.62),Vector2(1.05,0),Vector2(0.88,0.62),Vector2(0.58,1),
		Vector2(-0.87,1),Vector2(-1,0.69)]
	for i in shape.size():
		var a: Vector2 = shape[i-1]
		var b: Vector2 = shape[i]
		var c := Vector3(b.x*len_b,high,b.y*width_b)
		var d := Vector3(a.x*len_b,high,a.y*width_b)
		m.face(Vector3(a.x*len_a,low,a.y*width_a),Vector3(b.x*len_a,low,b.y*width_a),c,d,color)
		m.face(Vector3(0,high,0),d,c,c,color)


## A separate seed keeps the weathering independent of the arrangement
## of houses. Stains and markings sit below the gameplay overlays.
func _weathering(shadow: Batch) -> void:
	_rng.seed = 48731
	var m := Batch.new()
	var stones := Batch.new()
	# Shallow rainwater gathers in the depressions along the quay.
	for patch in [
			Vector3(14.99,0.43,20),Vector3(17.62,1.31,24.3),Vector3(21.6,1.32,27.65),
			Vector3(8.1,0.64,25.44),Vector3(9.9,1.57,28.31),Vector3(6.56,0.61,16.1),
			Vector3(12.8,0.84,21.86),Vector3(6.43,1.29,3.82),Vector3(14.24,0.79,7.11),
			Vector3(2.31,1.62,9.34),Vector3(13.04,0.76,0.86),Vector3(19.86,1.23,4.92),
			Vector3(24.22,0.92,6.91),Vector3(29.25,1.63,17.3),Vector3(20.31,0.98,17.4),
			Vector3(29.49,1.43,23.07),Vector3(22.47,1.01,13.2),Vector3(4.1,1.19,29.7),
			Vector3(26.19,0.68,30.19),Vector3(2.71,0.89,23.8),Vector3(15.24,0.64,13.31)]:
		shadow.place(patch.x,-0.006,patch.z,_rng.randf_range(-0.4,0.6))
		var radius: float = patch.y
		# Wet patches reflect the sky, fading out into darker damp stone.
		var depth := radius * _rng.randf_range(.17,.47)
		_wash(shadow,0,0,radius*1.56,depth*2.2,.57,0.,0.)
		var wet := Color(0.29,0.35,0.39,.32)
		var last := Vector3(radius,.001,0)
		for n in range(1,21):
			var a := TAU*n/20.
			var size := 1. if n==20 else _rng.randf_range(.43,1.17)
			var p := Vector3(cos(a)*radius*size,.001,sin(a)*depth*size)
			shadow.face(Vector3(0,.001,0),last,p,p,wet)
			last = p
		for i in 5:
			var x := _rng.randf_range(-0.71,0.71)*radius
			var z := _rng.randf_range(-.56,.56)*depth
			shadow.tile(x,z,_rng.randf_range(0.04,0.32)*radius,0.023,0.002,Color(.72,.76,.80,.19))
	# Scattered leaves, plaster and ration slips.
	for i in 59:
		var center := Vector2(_rng.randf_range(0.5,30.4),_rng.randf_range(0.4,30.8))
		if i%6==0:
			center = Vector2(_rng.randf_range(4.0,19.8),_rng.randf_range(25.3,29.7))
		for j in _rng.randi_range(3,8):
			var p := center + Vector2(_rng.randf_range(-0.7,0.7),_rng.randf_range(-0.22,0.24))
			var angle := _rng.randf_range(-2,2)
			stones.place(p.x,-0.004,p.y,angle)
			if j==0 and i%2==0:
				stones.tile(0,0,0.178,0.246,0.0,_tone(Color("e5dfc9"),0.12))
				stones.tile(0,-0.064,0.14,0.039,0.002,Color("686969"))
				stones.tile(0,0.016,0.14,0.019,0.002,Color("888577"))
			elif j%3==0:
				stones.block(0,0.008,0,_rng.randf_range(0.042,0.135),0.044,0.089,
					_tone(Color("665853"),0.3))
			else:
				stones.tile(0,0,_rng.randf_range(0.04,0.16),0.055,0,
					_tone(Color("845a32"),0.31))
	# Long sweeps of tire marks at the junction, scuffed dock paint.
	for pass_id in 5:
		var long_street := pass_id<3
		var offset: float = [-1.12,1.15,0.24,-0.82,0.91][pass_id]
		var bend := _rng.randf_range(-0.006,0.006)
		for side in [-1,1]:
			for segment in 25:
				if _rng.randf()<0.13:
					continue
				var d := 2.1+segment*1.15
				var shift: float = offset+0.44*side+bend*pow(maxf(d-21,0),2)
				var angle := bend*maxf(d-21,0)*2.0
				if long_street:
					shadow.place(16.5+shift,-0.008,d,angle)
				else:
					shadow.place(d,-0.008,26.5+shift,PI/2-angle)
				shadow.tile(0,0,0.17,1.136,0,Color(0.09,0.11,0.14,_rng.randf_range(0.09,0.21)))
	# Recessed tracks beneath the crane, drainage slots, painted safety stripes.
	for z in [7.94,11.0]:
		m.tile(24.5,z,9.55,0.19,-0.011,IRON)
		m.tile(24.5,z,9.51,0.066,-0.009,Color("978473"))
		for i in 22:
			m.tile(19.86+i*0.44,z,0.06,0.173,-0.01,Color("687073"))
	for p in [Vector2(25.58,19.9),Vector2(21.4,6.4),Vector2(28.55,3.6),
			Vector2(18,27),Vector2(14,3.2),Vector2(2,13.64)]:
		m.place(p.x,-0.013,p.y)
		m.tile(0,0,1.16,0.61,0,GRANITE)
		m.tile(0,0,1.06,0.51,0.003,IRON)
		for i in 11:
			m.tile(i*0.091-0.46,0,0.036,0.48,0.005,GRANITE)
	for zone in [Vector2(24.6,15.05),Vector2(24.6,22.81),Vector2(24.6,4.0)]:
		shadow.place(zone.x,-0.011,zone.y)
		shadow.tile(0,0,4.42,0.36,0,Color(0.09,0.13,0.15,0.45))
		for i in 14:
			shadow.place(zone.x+i*0.295-1.91,-0.01,zone.y,0.61)
			shadow.tile(0,0,0.16,0.38,0,Color(0.86,0.59,0.26,_rng.randf_range(0.53,0.91)))
	m.finish(self,"Industrial pavement",_paving).cast_shadow = 0
	stones.finish(self,"Windblown litter",_mat).cast_shadow = 0


func _storm_barriers(shadow: Batch) -> void:
	var m := Batch.new()
	# Emergency road closures beyond the board limit.
	for site in [Vector3(16.5,-0.012,33.31),Vector3(-2.46,-0.012,26.41)]:
		var yaw := PI/2+0.08 if site.x<0 else -0.13
		for group in [m,shadow,_lights]:
			group.origin = site
			group.axes = Basis(Vector3.UP,yaw)
		shadow.tile(0.34,0.34,3.95,0.65,0,Color(0.07,0.09,0.13,0.35))
		for j in [-1,1]:
			m.block(j*1.53,0.44,0,0.088,0.89,0.101,IRON)
			m.block(j*1.53,0.07,0,0.24,0.18,0.68,IRON)
			_lights.drum(j*1.53,1.01,0,0.126,0.102,0.205,Color("ffae3e"))
		m.block(0,0.46,0,3.78,0.17,0.14,TIMBER)
		m.block(0,0.74,0,3.78,0.22,0.14,BONE)
		for i in 9:
			var x := i*0.417-1.63
			m.beam(Vector3(x-0.09,0.64,0),Vector3(x+0.09,0.84,0),0.155,0.154,RED)
		for i in 7:
			var x := _rng.randf_range(-1.56,1.37)
			var z := _rng.randf_range(0.38,1.12)
			m.drum(x,0.12,z,0.196,0.131,0.33,_tone(GRANITE,0.42),5)
	# Ribbed fenders and mooring hoses hugging the water line.
	for i in range(3,31,4):
		m.place(31.62,-0.32,i)
		for j in 10:
			var c := Vector3(0,0.228*cos(j*PI/5),0.228*sin(j*PI/5))
			var d := Vector3(0,0.228*cos((j+1)*PI/5),0.228*sin((j+1)*PI/5))
			m.beam(c,d,0.14,0.178,IRON)
	for p in [Vector3(2,0,-0.62),Vector3(12,0,-0.62),Vector3(21.72,0,-0.62),
			Vector3(27.28,0,-0.62),Vector3(31.62,0,5),Vector3(31.62,0,12),Vector3(31.62,0,26)]:
		m.origin = p
		_lights.origin = p
		m.drum(0,0.13,0,0.123,0.092,0.78,IRON)
		m.drum(0,0.34,0,0.112,0.112,0.13,OCHRE)
		m.drum(0,0.6,0,0.179,0.179,0.13,IRON)
		_lights.drum(0,0.74,0,0.136,0.118,0.19,Color("ffd188"))
		m.drum(0,0.867,0,0.18,0.101,0.071,IRON)
		shadow.origin = p
		shadow.drum(0,-0.008,0,0.55,0.55,0.001,Color(0.96,0.64,0.29,0.15),12)
	m.finish(self,"Port closures",_mat)


func _water() -> void:
	_sea = ShaderMaterial.new()
	_sea.shader = preload("res://harbor/water.gdshader")
	# One seamless noise texture shared by all water pixels, mipmapped for zoom.
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 97
	noise.frequency = 0.076
	noise.fractal_octaves = 3
	var image := noise.get_seamless_image(128,128)
	image.generate_mipmaps()
	_sea.set_shader_parameter("swell",ImageTexture.create_from_image(image))
	_sea.set_shader_parameter("width",float(board_width))
	var m := Batch.new()
	m.tile(board_width*.5,board_width*.5,board_width+210,board_width+210,-0.61,Color.WHITE)
	m.finish(self,"Harbor water",_sea).cast_shadow = 0


## A soft wash at the edge of a flat decal. Ground triangles face upward.
## Base/outer alpha is interpolated from a dark core to a clear feather.
func _wash(s: Batch, x: float, z: float, wide: float, deep: float,
		alpha: float, seed_angle: float = 0.0, height := -0.007) -> void:
	var ink := Color(0.053,0.063,0.071,alpha)
	var old_origin := s.origin
	var old_axes := s.axes
	s.origin += s.axes * Vector3(x,height,z)
	s.axes *= Basis(Vector3.UP,seed_angle)
	var prev := Vector3(wide,0,0)
	for i in range(1,13):
		var a := TAU*i/12.
		var p := Vector3(cos(a)*wide,0,sin(a)*deep)
		s.face(Vector3.ZERO,prev,p,p,ink)
		var last := s.colors.size()
		s.colors[last-1] = Color(ink,0.)
		s.colors[last-2] = Color(ink,0.)
		s.colors[last-3] = Color(ink,0.)
		prev = p
	s.origin = old_origin
	s.axes = old_axes


## Irregular breaks in the limestone and cracked asphalt. All pieces are
## under two inches tall and do not suggest a new blocking cover cell.
func _scar(m: Batch, shadow: Batch, pos: Vector2, radius: float, chips: int) -> void:
	var twist := _rng.randf_range(-PI, PI)
	shadow.place(pos.x,0,pos.y,twist)
	_wash(shadow,0,0,radius*1.82,radius,.64)
	_wash(shadow,-radius*.15,-.1,radius*.77,radius*.52,.50)
	for i in chips:
		var p := Vector2(_rng.randfn(0.0,.53),_rng.randfn(0.0,.31))*radius
		var yaw := _rng.randf_range(0,TAU)
		var size := _rng.randf_range(.034,.134)
		var stone:Color = [GRANITE,STONE,IRON,RED,COBBLE][i%5]
		var at := pos+p.rotated(-twist)
		m.place(at.x,-.008,at.y,yaw)
		m.block(0,0,0,size,size*.32,size*.62,_tone(stone,.19))
		shadow.tile(p.x+.015,p.y+.015,size*1.27,size*.86,-.009,Color(.07,.064,.06,.46))
	# Branching seams radiate into adjacent ground.
	for i in 4:
		var angle := i*1.57+_rng.randf_range(-.32,.48)
		var last := Vector3(0,-.009,0)
		for j in 6:
			angle += _rng.randf_range(-.63,.63)
			var v := Vector3(cos(angle),0,sin(angle))*radius*.35
			var n := Vector3(-v.z,0,v.x).normalized()*.019
			var next := last+v
			shadow.face(last-n,last+n,next+n*.82,next-n*.82,Color(.08,.10,.10,.67-.07*j))
			last = next


func _aftermath(shadow: Batch) -> void:
	_rng.seed = 6871
	var m := Batch.new()
	var rubble := Batch.new()
	for site in [Vector3(4.42,.82,17.93),Vector3(2.05,.79,5.01),
			Vector3(8.9,.61,14.24),Vector3(13.8,1.01,11.8),Vector3(16.49,1.41,27.03),
			Vector3(13.48,.83,24.94),Vector3(6.12,1.28,22.31),Vector3(15.72,.64,16.08),
			Vector3(6.12,1.03,9.33),Vector3(24.14,1.11,20.72),Vector3(26.7,.87,8.63),
			Vector3(20.74,1.36,3.95),Vector3(19.72,.59,13.14),Vector3(23.74,.74,25.68)]:
		_scar(rubble,shadow,Vector2(site.x,site.z),site.y,roundi(site.y*21))
	# Rain-soaked market notices scattered in the gutter, broken pieces of
	# wooden tables and bruised fruit near the abandoned stalls.
	for c in [Vector2(3.6,21.7),Vector2(8.31,22.41),Vector2(5.73,18.44),
			Vector2(11.62,17.18),Vector2(12.78,23.23),Vector2(9.65,19.58)]:
		var a := _rng.randf_range(0,TAU)
		shadow.place(c.x,0,c.y,a)
		_wash(shadow,0,0,1.38,.72,.51)
		for i in 3:
			m.place(c.x+_rng.randf_range(-.29,.27),-.014,c.y+_rng.randf_range(-.33,.34),a+i*.34)
			m.block(0,.017,0,.07,.03,_rng.randf_range(.35,.91),_tone(TIMBER,.23))
		m.place(c.x,0,c.y,a)
		for i in 12:
			var x := _rng.randfn(0,.48)
			var z := _rng.randfn(0,.33)
			var radius := _rng.randf_range(.028,.054)
			var tint:Color = [Color("835239"),Color("9b6e36"),Color("656b40")][i%3]
			m.drum(x,.014,z,radius*.92,radius*.68,.039,tint,5)
			shadow.tile(x+.03,z+.02,radius*1.82,radius*1.62,-.009,Color(.07,.064,.06,.39))
	# Damp dark pavement around the foundations, with a lighter threshold.
	shadow.place()
	for rect in [Vector4(5.,6.,13.,6.),Vector4(5.,13.,13.,13.),Vector4(5.,6.,5.,13.),Vector4(13.,6.,13.,13.)]:
		var start := Vector2(rect.x,rect.y)
		var end := Vector2(rect.z,rect.w)
		for j in 16:
			var p := start.lerp(end,j/15.)
			_wash(shadow,p.x,p.y,.75,.72,.19)
	# Split luggage at the run to the ferry. The center path remains clear.
	for t in [Vector3(20.24,0,1.62),Vector3(29.67,0,1.83),Vector3(22.09,0,3.2),
			Vector3(11.06,0,15.39),Vector3(5.86,0,29.08),Vector3(1.06,0,23.91)]:
		var rot := _rng.randf_range(-PI,PI)
		m.place(t.x,0,t.z,rot)
		shadow.place(t.x,0,t.z,rot)
		_wash(shadow,.06,.13,.65,.38,.58)
		m.block(0,.057,0,.43,.114,.318,Color("543a2e"))
		m.block(0,.116,0,.386,.021,.279,Color("8d7754"))
		m.block(0,.013,-.31,.427,.038,.30,Color("60483c"))
		m.block(0,.033,-.31,.384,.011,.258,Color("393330"))
		for k in [-1,1]:
			m.block(.127*k,.091,.161,.029,.044,.012,OCHRE)
		for k in 3:
			m.tile(.045*k-.064,-.15+.052*k,.193,.154,.135+.004*k,_tone(BONE,.14))
	# Foot of the esplanade and edge of the sea wall collect damp patches.
	for i in range(0,33):
		shadow.place()
		_wash(shadow,i,-.18,.94,.62,.36)
		_wash(shadow,31.38,i,.82,1.15,.44)
		_wash(shadow,-.68,i,1.31,.92,.20)
		_wash(shadow,i,31.57,1.28,.72,.24)
	m.finish(self,"Last departures",_marine)
	rubble.finish(self,"Broken masonry",_mat).cast_shadow = 0

# The outside shell is part of the roof cutaway. A separate deck with
# low window sills keeps anyone fighting upstairs visible from all angles.
func _loft(o:Dictionary,id:int,shell:Batch,trim:Batch):
	var deck := Batch.new()
	var half := (Vector2(o.span)-Vector2.ONE)*.5
	var center := Vector2(o.p)+half
	deck.place(center.x,L.RISE,center.y)
	deck.block(0,-.093,0,o.span.x,.14,o.span.y,GRANITE)
	for x in o.span.x:
		for z in o.span.y:
			deck.tile(x-half.x,z-half.y,.984,.984,-.019,_tone(STONE if x%3 else GRANITE,.048))
	for side in 4:
		var width:float = o.span.y if side%2 else o.span.x
		var edge:float = -(half.x if side%2 else half.y)
		deck.place(center.x,L.RISE,center.y,side*PI*.5)
		shell.place(center.x,L.RISE,center.y,side*PI*.5)
		shell.block(0,.77,edge,width,1.78,.23,GRANITE)
		shell.block(0,.02,edge,width,.16,.32,IRON)
		shell.block(0,1.48,edge,width,.11,.28,TEAL)
		deck.block(0,.24,edge,width,.56,.3,GRANITE)
		deck.block(0,.54,edge,width,.07,.4,TEAL)
		for j in range(1,int(width)-1,2):
			var x := j-(width-1.)*.5
			shell.block(x,.87,edge-.13,1.2,.72,.075,GLASS)
			shell.block(x,.87,edge-.18,.046,.78,.052,PAINT)
			shell.block(x,.49,edge-.14,1.37,.075,.21,BONE)
			deck.block(x-.73,.44,edge,.11,.92,.25,IRON)
	for local in [Vector2i.ONE,o.span-Vector2i(2,2)]:
		var p:Vector2i = o.p+local
		var angle := PI if local==Vector2i.ONE else 0.
		trim.place(p.x,0,p.y,angle)
		deck.place(p.x,L.RISE,p.y,angle)
		deck.tile(0,0,.9,.92,.002,NAVY)
		for j in 6:
			var z := -.37+j*.148
			trim.block(0,.19-j*.032,z,.81,.38-j*.064,.148,GRANITE)
			trim.tile(0,z+.055,.81,.038,.384-j*.064,OCHRE)
			deck.tile(0,z,.73,.05,.009,PAINT)
		for sign_x in [-1,1]:
			trim.block(sign_x*.42,.23,0,.055,.48,.92,IRON)
			deck.tile(sign_x*.42,0,.06,.96,.01,OCHRE)
	trim.place()
	upper_decks[id] = deck.finish(self,"Upper floor",_limestone)
	upper_decks[id].hide()

func _generated(sim,shadows:Batch):
	var a:Dictionary = sim.layout
	var b:Dictionary = sim.board
	var n:int = sim.extent
	_rng.seed = a.seed
	if a.mission=="case" and a.exit_kind=="ferry": _ferry(shadows,a.exit.x-23.)
	var paving := Batch.new()
	var asphalt := Batch.new()
	var trim := Batch.new()
	var indoor:bool = a.setting=="indoor"
	if indoor:
		# A concrete apron and structural piers enclose the cutaway floor.
		# Keep all mesh outside the playable perimeter.
		var half := (n-1)*.5
		for side in 4:
			trim.place(half,0,half,side*PI*.5)
			trim.block(0,-.24,-n*.5-6,n+24,.33,12,NAVY)
			trim.block(0,.31,-n*.5-.22,n,.7,.39,GRANITE)
			trim.block(0,.68,-n*.5-.22,n,.065,.41,TEAL)
			for j in range(1,n,4):
				trim.block(j-half,.58,-n*.5-.24,.32,1.25,.39,IRON)
				trim.block(j-half,.86,-n*.5-.24,.33,.13,.41,OCHRE)
		trim.place()
	# One draw per surface. Deliberately leave gaps for the sea.
	for z in n:
		for x in n:
			var p := Vector2i(x,z)
			var surface:String = a.terrain.get(p,"paving")
			if surface=="water": continue
			if surface=="road" or surface=="parking":
				asphalt.tile(x,z,1,1,-.028,_tone(TAR,.049))
				for d in [Vector2i.UP,Vector2i.LEFT,Vector2i.DOWN,Vector2i.RIGHT]:
					if a.terrain.get(p+d)==surface: continue
					var edge:Vector2 = Vector2(p)+Vector2(d)*.433
					trim.tile(edge.x,edge.y,.043 if d.x else .98,.043 if d.y else .98,-.019,OCHRE if surface=="road" else BONE)
				if surface=="road":
					for d in [Vector2i.UP,Vector2i.LEFT]:
						var width:int = a.get("settings",{}).get("street",3)
						if a.terrain.get(p+d*(width/2+1))=="road" or a.terrain.get(p-d*(width/2))!="road": continue
						if a.terrain.get(p+d*(width/2))!="road" or (x if d.y else z)%3!=0: continue
						var c := Vector2(p)+Vector2(d)*(.5 if width%2==0 else 0.)
						trim.tile(c.x,c.y,1.16 if d.y else .056,1.16 if d.x else .056,-.015,PAINT)
			else:
				var inside:bool = indoor or p in b.covered
				paving.tile(x,z,.994,.994,-.029,_tone(STONE if inside else COBBLE,.068))
				if indoor and p not in b.rooms and (x%4==0 or z%4==0):
					trim.tile(x,z,.93 if z%4==0 else .027,.027 if z%4==0 else .93,-.023,IRON)
				if p in b.rooms and p in b.doors:
					var room:Dictionary = a.objects[b.rooms[p]]
					if L.edge(room,p)=="door":
						var along_x := L.wall_axis(room,p)=="x"
						for offset in [-.14,.14]:
							trim.tile(x if along_x else x+offset,z+offset if along_x else z,
								.99 if along_x else .055,.055 if along_x else .99,-.015,OCHRE)
				if not inside and not indoor and _rng.randf()<.013:
					shadows.place(x,0,z)
					shadows.drum(0,-.007,0,1.08,.37,.001,Color(.06,.11,.15,.22),11,.5)
	for id in a.objects:
		var o:Dictionary = a.objects[id]
		if o.kind=="block": _warehouse([o.p.x,o.p.y,o.span.x,o.span.y],shadows)
		if o.kind!="room": continue
		var center := Vector2(o.p)+(Vector2(o.span)-Vector2.ONE)*.5
		var roof := Batch.new()
		var tall:bool = o.get("storeys",1)==2
		if tall: _loft(o,id,roof,trim)
		roof.place(center.x,L.RISE if tall else 0.,center.y)
		roof.block(0,1.66,0,o.span.x,.13,o.span.y,NAVY)
		for i in o.span.x: roof.block(i-o.span.x*.5+.5,1.74,0,.032,.05,o.span.y,TEAL)
		roofs[id] = roof.finish(self,"Warehouse roof",_terracotta)
		_lights.place(center.x,0,center.y)
		_lights.tile(0,0,1.2,.09,-.013,PAINT)
	for p in sim.container_cells:
		for off in [0,4]:
			trim.tile(p.x+off,p.y+(-.46 if p.y==sim.bay_z else .46),.98,.074,-.014,OCHRE)
	for p in sim.exits:
		trim.tile(p.x,p.y,.94,.94,-.017,TEAL)
		for i in 3: trim.tile(p.x-.34+i*.34,p.y,.11,.72,-.012,PAINT)
	if a.mission=="case" and a.exit_kind!="ferry":
		# Track the boarding zone, without putting solids on playable tiles.
		var x:float = a.exit.x+1.5
		var z:float = a.exit.y-.46
		for side in [-1,1]:
			trim.block(x+side*1.93,.68,z,.105,1.36,.105,IRON)
			_lights.block(x+side*1.93,1.41,z,.135,.105,.135,OCHRE)
		if a.exit_kind=="van":
			trim.block(x,.4,z,3.32,.74,.52,TEAL)
			trim.block(x-.29,1.,z,2.74,.58,.5,STONE)
			for side in [-1,1]: trim.drum(x+side,.18,z+.26,.23,.23,.23,IRON)
		else:
			trim.block(x,1.45,z,4,.15,.2,IRON)
			for i in 6: trim.block(x-1.52+i*.61,1.45,z+.11,.28,.12,.03,OCHRE)
	for p in sim.targets if sim.mission=="relay" else []:
		trim.block(p.x,.32,p.y,.43,.68,.38,TEAL)
		trim.block(p.x,.83,p.y,.035,.86,.035,IRON)
		_lights.block(p.x,1.28,p.y,.063,.065,.063,OCHRE)
	_lights.place()
	_lights.tile(.0,.0,.02,.02,-.1,NAVY)
	shadows.place()
	for pair in [[paving,_paving,"Slabs"],[asphalt,_asphalt,"Roads"],[trim,_mat,"District markings"]]:
		if not pair[0].points.is_empty(): pair[0].finish(self,pair[2],pair[1]).cast_shadow = 0
