## Props are authored along local +X. Damage never depends on visual randomness.
extends RefCounted
const Form = preload("res://pieces/form.gd")
const METAL := Color("#47545b")
const IRON := Color("#242b2c")
const BRASS := Color("#b0834d")
const MARINE := Color("#455e5b")
const CREAM := Color("#c2b79f")
const PLASTER := Color("#b6ab99")
const STONE := Color("#78716a")
const WOOD := Color("#7c6049")
const DARK := Color("#463934")
const WINDOW := Color("#35444a")
const WHITE := Color("#cfcaba")
const SHADOW := Color(.044,.054,.071,.21)
const RUST := Color("#804635")
const LINEN := Color("#99866c")

var m := Form.new()
var shadow := Form.new()
var worn := false
var version := 0


func build(kind: String, axis: String, hp: int, max_hp: int, variant: int, corner: int) -> void:
	version = variant
	worn = hp < max_hp
	m.finish = kind
	if axis == "z":
		m.frame.basis = Basis(Vector3.UP, -PI*.5)
	if hp <= 0 and kind in ["wall","car","stall","window","crate","fence","drum"]:
		_rubble(kind)
		return
	match kind:
		"wall", "window": _masonry(kind=="window",corner)
		"crate": _crate()
		"fence": _fence()
		"stall": _stall()
		"car": _car()
		"drum":
			_shade(.61,.61,.8)
			m.wheel(Vector3(0,.39,0),.297,.77,Color("be452a"),Basis.IDENTITY,16)
			for y in [.04,.23,.57,.76]:
				m.wheel(Vector3(0,y,0),.31,.036,IRON,Basis.IDENTITY,16)
			m.wheel(Vector3(0,.41,0),.304,.125,Color("ffd077"),Basis.IDENTITY,16)
		"aid":
			m.box(Vector3(0,1,0),Vector3(.56,.53,.42),Color("eee2ce"))
			for side in [-1,1]:
				var center := Vector3(0,1,.222*side)
				m.box(center,Vector3(.12,.4,.023),Color("c23329"))
				m.box(center,Vector3(.4,.12,.023),Color("c23329"))
		"table":
			m.box(Vector3(0,.49,0),Vector3(.89,.075,.66),WOOD)
			for x in [-.34,.34]:
				for z in [-.22,.22]: m.box(Vector3(x,.23,z),Vector3(.045,.48,.045),IRON)
			m.box(Vector3(-.24,.54,.16),Vector3(.26,.018,.19),CREAM)
		"case": _case()
		"crane": _control()
		"container": _container()
		"gantry": _gantry()


func _shade(width: float, depth: float, height: float, offset := Vector3.ZERO) -> void:
	# Two gradients in the same mesh. Tight contact at the ground and a
	# broader wash angled with the light, even after a prop rotates.
	var center := m.frame * offset
	var half := Vector2(width,depth)*.5
	var drift := Vector3(.24,0,.24)*height
	_soft_patch(center+Vector3.UP*.004+drift,half,drift,.138+.105*height,SHADOW.a)
	_soft_patch(center+Vector3.UP*.006,half,Vector3.ZERO,.14,.42)


func _soft_patch(center:Vector3, half:Vector2, drift:Vector3, blur:float, opacity:float) -> void:
	const SIDES := 16
	var base := shadow.positions.size()
	shadow._vertex(center,Vector3.UP,Color(SHADOW,opacity))
	for ring in 3:
		var alpha:float = [.94,.48,0.][ring]
		var radius := half*float([.66,1.,1.][ring])+Vector2.ONE*float([.0,.0,blur][ring])
		for i in SIDES:
			var angle := TAU*i/SIDES
			var axis := Vector2(cos(angle),sin(angle))
			var rounded := axis.sign()*Vector2(pow(absf(axis.x),.62),pow(absf(axis.y),.62))
			var spoke := m.frame.basis * Vector3(rounded.x*radius.x,0,rounded.y*radius.y)
			var direction := m.frame.basis * Vector3(axis.x,0,axis.y)
			var p := center+spoke+drift*direction.dot(Vector3(.7071,0,.7071))
			shadow._vertex(p,Vector3.UP,Color(SHADOW,opacity*alpha))
			var a := base+1+ring*SIDES+i
			var b := base+1+ring*SIDES+(i+1)%SIDES
			if ring==0:
				shadow.indices.append_array(PackedInt32Array([base,a,b]))
			else:
				shadow.indices.append_array(PackedInt32Array([a-SIDES,a,b,b,b-SIDES,a-SIDES]))


func _masonry(window: bool, corner: int) -> void:
	var stucco := PLASTER.darkened(.16 if worn else .012*version)
	m.box(Vector3(0,.142,0),Vector3(1,.29,.277),STONE)
	m.box(Vector3(0,.291,0),Vector3(1,.054,.31),CREAM.darkened(.13))
	m.box(Vector3(0,1.55,0),Vector3(1,.14,.28),Color("#c1b597"))
	m.box(Vector3(0,1.474,0),Vector3(1,.05,.263),STONE)
	for s:float in [-1.,1.]:
		# Rain runs down the coping in unequal streaks.
		for i in 5:
			var x := sin(i*5.357+version*4.59)*.391
			var y := 1.428-.104*(1.+sin(i*3.77+version))
			var outer := s*.123
			m.tri(Vector3(x-.012*s,1.46,outer),Vector3(x+.033*s,1.46,outer),
				Vector3(x-.009,y,outer),stucco.darkened(.11))
		for i in 4:
			m.box(Vector3(-.374+i*.25,.128,.139*s),Vector3(.008,.253,.006),STONE.darkened(.35))
		m.box(Vector3(0,.164,.14*s),Vector3(1,.01,.005),STONE.darkened(.36))
		if window: continue
		if version in [0,4] or worn:
			# Old exposed brickwork where uneven layers of plaster have fallen.
			var bias := .104 if version==4 else -.104
			for k in range(4 if not worn else 7):
				var length := 3 if k<=1 else 2
				for row in length:
					var po := Vector3(bias+.165*(row-1)+.086*(k%2),.351+.071*k,.127*s)
					m.box(po,Vector3(.153,.063,.012),RUST.lightened(.172+.053*sin(row+k)),Basis(Vector3.BACK,.064*sin(row*k)))
	if corner:
		m.box(Vector3(0,.8,corner*.274),Vector3(.24,1.6,.453),stucco)
		m.box(Vector3(0,1.55,corner*.274),Vector3(.28,.14,.452),CREAM)
		for i in 6:
			m.box(Vector3(0,.125+i*.25,0),Vector3(.334,.235,.336),STONE.lightened(.38))
	elif version == 0:
		m.box(Vector3(.368,.89,0),Vector3(.123,1.16,.262),CREAM.darkened(.09))
	if window:
		m.box(Vector3(0,.46,0),Vector3(1,.3,.24),stucco)
		m.box(Vector3(0,1.406,0),Vector3(1,.158,.24),stucco)
		m.box(Vector3(0,.613,0),Vector3(.992,.084,.335),CREAM)
		m.box(Vector3(0,1.311,0),Vector3(.786,.069,.288),CREAM)
		for sign_x in [-1.,1.]:
			m.box(Vector3(sign_x*.404,.958,0),Vector3(.192,.749,.24),stucco)
			m.box(Vector3(sign_x*.291,.966,0),Vector3(.047,.689,.162),MARINE)
			for sign_z in [-1.,1.]:
				m.box(Vector3(sign_x*.416,.963,.146*sign_z),Vector3(.153,.595,.051),MARINE)
				for k in 5:
					if k==version and sign_x<0: continue
					m.box(Vector3(sign_x*.416,.744+k*.107,.177*sign_z),Vector3(.134,.041,.029),MARINE.lightened(.12))
		m.box(Vector3(0,.97,0),Vector3(.032,.689,.092),MARINE)
		m.box(Vector3(0,1.092,0),Vector3(.638,.032,.095),MARINE)
		# Warped slats, weather stains below the shutters.
		if version%2==0:
			for s in [-1.,1.]:
				m.bar(Vector3(-.354,.695,s*.181),Vector3(.355,.84,s*.181),.077,.029,WOOD)
		for j in range(3):
			m.box(Vector3(-.378+j*.03,.495+.013*j,0),Vector3(.026,.174-.031*j,.249),stucco.darkened(.132))
	else:
		m.box(Vector3(0,.888,0),Vector3(1,1.167,.242),stucco)
		for s in [-1.,1.]:
			if worn:
				var p := Vector3(-.25,1.49,s*.123)
				for xy in [Vector2(-.07,1.21),Vector2(-.17,1.06),Vector2(.199,.692),Vector2(.117,.588),Vector2(.308,.318)]:
					var end := Vector3(xy.x,xy.y,s*.123)
					m.bar(p,end,.029,.01,DARK)
					p = end
				for k in range(5):
					m.box(Vector3(.43-(k%2)*.071,.39+k*.11,s*.126),
						Vector3(.14+(k%2)*.146,.083,.016),WOOD)
				m.bar(Vector3(-.17,1.06,s*.124),Vector3(.05,1.15,s*.124),.014,.012,STONE)
				m.bar(Vector3(.05,1.15,s*.124),Vector3(.22,1.06,s*.124),.014,.012,STONE)
			elif version in [1,3]:
				for j in 3:
					m.box(Vector3(-.29+.095*j,.4+(j%2)*.086,s*.124),Vector3(.131,.069,.007),STONE.lightened(.31))
			elif version == 2:
				m.box(Vector3(.06,1.07,.126*s),Vector3(.338,.208,.023),MARINE)
				m.box(Vector3(.06,1.07,.139*s),Vector3(.316,.185,.01),CREAM)
				for j in 3:
					m.box(Vector3(.06,1.025+j*.049,.148*s),Vector3(.244-j*.04,.018,.013),MARINE)
	_shade(1,.25,1.62)


func _crate() -> void:
	if version == 0 or version == 3:
		_freight(version==0)
		return
	if version==2:
		_drums()
		return
	if version==4:
		_sacks()
		return
	var plank := Color("#89735c")
	var trim := plank.lightened(.122)
	var high := .563 if worn else .737
	m.box(Vector3(0,high*.5,0),Vector3(.737,high,.737),DARK)
	for k in range(4):
		for s in [-1.,1.]:
			var tint := plank.darkened(.032*((k+version)%3))
			m.box(Vector3(s*.369,high*.25*(k+.5),0),Vector3(.038,high*.25-.015,.69),tint)
			m.box(Vector3(0,high*.25*(k+.5),s*.369),Vector3(.691,high*.25-.015,.038),tint)
		if not worn or k in [0,3]:
			m.box(Vector3(-.281+k*.187,high,0),Vector3(.177,.044,.74),plank.lightened(.035*k))
	for s in [-1.,1.]:
		for sy in [-1.,1.]:
			m.box(Vector3(s*.38,high*.49,sy*.38),Vector3(.075,high+.03,.075),trim)
			m.box(Vector3(0,high*.49+sy*(high*.5-.04),s*.388),Vector3(.823,.088,.059),trim)
			m.box(Vector3(s*.388,high*.49+sy*(high*.5-.04),0),Vector3(.059,.088,.823),trim)
		if not worn:
			m.bar(Vector3(s*.398,.094,-.327),Vector3(s*.398,high-.094,.327),.057,.036,trim)
			m.bar(Vector3(-.327,.094,s*.398),Vector3(.327,high-.094,s*.398),.057,.035,trim)
		else:
			m.bar(Vector3(-.316,.087,s*.397),Vector3(.037,.338,s*.397),.086,.059,trim)
		m.box(Vector3(0,.48*high,s*.422),Vector3(.194,.128,.024),CREAM,Basis(Vector3.BACK,.084))
		m.box(Vector3(0,.48*high,s*.437),Vector3(.124,.029,.014),DARK,Basis(Vector3.BACK,.084))
		m.box(Vector3(s*.237,high+.025,.182),Vector3(.037,.007,.221),plank.darkened(.234))
		m.box(Vector3(s*.207,high+.025,.16),Vector3(.015,.006,.121),plank.darkened(.161))
	if not worn:
		for x in [-.247,.247]:
			m.box(Vector3(x,high+.028,0),Vector3(.031,.017,.787),METAL)
	else:
		m.box(Vector3(.104,high+.04,.03),Vector3(.135,.042,.697),trim,Basis.from_euler(Vector3(.176,.441,.108)))
	_shade(.831,.83,high)


func _drums() -> void:
	# Corroded steel drums and a loosely tied bundle on a timber pallet.
	for x in [-.348,.348]:
		m.box(Vector3(x,.032,0),Vector3(.085,.063,.816),DARK)
	for i in 5:
		m.box(Vector3(.014*sin(i),.072,.168*(i-2)),Vector3(.868,.027,.15),WOOD.lightened(.036*i))
	for i in range(2 if worn else 3):
		var x := .217 if i==1 else -.202
		var z := .197 if i==2 else -.216
		var tint:Color = [RUST,METAL,Color("#586357")][i]
		var h := .555 if not worn else .347
		var center := Vector3(x,.09,z)
		m.wheel(center+Vector3.UP*h*.5,.194,h,tint,Basis.IDENTITY,14)
		for t in [.027,.37,.68,.976]:
			m.wheel(center+Vector3.UP*h*t,.205,.023,tint.darkened(.206),Basis.IDENTITY,14)
		m.disc(center+Vector3.UP*(h+.012),Vector2(.181,.181),tint.lightened(.09),Basis.IDENTITY,14)
		m.wheel(center+Vector3(-.065,h+.02,.091),.024,.023,IRON,Basis.IDENTITY,7)
		m.box(center+Vector3(.003,h*.51,.195),Vector3(.107,.082,.009),CREAM.darkened(.22))
		for j in range(3):
			var u := (j*.213+i)*1.8
			m.bar(center+Vector3(cos(u)*.194,h*.68,sin(u)*.194),
				center+Vector3(cos(u)*.194,h*(.42-.06*j),sin(u)*.194),.016,.012,RUST.darkened(.28))
	var old := m.frame
	m.frame *= Transform3D(Basis(Vector3.UP,1.57),Vector3(.213,.067,.204))
	_satchel(Color("#857053"))
	m.frame=old
	_shade(.861,.829,.51)


func _sacks() -> void:
	# Uneven canvas sacks on a half-height produce crate.
	var h := .195 if worn else .395
	m.box(Vector3(0,h*.49,0),Vector3(.783,h*.966,.696),DARK)
	for side in [-1.,1.]:
		for i in range(3):
			var y := h*(i+.5)/3.
			var board := WOOD.lightened(i*.044)
			m.box(Vector3(.014*sin(i),y,.357*side),Vector3(.804,h/3.-.01,.028),board)
			m.box(Vector3(.393*side,y,0),Vector3(.029,h/3.-.01,.731),board.darkened(.104))
		for x in [-.364,.364]:
			m.box(Vector3(x,h*.51,side*.36),Vector3(.061,h+.023,.051),METAL)
	for i in range(2 if worn else 3):
		var old := m.frame
		var pos := Vector3(.016,h-.019,.178*(1.-2*i))
		if i==2: pos=Vector3(-.02,h+.152,.037)
		m.frame *= Transform3D(Basis.from_euler(Vector3(.01,.077*sin(i)+(.374 if i==2 else 0.),-.056*i)),pos)
		var c:Color = [LINEN,Color("#706652"),Color("#837b63")][i]
		m.loft([[.012,.541,.286],[.062,.731,.357],[.109,.774,.373],[.185,.634,.314],[.209,.443,.243]],c,.297,.91)
		for s in [-1.,1.]:
			m.bar(Vector3(-.244,.101,s*.185),Vector3(.262,.101,s*.185),.012,.012,c.lightened(.13))
			m.bar(Vector3(.34*s,.13,.011),Vector3(.416*s,.168,-.017),.077,.124,c.darkened(.119))
		m.frame=old
	_shade(.803,.764,h+.244)


func _freight(canvas: bool) -> void:
	var h := .468 if worn else .665
	var tarp := Color("#65684d") if not worn else Color("#4c4c3c")
	if canvas:
		for x in [-.279,0.,.279]:
			m.box(Vector3(x,.045,0),Vector3(.156,.094,.756),WOOD)
		m.loft([[.074,.797,.741],[.132,.866,.803],[h-.127,.818,.796],
			[h-.025,.724,.694],[h,.48,.436]],tarp,.21,.79)
		for s in [-1.,1.]:
			for i in 3:
				m.bar(Vector3(.251*s,.193,s*.405),Vector3((.08+i*.052)*s,h-.063,.368*s),.03,.016,tarp.darkened(.18))
			m.box(Vector3(s*.208,h*.5,0),Vector3(.057,h-.022,.829),DARK)
			m.box(Vector3(s*.208,h-.015,0),Vector3(.064,.044,.768),DARK)
			m.box(Vector3(s*.208,h*.61,.425),Vector3(.074,.084,.025),BRASS.darkened(.261))
		m.box(Vector3(.026,h+.002,-.033),Vector3(.209,.012,.149),CREAM,Basis(Vector3.UP,.236))
	else:
		var iron := Color("#49585b") if not worn else METAL
		m.loft([[.024,.799,.721],[.111,.852,.792],[h-.064,.844,.796]],
			iron,.094,.69)
		m.box(Vector3(0,h-.103,0),Vector3(.869,.038,.812),IRON)
		m.box(Vector3(0,h-.045,0),Vector3(.883,.088,.831),iron.lightened(.124),
			Basis(Vector3.BACK,.155 if worn else 0.))
		for s in [-1.,1.]:
			m.box(Vector3(s*.365,h*.45,0),Vector3(.08,h*.9,.812),METAL)
			m.box(Vector3(s*.203,h-.103,.426*s),Vector3(.074,.149,.044),BRASS.darkened(.16))
			m.box(Vector3(0,h*.46,.399*s),Vector3(.204,.072,.024),IRON)
		if not worn:
			for i in 5:
				m.box(Vector3(-.244+i*.122,h,0),Vector3(.031,.022,.724),iron.lightened(.175))
			m.box(Vector3(.216,h+.015,-.13),Vector3(.22,.01,.184),CREAM.darkened(.23),Basis(Vector3.UP,.141))
			for i in 3:
				m.box(Vector3(.213,h+.022,-.166+.044*i),Vector3(.094+i*.021,.004,.014),METAL,Basis(Vector3.UP,.141))
	_shade(.849,.832,h)


func _fence() -> void:
	var rail := Color("#50615b") if version%2 == 0 else Color("#4e595c")
	for x in [-.459,.459]:
		m.box(Vector3(x,.409,0),Vector3(.057,.819,.077),METAL)
		m.box(Vector3(x,.816,0),Vector3(.072,.04,.091),rail.lightened(.218))
		m.box(Vector3(x,.057,0),Vector3(.096,.116,.111),METAL)
		m.box(Vector3(x,.014,0),Vector3(.123,.031,.16),RUST.darkened(.24))
	for x in [-.319,-.159,0.,.159,.319]:
		var bent:bool = version==2 and x==0. or version==4 and x==-.159
		if bent:
			m.bar(Vector3(x,.138,0),Vector3(x+.095,.48,.13),.028,.036,RUST)
			continue
		m.box(Vector3(x,.398,0),Vector3(.027,.586,.03),rail)
		m.box(Vector3(x,.13,0),Vector3(.046,.075,.042),RUST.darkened(.21))
	for y in [.141,.639,.74]:
		m.box(Vector3(0,y,0),Vector3(1,.036,.058),rail)
	if version==1 or version==3:
		m.box(Vector3(-.066,.443,.037),Vector3(.367,.219,.02),CREAM.darkened(.24),Basis(Vector3.BACK,-.083))
		for i in 3:
			m.box(Vector3(-.061,.386+i*.054,.051),Vector3(.244-i*.037,.019,.009),RUST.darkened(.26),Basis(Vector3.BACK,-.083))
	_shade(.968,.131,.194)


func _stall() -> void:
	# Five carts with furled, sagging or torn canopies. Shelves have been
	# stripped, leaving a few faded signs, papers and abandoned belongings.
	var canvas: Color = [Color("#7c7960"),Color("#586e6c"),Color("#73604c"),
		Color("#884f3d"),Color("#907f64")][version]
	var lumber:Color = [WOOD, MARINE, DARK, WOOD.darkened(.09), Color("#6b665a")][version]
	var counter := .48 if worn else .568
	var height:float = [1.34,1.30,1.22,1.29,1.18][version]
	m.box(Vector3(0,.247,0),Vector3(.835,.35,.642),lumber.darkened(.31))
	for s:float in [-1.,1.]:
		for k in 4:
			var y := .093+(counter-.099)*(k+.5)*.25
			if worn and k==3: continue
			m.box(Vector3(.008*k,y,.331*s),Vector3(.831,(counter-.104)*.25-.008,.041),
				lumber.lightened((k+version)%3*.036),Basis(Vector3.BACK,.018*sin(version+k)))
		for x:float in [-.399,.399]:
			var top := height-.09*s
			if worn: top = .61+.18*sin(x*4+s)
			if version==4 and s>0: top = .69+x*.14
			if version==2 and x<0: top = .77+s*.092
			m.bar(Vector3(x,.035,s*.312),Vector3(x+.015*s,top,s*.321),.032,.036,DARK)
			m.box(Vector3(x,.221,s*.319),Vector3(.062,.447,.057),lumber.lightened(.05))
			m.box(Vector3(x,top-.063,s*.322),Vector3(.052,.049,.048),LINEN)
		m.box(Vector3(s*.395,counter-.052,0),Vector3(.065,.089,.768),DARK)
		for k in 3:
			m.box(Vector3(s*.426,.157+.11*k,0),Vector3(.029,.099,.66),lumber.lightened(k*.035))
	for i in 5:
		if i==0 and worn: continue
		m.box(Vector3(.003*i,counter-.024,(i-2)*.153),Vector3(.924,.048,.146),
			WOOD.lightened((i+version)%4*.064),Basis(Vector3.UP,.016*sin(i)))
	for s:float in [-1.,1.]:
		var old := m.frame
		m.frame *= Transform3D(Basis(Vector3.UP,s*(.032*version+.015)),Vector3(.214*s,counter,.062*s))
		m.box(Vector3(0,.015,0),Vector3(.39,.027,.47),DARK)
		for j in [-1.,1.]:
			m.box(Vector3(j*.19,.068,0),Vector3(.018,.113,.468),WOOD)
			for k in 2:
				m.box(Vector3(0,.045+k*.057,.23*j),Vector3(.39,.043,.021),WOOD.lightened(.11))
		if not worn and version in [2,4]:
			_satchel(Color("#8b7f61") if s<0 else Color("#72624d"))
		else:
			m.box(Vector3(.004,.037,.023),Vector3(.235,.008,.179),CREAM,Basis(Vector3.UP,.34*s))
		m.frame = old
	if not worn:
		for x in [-.399,.399]:
			if version==2 and x<0: continue
			m.bar(Vector3(x,height+.06,-.394),Vector3(x,height-.117 if version!=4 else .718,.40),
				.034,.031,lumber)
		m.bar(Vector3(-.425,height+.061,-.316),Vector3(.426,height+.061,-.316),.035,.03,METAL)
		if version==2:
			m.bar(Vector3(-.393,.847,-.319),Vector3(.377,height-.084,.331),.033,.028,WOOD)
			m.bar(Vector3(-.402,.76,.322),Vector3(.335,.61,.336),.022,.017,IRON)
		else:
			_awning(height,canvas)
	else:
		m.bar(Vector3(-.419,.712,-.318),Vector3(.409,.636,.298),.043,.051,WOOD)
		_awning(.726,canvas.darkened(.14))
	if version in [1,2,3]:
		var tilt := Basis(Vector3.BACK,.04 if version==1 else -.11)
		m.box(Vector3(-.132,.38,.362),Vector3(.366,.143,.019),canvas,tilt)
		m.box(Vector3(-.148,.397,.375),Vector3(.262,.018,.006),CREAM,tilt)
		m.box(Vector3(-.184,.354,.375),Vector3(.162,.012,.006),LINEN,tilt)
	if version==2:
		for s in [-1.,1.]:
			m.wheel(Vector3(.206,.186,s*.362),.179,.047,IRON,Basis(Vector3.RIGHT,PI*.5),14)
			m.disc(Vector3(.206,.186,s*.39),Vector2(.131,.131),lumber,Basis(Vector3.RIGHT,PI*.5*s))
			m.wheel(Vector3(.206,.186,s*.379),.041,.047,METAL,Basis(Vector3.RIGHT,PI*.5),8)
	_shade(.85,.688,.62 if worn or version in [2,4] else 1.14)


func _satchel(bag:Color) -> void:
	m.loft([[.032,.31,.388],[.109,.37,.44],[.223,.335,.386],[.262,.258,.301]],bag,.32)
	for j in [-.086,.086]:
		m.box(Vector3(j,.17,0),Vector3(.027,.16,.429),DARK)
		m.box(Vector3(j,.257,0),Vector3(.024,.024,.329),DARK)
	m.bar(Vector3(-.072,.28,0),Vector3(.072,.29,0),.033,.043,LINEN)


func _cloth_point(i:int,j:int,h:float) -> Vector3:
	var u := i/10.
	var v := j/5.
	var wave := .014*sin(i*2.37+.9*j+version)
	var y := h+.099-v*.226-.078*sin(PI*u)*sin(PI*v)+wave
	var z := -.439+v*.857
	var x := (u-.5)*.97
	if version==4 or worn:
		y -= v*(.11 if worn else .44)+.115*u*v
		z -= .144*u*v
	elif version==3:
		y -= .24*(1.-u)*v*v+.043*v
	elif version==1:
		z -= .33*u*u*v
		y -= .17*u*u*v
	if j==5:
		y -= .081+sin(i*3.32+version)*.033
		z -= .073
	return Vector3(x,y,z)


func _awning(h:float,canvas:Color) -> void:
	for i in 10:
		for j in 5:
			if version==4 and j>1 and i<5: continue
			if version==3 and i in [2,3] and j>1: continue
			if version==1 and i>6 and j>2: continue
			if (i+j*3+version)%6==0 and j==4: continue
			var a := _cloth_point(i,j,h)
			var b := _cloth_point(i+1,j,h)
			var c := _cloth_point(i+1,j+1,h)
			var d := _cloth_point(i,j+1,h)
			var tint := canvas.lightened(.032*(i%3))
			if i in [0,9]: tint = tint.darkened(.128)
			if j==2 and i==4+version:
				m.tri(a,b,d,tint)
				m.tri(d,b,a,tint.darkened(.28))
				continue
			m.quad(a,b,c,d,tint,.945)
			m.quad(d,c,b,a,tint.darkened(.25))
			if j==0 or j==4: m.bar(a,b,.011,.009,canvas.lightened(.22))


func _car() -> void:
	# Compact saloon, delivery wagon, and a burnt-out shell. A continuous
	# crown ties the sloped glazing and bonnet to the painted body panels.
	var body: Color = [Color("#636d62"),Color("#afa99b"),Color("#764332"),Color("#465563"),Color("#69625a")][version]
	if worn: body = body.darkened(.36)
	var scorched := version==4 or worn
	var estate := version in [0,1]
	var glass := WINDOW.lightened(.122) if not scorched else IRON
	var top := .842 if estate else .788
	var tail := 1.364 if estate else 1.268
	var roof := 1.224 if estate else .985
	# Lower sill, panels, beveled waist and trim.
	m.loft([[.121,1.939,.824,0,.51],[.189,2.024,.906,0,.5],
		[.303,2.061,.937,0,.496],[.414,2.032,.942,0,.5],
		[.475,1.944,.895,0,.51],[.497,1.733,.831,0,.53]],body,.113,.825)
	m.loft([[.452,tail+.198,.868,0,(tail-.198)*.5],[.517,tail+.116,.86,0,(tail-.116)*.5],
		[top-.042,roof-.089,.732,0,(roof+.089)*.5],[top,roof-.172,.69,0,(roof+.157)*.5]],glass,.111,.735)
	m.loft([[top-.021,roof-.12,.728,0,(roof+.123)*.5],[top+.012,roof-.166,.681,0,(roof+.165)*.5],
		[top+.029,roof-.271,.567,0,(roof+.164)*.5]],body,.122,.959)
	for s:float in [-1.,1.]:
		# Road grime at wheel arches and dark boots under faded chrome hubs.
		for x:float in [-.129,1.118]:
			var axis := Basis(Vector3.RIGHT,PI*.5*s)
			var hub := Vector3(x,.177,s*.476)
			m.disc(hub,Vector2(.224,.219),IRON,axis,16)
			m.wheel(hub-Vector3(0,0,.073*s),.187,.184,Color("#262726"),axis,16)
			m.disc(hub+Vector3(0,0,.024*s),Vector2(.125,.125),METAL.lightened(.36),axis,12)
			m.disc(hub+Vector3(0,0,.026*s),Vector2(.096,.096),IRON,axis,12)
			m.disc(hub+Vector3(0,0,.028*s),Vector2(.051,.051),METAL.lightened(.21),axis,8)
			for i in 7:
				var ang := i*TAU/7
				m.bar(hub+Vector3(0,0,.029*s),hub+Vector3(sin(ang)*.1,cos(ang)*.1,.03*s),
					.019,.013,METAL.lightened(.24))
		# Windshield frames, mirror, window sills and belt line.
		m.bar(Vector3(-.145,.488,s*.369),Vector3(.161,top,s*.324),.047,.062,body)
		m.bar(Vector3(tail-.034,.486,s*.364),Vector3(roof-.032,top,s*.31),.097,.092,body)
		m.bar(Vector3(.56,.461,s*.432),Vector3(.557,top,s*.352),.056,.038,body)
		m.bar(Vector3(-.086,.494,s*.432),Vector3(tail-.086,.497,s*.432),.017,.019,body.lightened(.38))
		m.bar(Vector3(.14,top-.02,s*.351),Vector3(roof-.089,top-.02,s*.351),.018,.016,body.lightened(.26))
		m.box(Vector3(.086,.536,s*.46),Vector3(.11,.052,.112),body,Basis(Vector3.UP,.38*s))
		m.box(Vector3(.5,.268,s*.468),Vector3(.83,.031,.022),METAL)
		m.box(Vector3(.54,.364,s*.474),Vector3(.012,.207,.006),IRON)
		for handle in [.4,.844]:
			m.box(Vector3(handle,.417,s*.473),Vector3(.098,.018,.013),body.lightened(.38))
		# Recessed headlamps and rear lenses.
		m.box(Vector3(-.513,.364,s*.281),Vector3(.036,.099,.212),IRON)
		m.box(Vector3(-.534,.362,s*.281),Vector3(.015,.066,.191),CREAM.darkened(.2 if scorched else .06))
		m.box(Vector3(1.509,.367,s*.281),Vector3(.029,.127,.204),Color("#73352c"))
		m.box(Vector3(1.527,.391,s*.301),Vector3(.01,.034,.108),BRASS)
		m.box(Vector3(.5+s*1.012,.227,0),Vector3(.073,.083,.839),METAL)
		m.box(Vector3(.5+s*1.054,.223,0),Vector3(.012,.066,.217),CREAM.darkened(.178))
		for k in 3:
			var tint := RUST if k%2 else body.darkened(.31)
			m.box(Vector3(.718+.067*k,.294+k*.017,s*.475),Vector3(.111,.015,.006),tint,Basis(Vector3.BACK,.141))
		if scorched:
			m.bar(Vector3(.203,.516,s*.437),Vector3(.37,.647,s*.411),.012,.012,CREAM)
			m.bar(Vector3(.37,.647,s*.411),Vector3(.302,.742,s*.389),.01,.01,CREAM)
		if estate:
			m.bar(Vector3(1.,.493,s*.437),Vector3(.959,top,s*.358),.038,.036,body)
			m.box(Vector3(.666,top+.05,s*.251),Vector3(.917,.032,.034),IRON)
			for sx in [.254,1.09]:
				m.box(Vector3(sx,top+.032,s*.251),Vector3(.066,.055,.034),IRON)
	# Wiper marks and broken pane highlights.
	for z in [-.168,.149]:
		m.bar(Vector3(-.123,.52,z-.125),Vector3(-.062,.592,z+.141),.014,.012,IRON)
	m.box(Vector3(-.527,.353,0),Vector3(.017,.127,.329),IRON)
	for y in [.312,.343,.374,.405]:
		m.box(Vector3(-.538,y,0),Vector3(.012,.009,.304),METAL.lightened(.29))
	if version in [1,3]:
		m.box(Vector3(.676,top+.035,-.119),Vector3(.2,.012,.159),CREAM.darkened(.176),Basis(Vector3.UP,.4))
	if scorched:
		m.box(Vector3(-.292,.539,-.015),Vector3(.397,.052,.786),body,Basis(Vector3.BACK,-.274))
		m.box(Vector3(.576,top+.037,.008),Vector3(.53,.023,.414),IRON,Basis(Vector3.UP,.083))
		for i in 6:
			m.box(Vector3(.288+.117*i,top+.051,.154+.06*sin(i)),
				Vector3(.154,.015,.084),body.darkened(.249),Basis(Vector3.UP,i*.89))
	_shade(1.993,.884,.702,Vector3(.5,0,0))


func _case() -> void:
	m.loft([[.043,.581,.291],[.082,.628,.324],[.389,.632,.326],[.441,.574,.299]],IRON,.104)
	m.box(Vector3(0,.237,0),Vector3(.591,.313,.334),BRASS)
	for s in [-1.,1.]:
		m.box(Vector3(s*.211,.242,0),Vector3(.054,.423,.348),METAL)
		m.box(Vector3(s*.115,.484,0),Vector3(.037,.137,.067),BRASS)
		m.box(Vector3(0,.25,s*.17),Vector3(.161,.099,.021),CREAM)
		m.box(Vector3(0,.25,s*.187),Vector3(.098,.036,.018),IRON)
		m.box(Vector3(s*.219,.45,0),Vector3(.059,.037,.137),WHITE)
	m.box(Vector3(0,.531,0),Vector3(.265,.045,.063),IRON)
	_shade(.597,.321,.4)


func _control() -> void:
	m.box(Vector3(0,.069,0),Vector3(.736,.13,.579),METAL)
	m.box(Vector3(0,.406,0),Vector3(.441,.668,.369),BRASS)
	m.box(Vector3(0,.429,0),Vector3(.422,.533,.382),BRASS.darkened(.162))
	m.box(Vector3(0,.665,0),Vector3(.487,.066,.434),IRON)
	m.box(Vector3(0,.838,-.079),Vector3(.626,.26,.316),BRASS)
	m.box(Vector3(0,.945,-.16),Vector3(.43,.223,.203),METAL)
	m.box(Vector3(0,.967,-.049),Vector3(.362,.134,.036),Color("#506c69"))
	for i in 3:
		m.box(Vector3(-.033,.93+.036*i,-.023),Vector3(.218-i*.037,.014,.007),Color("#93c6b0"))
	m.box(Vector3(0,.765,.135),Vector3(.554,.095,.252),METAL)
	for i in range(4):
		m.wheel(Vector3(-.174+i*.107,.814,.147),.035,.041,CREAM if i<3 else Color("#ff6945"),Basis.IDENTITY,8)
	m.wheel(Vector3(.217,.848,.133),.021,.151,IRON,Basis.IDENTITY,8)
	m.wheel(Vector3(.217,.912,.133),.047,.066,Color("#f85839"),Basis.IDENTITY,8)
	for k in 5:
		m.box(Vector3(0,.209+.031*k,.197),Vector3(.287,.017,.018),METAL)
	for x in [-.183,.183]:
		m.box(Vector3(x,.201,.198),Vector3(.023,.318,.016),RUST.darkened(.16))
	_shade(.665,.484,1.021)


func _container() -> void:
	var paint := Color("#8f4a36")
	var trim := Color("#ab6348")
	m.box(Vector3(0,.736,0),Vector3(3.853,1.459,1.822),paint)
	for s in [-1.,1.]:
		for i in range(17):
			m.box(Vector3(-1.683+.21*i,.748,s*.931),Vector3(.098,1.335,.058),trim)
		for y in [.089,1.413]:
			m.box(Vector3(0,y,s*.945),Vector3(3.936,.093,.092),trim)
			m.box(Vector3(s*1.913,y,0),Vector3(.079,.093,1.926),trim)
		for edge in [-1.,1.]:
			m.box(Vector3(s*1.908,.748,edge*.904),Vector3(.115,1.48,.129),trim)
			m.box(Vector3(s*1.934,.736,edge*.418),Vector3(.044,1.235,.785),paint.darkened(.111))
			m.box(Vector3(s*1.964,.738,edge*.354),Vector3(.037,1.328,.039),CREAM.darkened(.274))
			m.box(Vector3(s*1.975,.651,edge*.257),Vector3(.041,.053,.225),METAL)
		for i in 12:
			var x := -1.683+.21*((i*7)%17)
			var depth := .145+.281*absf(sin(1.77*i))
			m.box(Vector3(x,1.364-depth*.5,s*.963),Vector3(.027,depth,.009),RUST.darkened(.26))
			m.box(Vector3(x+.026,.1+depth*.145,s*.962),Vector3(.041,depth*.29,.01),RUST.darkened(.11))
		m.box(Vector3(1.468,1.056,s*.967),Vector3(.496,.306,.019),CREAM.darkened(.25))
		for j in 4:
			m.box(Vector3(1.458,1.15-j*.067,s*.979),Vector3(.365-.039*j,.027,.013),IRON)
	for i in 16:
		m.box(Vector3(-1.563+.21*i,1.469,0),Vector3(.103,.026,1.75),trim.darkened(.167*absf(sin(i*1.44))))
	_shade(3.902,1.863,1.442)


func _gantry() -> void:
	# Legs sit over the four stationary stacks, outside both cargo positions.
	for s in [-1.,1.]:
		for z in [-.5,.5]:
			var foot := Vector3(s*4.5,.01,z)
			var top := Vector3(s*4.5,3.321,-.369)
			m.bar(foot,top,.139,.182,BRASS)
			m.box(foot+Vector3.UP*.171,Vector3(.348,.342,.326),METAL)
		m.box(Vector3(s*4.5,3.155,-.373),Vector3(.492,.357,.453),BRASS)
		m.bar(Vector3(s*4.5,2.53,-.375),Vector3(s*3.583,3.339,-.375),.083,.118,BRASS)
		for x in [-.086,.086]:
			m.box(Vector3(s*4.5+x,1.796,-.098),Vector3(.029,2.612,.03),METAL,Basis(Vector3.RIGHT,-.248))
		for i in 17:
			m.box(Vector3(s*4.5,.548+.146*i,.214-.037*i),Vector3(.189,.023,.038),METAL)
		for y in [.52,.71,.86]:
			m.box(Vector3(s*4.5,y,.502-y*.259),Vector3(.159,.064,.195),RUST)
	for y in [3.375,3.854]:
		m.box(Vector3(0,y,-.372),Vector3(9.674,.109,.287),BRASS)
	for i in 20:
		var x := (i-10)*.467
		m.bar(Vector3(x,3.375+.479*(i%2),-.377),Vector3(x+.467,3.854-.479*(i%2),-.377),.058,.108,BRASS.darkened(.073))
	m.box(Vector3(0,3.388,-.218),Vector3(9.588,.058,.059),METAL)
	m.box(Vector3(-4.494,3.576,-.044),Vector3(.86,.693,.564),BRASS)
	m.box(Vector3(-4.494,3.599,-.037),Vector3(.873,.404,.587),WINDOW)
	m.box(Vector3(-4.494,3.997,-.041),Vector3(.912,.148,.634),CREAM)
	for x in [-4.89,-4.61,-4.362,-4.071]:
		m.box(Vector3(x,3.604,.261),Vector3(.041,.451,.04),BRASS)
	for i in 16:
		m.box(Vector3(-4.54+i*.599,4.025,-.382),Vector3(.024,.247,.032),METAL)
	m.box(Vector3(0,4.143,-.382),Vector3(9.11,.031,.027),METAL)


func trolley() -> void:
	m.box(Vector3(0,.076,0),Vector3(2.971,.122,.291),BRASS)
	m.box(Vector3(0,.148,-.37),Vector3(1.815,.186,.529),METAL)
	for s in [-1.,1.]:
		m.box(Vector3(1.27*s,.085,0),Vector3(.161,.17,1.308),BRASS)
		m.box(Vector3(1.27*s,.111,-.619),Vector3(.169,.192,.104),METAL)
		m.box(Vector3(1.27*s,.111,.619),Vector3(.169,.192,.104),METAL)
		m.wheel(Vector3(.728*s,.225,-.111),.105,.112,IRON,Basis(Vector3.RIGHT,PI*.5))


func cables() -> Form:
	var line := Form.new()
	for x in [-1.27,1.27]:
		for z in [-.596,.596]:
			line.box(Vector3(x,-.5,z),Vector3(.026,1,.026),IRON)
	return line


func _rubble(kind: String) -> void:
	var broken_stone := kind in ["wall","window"]
	var scrap := kind in ["car","fence"]
	var main := PLASTER if broken_stone else (METAL if scrap else WOOD)
	var length := 1.665 if kind=="car" else .795
	var origin := .5 if kind=="car" else 0.
	var random := RandomNumberGenerator.new()
	random.seed = 317+version*41
	var depth := .41 if broken_stone else .713
	for i in range(13):
		var p := Vector3(random.randf_range(-.5,.5)*length+origin,.043+.002*i,random.randf_range(-.5,.5)*depth)
		var shape := Vector3(random.randf_range(.061,.237),random.randf_range(.035,.088),.126 if broken_stone else .074)
		var tint := main.darkened(.105*(i%5))
		m.box(p,shape,tint,Basis.from_euler(Vector3(.136*i,.351*i,.043*i)))
	if kind=="stall":
		m.box(Vector3(.058,.113,.024),Vector3(.634,.023,.239),MARINE,Basis(Vector3.UP,.177))
	if kind=="car":
		m.wheel(Vector3(.994,.072,.018),.172,.14,IRON)
		m.wheel(Vector3(.994,.141,.018),.087,.026,METAL)
	_shade(length*.85,depth*.7,.064,Vector3(origin,0,0))
