extends Control
## A resolution-independent command layer. Every interactive region is
## registered alongside its drawing so hit testing follows the layout.
const TITLE = preload("res://fonts/BarlowCondensed-SemiBold.ttf")
const BODY = preload("res://fonts/Barlow-Medium.ttf")
const SHELTER = preload("res://art/shelter.png")
const PORTRAITS = preload("res://art/squad.png")
const NAVY = Color("11191d")
const PANEL = Color("151f23f5")
const DEEP = Color("0d1519")
const WHITE = Color("efe7d7")
const SOFT = Color("b6bfbc")
const GOLD = Color("e7b96c")
const TEAL = Color("99dbdf")
const RED = Color("e3735c")
const LINE = Color("bbc6bb45")
const ACTIONS = ["move","attack","special","grenade","overwatch","interact"]
const HOTKEYS = ["","F","R","G","O","SPACE"]
const AMBER = Color("f5c87b")
const FLANK = Color("ffe042")
var targets := {}
const WARNING = Color("ff987f")
const NOTES = {
	"Scout":"Travel up to 9 steps for 1 AP.",
	"Rifleman":"Overwatch with 2 AP guards two moves. With 1 AP, guard one.",
	"Medic":"Restore up to 4 HP to an ally within 2 tiles.",
	"Engineer":"Remove a destructible object within 4 tiles."
}
var game
var zones := {}
var w: float
var h: float
var mid: float
var cy: float
var active := ""
var gradient: GradientTexture2D
var rain := PackedVector2Array()
var speeds := PackedFloat32Array()
var tile_panel := Rect2()

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	gradient = GradientTexture2D.new()
	gradient.width = 512
	gradient.height = 8
	var colors := Gradient.new()
	colors.colors = PackedColorArray([Color("061017e3"),Color("081218cb"),Color("08121687"),Color("06101600")])
	colors.offsets = PackedFloat32Array([0,.28,.59,1.0])
	gradient.gradient = colors
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	for i in 284:
		rain.append(Vector2(rng.randf(),rng.randf()))
		speeds.append(rng.randf_range(.6,1.38))

func hit(p:Vector2) -> String:
	var result := ""
	for k in zones:
		if zones[k].has_point(p): result = k
	return result

func rect(x,y,width,height,c):
	draw_rect(Rect2(x,y,width,height),c)

func zone(key,x,y,width,height):
	zones[key] = Rect2(x,y,width,height)

func rule(x,y,width,col=LINE):
	draw_line(Vector2(x,y),Vector2(x+width,y),col,1)

func text_at(s:String,x:float,y:float,sz:int,col:=WHITE,strong:=false,align:=0):
	var font: Font = TITLE if strong else BODY
	var dx := 0.0 if align==0 else font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x*align*.5
	draw_string(font,Vector2(roundf(x-dx),roundf(y)),s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func panel(x,y,width,height,c=PANEL,cut:=9.0):
	draw_colored_polygon(PackedVector2Array([Vector2(x,y),Vector2(x+width,y),Vector2(x+width,y+height-cut),Vector2(x+width-cut,y+height),Vector2(x,y+height)]),c)

func poly(p:Vector2,points:Array,col:Color,scale_by:float,fill:=false,width:=2.0):
	var a := PackedVector2Array()
	for v in points: a.append(p+Vector2(v[0],v[1])*scale_by)
	if fill: draw_colored_polygon(a,col)
	else: draw_polyline(a,col,width,true)

func icon(kind:String,x:float,y:float,c:Color,k:=1.0):
	var p := Vector2(x,y)
	match kind:
		"Scout","move":
			poly(p,[[-10,9],[-4,-5],[10,-10],[5,4],[-10,9],[10,-10]],c,k)
		"Rifleman":
			poly(p,[[-10,-8],[0,-3],[10,-8],[10,1],[0,10],[-10,1],[-10,-8]],c,k)
			poly(p,[[-9,-2],[0,3],[9,-2]],c,k)
		"Medic":
			poly(p,[[-3,-10],[3,-10],[3,-3],[10,-3],[10,3],[3,3],[3,10],[-3,10],[-3,3],[-10,3],[-10,-3],[-3,-3]],c,k,true)
		"Engineer":
			poly(p,[[-10,-5],[0,-11],[10,-5],[10,5],[0,11],[-10,5],[-10,-5]],c,k)
			draw_arc(p,4*k,0,TAU,24,c,2,true)
		"attack":
			draw_arc(p,8*k,0,TAU,28,c,2,true)
			for d in [Vector2.UP,Vector2.DOWN,Vector2.RIGHT,Vector2.LEFT]: draw_line(p+d*5*k,p+d*13*k,c,2,true)
			draw_circle(p,1.35*k,c)
		"overwatch":
			poly(p,[[-13,0],[-6,-6],[0,-8],[6,-6],[13,0],[6,6],[0,8],[-6,6],[-13,0]],c,k)
			draw_circle(p,3.8*k,c)
		"grenade":
			# Show the area effect as an expanding flash.
			poly(p,[[-3,-4],[0,-12],[3,-4],[11,-7],[6,1],[12,7],[3,6],[0,12],[-3,6],[-12,7],[-6,1],[-11,-7],[-3,-4]],c,k)
			draw_circle(p,2.2*k,c)
		"case","interact":
			poly(p,[[-11,-5],[11,-5],[11,9],[-11,9],[-11,-5]],c,k)
			poly(p,[[-4,-5],[-4,-9],[4,-9],[4,-5]],c,k)
			poly(p,[[-11,0],[11,0]],c,k)
			rect(x-2*k,y-1*k,4*k,4*k,c)
		"ferry":
			poly(p,[[-10,-1],[0,-5],[10,-1],[6,6],[0,8],[-6,6],[-10,-1]],c,k)
			poly(p,[[-6,-4],[-6,-9],[6,-9],[6,-4]],c,k)
			poly(p,[[-11,10],[11,10]],c,k)
		"left","right","next":
			var s := -1 if kind=="left" else 1
			poly(p,[[-4*s,-7],[3*s,0],[-4*s,7]],c,k)
		"pause":
			rect(x-6*k,y-8*k,4*k,16*k,c)
			rect(x+2*k,y-8*k,4*k,16*k,c)
		"help":
			draw_arc(p,11*k,0,TAU,32,c,1.6,true)
			text_at("?",x,y+6,18,c,true,1)
		"radio":
			draw_circle(p,2.2*k,c)
			draw_line(p,p+Vector2.DOWN*10*k,c,2,true)
			for side in [0.,PI]:
				for r in [6,10]: draw_arc(p,k*r,side-.83,side+.83,14,c,1.7,true)
		"crane":
			poly(p,[[-10,10],[-6,-9],[11,-9],[-7,-4],[0,10],[-10,10]],c,k)
			poly(p,[[8,-8],[8,3],[5,3]],c,k)
		"roof": poly(p,[[-11,1],[0,-9],[11,1],[8,1],[8,9],[-8,9],[-8,1],[-11,1]],c,k)
		"special":
			poly(p,[[1,-12],[-8,2],[0,2],[-2,12],[9,-3],[2,-3],[4,-12]],c,k,true)

func mark(x:float,y:float,k:float):
	var p := Vector2(x,y)
	poly(p,[[-23,-9],[0,3],[23,-9],[15,4],[0,12],[-15,4]],GOLD,k,true)
	poly(p,[[-23,10],[0,22],[23,10],[17,19],[0,28],[-17,19]],TEAL,k,true)
	poly(p,[[-8,-8],[0,-21],[8,-8],[0,-4]],WHITE,k,true)

func volume_track(key:String) -> Rect2:
	var row:Rect2 = zones[key]
	return Rect2(row.position+Vector2(174,23),Vector2(row.size.x-251,4))

func menu_row(key:String,s:String,x:float,y:float,width:float,primary:=false,value:=""):
	zone(key,x,y,width,50)
	var hi := key==active
	var c := NAVY if primary or hi else WHITE
	panel(x,y,width,50,WHITE if hi else (GOLD if primary else Color("242f33e6")),10)
	if not primary and not hi: rect(x,y,3,50,Color("726c5e"))
	text_at(s,x+18,y+33,23,c,true)
	if key in game.sound.levels:
		var track := volume_track(key)
		var fraction:float = game.sound.levels[key]*.01
		var accent := NAVY if hi else TEAL
		rect(track.position.x,track.position.y,track.size.x,4,Color(accent,.3))
		rect(track.position.x,track.position.y,track.size.x*fraction,4,accent)
		draw_circle(Vector2(track.position.x+track.size.x*fraction,y+25),6,accent,true,-1,true)
		text_at("%d%%" % game.sound.levels[key],x+width-18,y+32,19,accent,true,2)
	elif value=="":
		icon("next",x+width-22,y+25,c,.86)
	else:
		text_at(value,x+width-18,y+32,19,NAVY if hi else TEAL,true,2)

func _draw():
	if game==null: return
	w = size.x
	h = size.y
	mid = w/2
	cy = h/2
	active = game.button
	if game.idle_view(): paint_shelter()
	zones.clear()
	rainfall()
	match game.screen:
		"title": title_screen()
		"mission": mission()
		"benchmark":
			panel(24,24,418,82)
			text_at("PERFORMANCE TEST",44,56,25,GOLD,true)
			text_at("Warming up the renderer..." if game.bench.warming else "%d FPS    /    %d of %d seconds    /    Esc to stop" % [game.bench.fps,game.bench.elapsed,game.bench.seconds],44,87,18)
			rect(24,24,418*minf(game.bench.elapsed/game.bench.seconds,1),3,TEAL)
		_: modal()
	if game.toast_time>0 and game.screen in ["mission","pause","title"]:
		var box := toast_bounds()
		panel(box.position.x,box.position.y,box.size.x,box.size.y,DEEP,6)
		text_at(game.toast,mid,box.position.y+25,17,WHITE,false,1)
	if game.show_fps and game.screen!="benchmark":
		rect(w-94,h-24,94,24,NAVY)
		text_at("%d FPS" % Engine.get_frames_per_second(),w-45,h-6,16,TEAL,true,1)

func toast_bounds() -> Rect2:
	var width := BODY.get_string_size(game.toast,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+38
	var box := Rect2(mid-width/2,94 if game.screen=="mission" else h-76,width,37)
	# Keep the waypoint in place when the briefing would cover it.
	if zones.has("waypoint") and box.intersects(zones.waypoint.grow(10)):
		box.position.y = h-201
	return box

func rainfall():
	var drops := PackedVector2Array()
	var custom:bool = game.sim.exchange and not game.sim.layout.is_empty() and game.screen!="title"
	if custom and (game.sim.layout.setting=="indoor" or game.upper_view): return
	var t:float = game.clock
	var menu:bool = game.idle_view()
	var gust:float = game.weather.gust
	var slant:float = (.105+.18*gust)*w/h
	for i in (rain.size() if menu else 166):
		var s := speeds[i]
		var pt := Vector2(fposmod(rain[i].x-game.weather.drift*s,1.0)*w,fposmod(rain[i].y+t*s,1.0)*h)
		if custom and game.floor_at(pt) in game.sim.board.covered: continue
		drops.append(pt)
		drops.append(pt+Vector2(-slant,1)*s*(18 if menu else 11))
	if not drops.is_empty(): draw_multiline(drops,Color(.72,.85,.99,.082+.067*gust+.32*game.weather.flash),1)

func paint_shelter():
	# Keep all four faces in the frame on narrow and ultrawide monitors.
	var image_size := SHELTER.get_size()
	var extent := image_size * minf(w/image_size.x,h/image_size.y)
	var destination := Rect2(w-extent.x,(h-extent.y)*.5,extent.x,extent.y)
	rect(0,0,w,h,Color("0a1115"))
	var moon:float = game.weather.flash
	draw_texture_rect(SHELTER,destination,false,Color(.61+.39*moon,.70+.33*moon,.84+.29*moon))
	draw_texture_rect(gradient,Rect2(0,0,maxf(w*.465,destination.position.x+extent.x*.34),h),false)

func title_screen():
	var x := maxf(58,w*.057)
	var y := cy-241
	mark(x+16,y,.7)
	text_at("5 - C O M    /    T A C T I C A L    O P E R A T I O N S",x+51,y+6,15,SOFT,true)
	text_at("BREAKWATER",x-3,y+111,91,WHITE,true)
	rect(x,y+141,30,2,GOLD)
	text_at("FIELD OPERATIONS",x+45,y+149,21,GOLD,true)
	var setting:String = game.deployment_setting if game.deployment_setting!="" else game.rules.setting
	var automatic:bool = setting=="any"
	var next:String = game.deployment_rules().setting
	var description:String = {"outdoor":"City streets with buildings to enter","mixed":"City streets with more interiors",
		"indoor":"Indoor only • Rooms and corridors","any":"City streets or indoor operations"}[next]
	text_at(("Next  /  " if automatic else "")+description,x,y+178,17,WHITE)
	for i in 3:
		var value:String = ["any","outdoor","indoor"][i]
		var key := "deploy_"+value
		var enabled:bool = setting==value or value=="outdoor" and setting=="mixed"
		var left:float = x+100*i
		zone(key,left,y+193,94,35)
		panel(left,y+193,94,35,TEAL if enabled else (Color("36464b") if active==key else DEEP),5)
		var label:String = ["ROTATION","CITY","INDOOR"][i]
		text_at(label,left+47,y+216,17,NAVY if enabled else WHITE,true,1)
	var rows := [["start","DEPLOY SQUAD"],["settings","SETTINGS"],["exit","EXIT"]]
	if game.legacy_available: rows.insert(1,["legacy","LOAD THE LAST FERRY"])
	if game.can_load: rows.insert(1,["load","LOAD CHECKPOINT"])
	for i in rows.size():
		var row:Array = rows[i]
		var sy:float = y+263+i*55
		if rows.size()==5: sy = y+234+i*52
		if i==0:
			menu_row(row[0],row[1],x,sy,293,true)
		else:
			var hot:bool = active==row[0]
			zone(row[0],x,sy,293,50)
			rect(x,sy,293,50,Color("273437dd") if hot else Color("0b1317a2"))
			text_at(row[1],x+18,sy+32,21,GOLD if hot else WHITE,true)
			if hot: icon("next",x+270,sy+25,GOLD,.8)
			rule(x,sy+50,293)
	text_at("F11   FULLSCREEN       /       F2   MAP EDITOR",x,h-43,17,SOFT,true)
	var badge_width := 112.0+TITLE.get_string_size(game.version,HORIZONTAL_ALIGNMENT_LEFT,-1,28).x
	var left := w-36-badge_width
	panel(left,h-75,badge_width,44,DEEP)
	rect(left,h-75,3,44,GOLD)
	text_at("VERSION",left+18,h-46,18,TEAL,true)
	text_at(game.version,w-54,h-43,28,WHITE,true,2)

func portrait(id:int,area:Rect2,alive:bool):
	var cut := PORTRAITS.get_size()*.5
	var start := Vector2(id%2,floori(id/2.0))*cut+Vector2(5,5)
	draw_texture_rect_region(PORTRAITS,area,Rect2(start,cut-Vector2(10,10)),Color.WHITE if alive else Color("765c5a"))

func modal():
	rect(0,0,w,h,Color("071824aa"))
	var scr: String = game.screen
	var rows := []
	var header := ""
	var subtitle := ""
	var desc := ""
	var width := 508.0
	match scr:
		"pause":
			header = "Mission paused"
			subtitle = operation()
			rows = [["resume","RESUME"],["help","FIELD GUIDE"]]
			if game.ready_for_orders(): rows.append(["checkpoint","SAVE CHECKPOINT"])
			if game.can_load: rows.append(["load","LOAD CHECKPOINT"])
			rows.append_array([["settings","SETTINGS"],["restart","RESTART MISSION"],["title","MAIN MENU"]])
		"settings":
			header = "Settings"
			subtitle = "BREAKWATER    /    OPTIONS"
			rows = [["preset","GRAPHICS",["Performance  •  720p","Balanced  •  900p","High  •  1080p"][game.performance]],
				["fullscreen","FULLSCREEN","On" if game.fullscreen else "Off"],
				["speed","ANIMATION SPEED","Fast" if game.quick else "Normal"],
				["mute","ALL AUDIO","Off" if game.muted else "On"],
				["music","MUSIC"],["ambient","AMBIENCE"],
				["effects","EFFECTS"],["interface","INTERFACE"],
				["radio","RADIO CHATTER",["Full","Text Only","Off"][game.radio.mode]],
				["frames","SHOW FPS","On" if game.show_fps else "Off"]]
			if game.previous=="title": rows.append(["bench","RUN BENCHMARK","10 min"])
			rows.append(["back","BACK"])
		"victory","defeat":
			subtitle = "AFTER ACTION   /   ROUND %02d" % game.sim.round_no
			header = "Case delivered" if scr=="victory" else "Squad lost"
			desc = "The ferry is on its way." if scr=="victory" else "No one remains to recover the case."
			if game.sim.exchange:
				if scr=="victory": header = {"clear":"Area secured","relay":"Relays offline","case":"Case delivered"}[game.sim.mission]
				subtitle = operation()+"    /    ROUND %02d"%game.sim.round_no
				var tally:Dictionary = game.sim.rating()
				width = 750
				desc = "Rating %d/100     •     Civilians hurt %d (−10)    /    killed %d (−25)    •    Gang harm only %d" % [tally.score,tally.injured,tally.lost,tally.gang]
			rows = [["start","PLAY AGAIN"],["title","MAIN MENU"]]
		"results":
			header = "Benchmark complete"
			subtitle = "FRAME BUDGET MET" if game.bench.passed else "FRAME BUDGET MISSED"
			subtitle += "     /     %d FRAMES OVER 50 MS" % game.bench.hitches
			desc = game.bench.result
			width = 670
			rows = [["title","MAIN MENU"]]
		"help":
			field_guide()
			return
	var spacing := 52 if scr=="settings" else 58
	var height := 152.0+rows.size()*spacing+(44 if desc!="" else 0)
	var x := mid-width*.5
	var y := cy-height*.5
	panel(x,y,width,height,NAVY,20)
	rect(x,y,width,4,GOLD)
	text_at(subtitle,x+36,y+43,17,TEAL,true)
	text_at(header.to_upper(),x+34,y+96,43,WHITE,true)
	y += 120
	if desc!="":
		text_at(desc,x+36,y+16,20)
		y += 44
	for i in rows.size():
		var row: Array = rows[i]
		menu_row(row[0],row[1],x+35,y+i*spacing,width-70,row[0] in ["resume","back","start"] or rows.size()==1,row[2] if row.size()==3 else "")

func field_guide():
	var x := mid-423
	var y := cy-332
	panel(x,y,846,664,NAVY,20)
	rect(x,y,846,4,GOLD)
	text_at("FIELD GUIDE",x+38,y+65,42,WHITE,true)
	text_at(operation(),x+806,y+58,18,GOLD,true,2)
	var notes = [
		["Mission","Recover the case at Customs and board the ferry with its carrier."],
		["Patrols","Taking the case alerts both teams. They share sightings after that."],
		["Marked","Officers call for a flank. Break sight or take out the officer."],
		["Left click  /  1 – 4","Click to select or move. Hold Shift to pick the floor through a unit."],
		["Tab  /  Shift+Tab","Cycle forward or back through soldiers with actions left."],
		["Movement","Move twice for 1 AP each or dash for 2 AP. Red eyes warn of fire."],
		["Sight","An opening beside full cover allows sight. Fog hides unseen enemies."],
		["F  /  Right click","Shoot a target or cover to finish this soldier’s turn. Right-click cancels."],
		["R","Use a class ability once per round. Hover over the button for details."],
		["G","Throwing a grenade ends the turn. Confirm if allies are in range."],
		["Space","Take or board free before firing or guarding. The crane costs 1 AP."],
		["O  /  Overwatch","Guard %d tiles. Arda guards twice with 2 AP. Ends the turn." % game.sim.weapon_range],
		["WASD  /  Wheel","Pan or zoom. Drag with the middle mouse button to pan."],
		["Q  E  /  V  /  C","Rotate, toggle the roof cutaway, or find your objective."],
		["Enter  /  Esc","End your turn early or pause. F5 saves and F9 loads a checkpoint."]
	]
	if game.sim.exchange:
		notes[0] = ["Mission",game.sim.briefing()]
		notes[1] = ["Concealment","Coral marks guard sight. ! warns of detection. An eye warns of fire."]
		notes[2] = ["First contact","Each crew runs for cover once. Stop radio calls before its next turn."]
		notes[4] = ["Tab  /  Shift+Tab","Cycle soldiers. Your squad and alert guards see up to %d tiles." % game.sim.view_radius]
		notes[5] = ["Movement","Quiet routes cost the same. Hold Ctrl for the direct route."]
		notes[6] = ["Betrayal","An unseen shot from a visible rival’s direction can start a feud."]
		notes[7] = ["F  /  Right click","Shoot up to %d tiles to end your turn. Right-click cancels aim." % game.sim.weapon_range]
		notes[9] = ["G  /  Grenade","Throw %d tiles for 2–4 damage. Cars and drums can explode." % game.sim.throw_range]
		notes[10] = ["Space","Kits, relays and cranes cost 1 AP. Case pickup and departure are free." if game.sim.mission=="case" else "Use an adjacent relay, wall kit or crane for 1 AP."]
		notes[13] = ["Q  E  /  V  /  C","Rotate, open roofs, or find the objective."]
		if not game.sim.stairs.is_empty():
			notes[6] = ["Stairs","Stand on or beside the steps. Space changes floors for 1 AP."]
	for i in notes.size():
		var sy := y+106+i*31
		rule(x+40,sy-24,766)
		text_at(notes[i][0],x+40,sy,19,TEAL,true)
		text_at(notes[i][1],x+201,sy,18)
	for i in 4:
		var sx := x+54+i*186
		cover_icon(Vector2(sx,y+577),[0,1,2,0][i],FLANK if i==3 else TEAL,.9,i==3)
		text_at(["Exposed","Half cover","Full cover","Flanked"][i],sx+20,y+583,18,WHITE,true)
	menu_row("back","BACK",x+40,y+600,766,true)

func radio_panel(offset:=0):
	var msg:Dictionary = game.radio.active
	if msg.is_empty(): return
	var u:Dictionary = game.sim.units[msg.speaker]
	draw_set_transform(Vector2(0,offset))
	panel(26,109,322,89,PANEL,7)
	rect(26,109,3,89,TEAL)
	portrait(u.id,Rect2(33,115,70,76),true)
	text_at(u.name.to_upper()+"   /   "+u.role.to_upper(),114,133,17,TEAL,true)
	for i in 5:
		var ht := 4.+absf(sin(game.clock*6.+i*.8))*10.
		rect(309+i*5,132-ht,3,ht,TEAL)
	draw_multiline_string(BODY,Vector2(114,157),msg.text,HORIZONTAL_ALIGNMENT_LEFT,224,16,2,WHITE)
	rect(114,190,218*game.radio.remaining/3.6,2,Color(TEAL,.52))
	draw_set_transform(Vector2.ZERO)

func sound_ring(cell:Vector2i,radius:float,tint:Color,dotted:=false):
	var points := PackedVector2Array()
	for j in 97:
		var theta := j*TAU/96.
		var p:Vector2 = game.project(game.point(cell)+Vector3(cos(theta),0,sin(theta))*radius)
		points.append(p)
		if dotted and j%2: draw_line(points[j-1],p,tint,1.45,true)
	if not dotted: draw_polyline(points,tint,2.,true)

func district_hud():
	var sim = game.sim
	for stair in sim.stairs:
		if not game.on_floor(stair) or stair not in sim.explored: continue
		var at:Vector2 = game.project(game.point(stair)+Vector3.UP*(.17 if game.upper_view else .39))
		if not Rect2(Vector2.ZERO,size).has_point(at): continue
		var direction := 1 if game.upper_view else -1
		var color := GOLD if stair in sim.visible else SOFT
		var scale := clampf(h/game.zoom*.21,8.,15.)
		draw_circle(at,scale,DEEP)
		for i in [0.,.43]:
			var tip := at+Vector2(0,direction*(.46-i)*scale)
			var end := tip-Vector2(0,direction*.4*scale)
			draw_line(end-Vector2(scale*.51,0),tip,color,2.,true)
			draw_line(tip,end+Vector2(scale*.51,0),color,2.,true)
	for wave in game.waves:
		if not game.on_floor(wave.cell): continue
		var t:float = wave.age/1.2
		sound_ring(wave.cell,wave.radius*(1.-(1.-t)**2),Color(GOLD,.58*(1.-t)))
	var info:Dictionary = game.prediction
	if info.has("noise"):
		var p:Vector2i = sim.units[game.selected].pos if game.chosen=="attack" else game.hover
		sound_ring(p,info.noise,Color(GOLD,.6),true)
	for blast in info.get("blasts",[]):
		if not blast.primary: sound_ring(blast.center,20.,Color(RED,.32),true)
	for p in sim.burning:
		if game.upper_view: continue
		if p not in sim.visible and sim.props[p].other not in sim.visible: continue
		var at:Vector2 = game.project(game.point(p)+Vector3.UP*1.08)
		for j in 8:
			var t := fmod(game.clock*(1.1 if j%2 else .87)+j*.267,1.)
			var drift:Vector2 = Vector2(sin(j*3.+t*6.)*.082+.16*t,-t*.94)*h/game.zoom
			var fade := Color("ff9c36") if t<.4 else Color("524e49")
			draw_circle(at+drift,(.08+.19*t)*h/game.zoom,Color(fade,.75*(1.-t)))
		for blast in sim.explosions(p,false,true):
			for cell in blast.area:
				draw_polyline(tile_shape(game.point(cell)),Color(RED,.68),1.4,true)
		panel(at.x-62,at.y-51,124,22,NAVY)
		var due:bool = sim.burning[p].due==sim.round_no
		text_at("BLAST  •  THIS TURN" if due else "BLAST  •  NEXT TURN",at.x,at.y-35,14,WARNING,true,1)
	for p in sim.supplies:
		if not game.on_floor(p) or p not in sim.explored: continue
		var at:Vector2 = game.project(game.point(p)+Vector3.UP*1.88)
		panel(at.x-34,at.y-13,68,22,NAVY)
		text_at("+ 4 HP" if sim.supplies[p] else "EMPTY",at.x,at.y+3,15,TEAL if sim.supplies[p] else SOFT,true,1)
	for i in sim.people.size():
		var c:Dictionary = sim.people[i]
		if not game.bystanders[i].visible or c.hp<=0: continue
		var base:Vector3 = game.bystanders[i].position
		var at:Vector2 = game.project(base)
		var danger:bool = c.pos in info.get("area",[])
		foot_ring(at,WARNING if danger else Color("c2c6c8"),true)
		if danger or inspecting(base,c.pos):
			observation(base,"Civilian  •  %d HP"%c.hp+("  •  Blast risk" if danger else ""),WARNING if danger else WHITE)

func foot_ring(p:Vector2,tint:Color,dashed:bool):
	var r := clampf(h/game.zoom*.4,5.,45.)
	for j in (8 if dashed else 1):
		var arc := PackedVector2Array()
		for i in (5 if dashed else 33):
			var a := TAU*(j/8.+i*.021 if dashed else i/32.)
			arc.append(p+Vector2(cos(a),.68*sin(a))*r)
		draw_polyline(arc,Color("071419aa"),3.1,true)
		draw_polyline(arc,tint,1.6,true)

func inspecting(base:Vector3,p:Vector2i) -> bool:
	if not game.ready_for_orders() or game.button!="" or game.mode=="grenade": return false
	if game.hover==p: return true
	# Read-only hit testing. Hover details never register a click target.
	var mouse := get_viewport().get_mouse_position()
	var foot:Vector2 = game.project(base)
	var head:Vector2 = game.project(base+Vector3.UP*1.13)
	return Geometry2D.get_closest_point_to_segment(mouse,foot,head).distance_to(mouse)<clampf(h/game.zoom*.24,6.,24.)

func observation(base:Vector3,label:String,tint:Color):
	var pos:Vector2 = game.project(base+Vector3.UP*1.62)
	var width := TITLE.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+22
	pos.x = clampf(pos.x,width*.5+6,w-width*.5-6)
	panel(pos.x-width*.5,pos.y-28,width,26,DEEP,5)
	text_at(label,pos.x,pos.y-9,16,tint,true,1)

func guard_badge(u:Dictionary,base:Vector3):
	var group:Dictionary = game.shown_groups[game.sim.patrol(u.id)]
	var call:bool = game.sim.officer(u.id) and group.call>0
	var seen:bool = inspecting(base,u.pos)
	if call or u.reactions>0:
		var at:Vector2 = game.project(base+Vector3.UP*1.38)
		draw_circle(at,11,NAVY)
		icon("radio" if call else "overwatch",at.x,at.y,WARNING if call else GOLD,.76)
	var risk:bool = u.id in game.prediction.get("victims",[])
	if not seen and not risk: return
	var state:String = game.sim.STATES[group.level]
	if group.blame: state = "Feud" if group.blame<=game.sim.round_no else "Suspects rival"
	if call: state = "Radio • 1 turn"
	elif u.reactions>0: state = "Overwatch"
	var label:String = "%s  •  %d HP  •  %s"%[u.role,game.shown_hp[u.id],state]
	if risk:
		var lo := 0
		var hi := 0
		for blast in game.prediction.blasts:
			if u.pos in blast.area:
				lo += blast.damage
				hi += blast.maximum
		label = "%s  •  %d HP  •  −%d"%[u.role,u.hp,mini(u.hp,lo)]
		if mini(u.hp,hi)>lo: label += "–%d"%mini(u.hp,hi)
	observation(base,label,WARNING if risk else WHITE)

func operation() -> String:
	if not game.sim.exchange: return "THE LAST FERRY"
	if game.sim.layout.is_empty(): return "DOCKSIDE EXCHANGE"
	return game.sim.layout.title.to_upper()

func mission():
	var sim = game.sim
	var unit:Dictionary = sim.units[game.selected]
	var free:bool = game.ready_for_orders()
	tile_panel = Rect2()
	targets = target_results()
	if sim.exchange: district_hud()
	if free and game.hover!=game.INVALID and game.button=="":
		tile_hint()
	if game.current.get("type")=="attack" and game.current.has("played"):
		impact()
	for u in sim.units:
		if game.shown_hp[u.id]>0 and game.crew[u.id].visible: unit_ring(u)
	for u in sim.units:
		if game.shown_hp[u.id]>0 and game.crew[u.id].visible: badge(u)
	var symbol := "case" if sim.carrier==-1 else "ferry"
	if sim.exchange:
		if sim.mission=="clear": symbol = "attack"
		elif sim.mission=="relay": symbol = "radio"
		elif sim.carrier!=-1 and sim.exit_kind!="ferry": symbol = "move"
	marker(game.objective(),symbol,GOLD)
	if sim.exchange and sim.mission=="relay" and true not in sim.offline:
		marker(sim.targets[1],"radio",TEAL,"relay2")
	if sim.crane_cell in sim.explored: marker(sim.crane_cell,"crane",TEAL)
	if not targets.is_empty():
		forecast_labels()
	if free and not game.route.is_empty(): route_warnings()
	if not game.messages.is_empty(): damage_labels()
	# Pin current objective and controls to opposite edges.
	zone("objective",26,24,322,76)
	panel(26,24,322,76,Color("303d41") if active=="objective" else PANEL)
	rect(26,24,4,76,GOLD)
	icon(symbol,62,63,GOLD,1.2)
	text_at(operation(),95,52,16,GOLD,true)
	if sim.exchange and not sim.layout.is_empty():
		var floor_label := "UPPER" if game.upper_view else ("INDOOR" if sim.layout.setting=="indoor" else "CITY")
		if TITLE.get_string_size(operation(),HORIZONTAL_ALIGNMENT_LEFT,-1,16).x<174:
			text_at(floor_label,331,52,15,TEAL,true,2)
	var boarding:Dictionary = sim.boarding() if sim.exchange and sim.carrier>=0 else {}
	var objective:String = sim.task() if sim.exchange else ("Recover the case" if sim.carrier==-1 else "Extract by ferry")
	if sim.exchange and sim.search_hint()!=game.INVALID: objective = "Search marked area"
	if not boarding.is_empty():
		objective = "%d/%d at %s" % [boarding.count,boarding.total,sim.exit_kind]
		if boarding.ready and free:
			zone("ferry",26,104,322,48)
			panel(26,104,322,48,WHITE if active=="ferry" else GOLD)
			icon(symbol,53,128,NAVY)
			text_at(sim.departure().to_upper(),81,136,21,NAVY,true)
			text_at("FREE   /   SPACE",330,134,16,NAVY,true,2)
		else:
			panel(26,104,322,38,DEEP)
			var message := "Gather all survivors in the marked zone"
			if boarding.count>0: message = "Waiting for "+", ".join(boarding.missing)
			if boarding.missing.is_empty(): message = "Squad assembled"
			text_at(message,42,129,16,TEAL)
	text_at(objective,94,82,25,WHITE,true)
	radio_panel(53 if not boarding.is_empty() else 0)
	var mine:bool = sim.team==0
	panel(mid-116,24,232,44)
	text_at("ROUND %02d" % sim.round_no,mid-98,53,19,WHITE,true)
	rect(mid-12,35,1,22,LINE)
	text_at("YOUR TURN" if mine else "ENEMY TURN",mid+10,53,19,TEAL if mine else RED,true)
	if sim.exchange:
		panel(mid-116,70,232,26,DEEP)
		var status := "SQUAD CONCEALED" if game.shown_concealed else "SQUAD EXPOSED"
		if game.current.has("center") and game.current.type=="contact": status = "CONTACT   /   TAKING COVER"
		text_at(status,mid,89,16,TEAL if game.shown_concealed else WARNING,true,1)
	for i in 4:
		var key:String = ["left","right","help","pause"][i]
		var bx := w-230+52*i
		zone(key,bx,24,47,44)
		panel(bx,24,47,44,Color("364246") if key==active else PANEL,6)
		icon(key,bx+23,46,WHITE)
	for i in game.log_lines.size():
		var line:Array = game.log_lines[i]
		if game.clock-line[1]>5: continue
		var length:float = BODY.get_string_size(line[0],HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+27
		var x := w-26-length
		panel(x,84+i*32,length,29,Color("0d1519dc"),4)
		text_at(line[0],x+13,104+i*32,16,WHITE)
	var by := h-111
	for i in 4:
		var u:Dictionary = sim.units[i]
		var key := "unit"+str(i)
		var x := 26.0+i*159
		var sel:bool = i==game.selected
		var hp:int = game.shown_hp[i]
		var col := TEAL if hp>0 else RED
		zone(key,x,by,155,86)
		panel(x,by,155,86,Color("25373b") if sel or active==key else PANEL,5)
		portrait(i,Rect2(x+2,by+3,76,80),hp>0)
		rect(x,by,155,2,GOLD if sel else LINE)
		text_at(u.name.to_upper(),x+83,by+27,21,WHITE if hp>0 else SOFT,true)
		text_at(str(i+1),x+148,by+21,14,SOFT,true,2)
		text_at(u.role if hp>0 else "Down",x+83,by+47,15,SOFT)
		for j in 2:
			rect(x+84+j*31,by+56,27,4,GOLD if u.ap>j and hp>0 else Color("415055"))
		if free and hp>0 and u.ap==0 and sim.interaction_cell(i)!=game.INVALID:
			rect(x+2,by+3,41,19,GOLD)
			text_at("FREE",x+22,by+18,15,NAVY,true,1)
		if u.reactions>0:
			rect(x+2,by+3,48,20,NAVY)
			icon("overwatch",x+15,by+13,TEAL,.76)
			text_at("×"+str(u.reactions),x+28,by+18,15,TEAL,true)
		for j in u.max_hp:
			var bw:float = 60.0/u.max_hp
			rect(x+84+j*bw,by+67,bw-1.2,6,col if hp>j else Color("415463"))
		if game.Layout.upstairs(u.pos):
			rect(x+46,by+61,29,22,NAVY)
			text_at("2F",x+60,by+78,16,GOLD,true,1)
		if sim.carrier==i:
			rect(x+2,by+61,25,22,NAVY)
			icon("case",x+14,by+71,GOLD,.78)
		if not boarding.is_empty() and hp>0 and u.pos in sim.exits:
			rect(x+49,by+61,26,22,NAVY)
			icon(symbol,x+62,by+71,TEAL,.78)
	var nearby:Vector2i = game.nearest_action() if free else game.INVALID
	var interaction:Dictionary = sim.preview(game.selected,"interact",nearby) if nearby!=game.INVALID else {}
	var label_use := "Interact"
	var icon_use := "radio" if sim.exchange and sim.mission=="relay" else "Medic" if sim.exchange and sim.mission=="clear" else "interact"
	if not interaction.is_empty():
		if sim.exchange and sim.using_stairs(nearby):
			label_use = "Descend" if game.upper_view else "Ascend"
			icon_use = "move"
		elif sim.exchange and nearby in sim.supplies:
			label_use = "Wall kit"
			icon_use = "Medic"
		elif sim.exchange and sim.mission=="relay" and nearby in sim.targets:
			label_use = "Disable"
			icon_use = "radio"
		elif interaction.cost>0:
			label_use = "Crane"
			icon_use = "crane"
		elif sim.carrier==game.selected:
			label_use = "Board"
			icon_use = "ferry"
		else:
			label_use = "Recover"
	var arda:bool = unit.id==1
	var departing:bool = boarding.get("ready",false) and free
	var total := ACTIONS.size() - int(arda) - int(departing)
	var stride := minf(115.0,floorf((w-898.0)/total))
	var start := floorf((658+w-199-stride*total+5)*.5)
	var width := stride-5
	var x_action := start
	var watch:Dictionary = sim.preview(unit.id,"overwatch",unit.pos)
	for i in ACTIONS.size():
		var key:String = ACTIONS[i]
		if key=="special" and arda: continue
		if key=="interact" and departing: continue
		var label:String = ["Move","Attack",game.SPECIAL[unit.role],"Grenade","Overwatch",label_use][i]
		var x := x_action
		x_action += stride
		var available:bool = free and unit.ap>0
		if key=="special": available = available and unit.special_round!=sim.round_no
		if key=="grenade": available = available and unit.grenades>0
		if key=="interact": available = not interaction.is_empty()
		var sel:bool = available and game.mode==key
		var fg := TEAL if sel else (WHITE if available else Color("87908f"))
		var bg := Color("314349") if sel else (Color("334246") if available and active==key else PANEL)
		if key=="interact" and available:
			bg = GOLD
			fg = NAVY
		zone(key,x,by,width,86)
		panel(x,by,width,86,bg,5)
		if sel: rect(x,by,width,2,TEAL)
		text_at("R / O" if key=="overwatch" and arda else HOTKEYS[i],x+width-8,by+17,13,fg,true,2)
		if key=="grenade":
			text_at("×%d" % unit.grenades,x+9,by+19,16,GOLD if available else fg,true)
		if key=="overwatch" and watch.get("reactions",0)==2:
			text_at("×2",x+9,by+19,16,GOLD,true)
		icon(icon_use if key=="interact" else key,x+width*.5,by+26,fg,.93)
		text_at(label.to_upper(),x+width*.5,by+57,17 if label.length()>=9 else 19,fg,true,1)
		var final_action:bool = key in ["attack","grenade","overwatch"]
		var cost_label := "ENDS TURN" if final_action else "1 AP"
		if key=="interact": cost_label = "" if interaction.is_empty() else ("FREE" if interaction.cost==0 else "1 AP")
		text_at(cost_label,x+width*.5,by+76,14,GOLD if available and final_action else fg,true,1)
	var end_x := w-199
	zone("end",end_x,by,173,86)
	var emphasis:bool = free and (not departing or active=="end")
	panel(end_x,by,173,86,(WHITE if active=="end" else GOLD) if emphasis else PANEL)
	text_at("END TURN" if free else ("RESOLVING" if mine else "ENEMY"),end_x+86,by+42,25,NAVY if emphasis else WHITE,true,1)
	text_at("ENTER" if free else "WAIT",end_x+86,by+65,16,NAVY if emphasis else SOFT,true,1)
	if free: hint(unit,interaction)

func hint(u:Dictionary,interaction:Dictionary):
	var tips:Dictionary = {
		"left":"Q    Rotate left", "right":"E    Rotate right", "pause":"Esc    Pause and save",
		"objective":"C    Center the objective", "help":"H    Field guide",
		"crane":"Shift the container from the crane controls.",
		"waypoint":"Locate your objective or interact when in reach.",
		"end":"Enter    End the squad turn", "move":"Click a tile to move. Cyan costs 1 AP, gold costs 2 AP.",
		"attack":"F    Target an opponent or cover. Firing ends %s’s turn." % u.name,
		"special":"R    "+NOTES[u.role],
		"overwatch":"O    %s    •    Ends %s’s turn" % [NOTES.Rifleman if u.id==1 else "Fire once at a moving enemy within %d tiles." % game.sim.weapon_range,u.name],
		"grenade":"G    Ends %s’s turn    •    2 damage to units, 1 to cover" % u.name if u.grenades>0 else "Grenade spent for this mission.",
		"interact":"Space    Take the case or board free before firing, throwing or guarding. The crane costs 1 AP."
	}
	if game.sim.exchange:
		tips.ferry = "Space    "+game.sim.departure()+"    •    Free"
		tips.move = "Move    •    Cyan 1 AP    •    Gold 2 AP    •    Coral means guard sight    •    Hold Ctrl to go direct" if game.sim.concealed else tips.move
		tips.grenade = "G    %d tiles    •    2–4 per target    •    Noise 16    •    Ends turn" % game.sim.throw_range if u.grenades>0 else "Grenade spent for this mission."
		tips.attack += "    •    Range %d    •    Noise %d" % [game.sim.weapon_range,game.sim.gun_radius(u.id)]
		tips.interact = "Space    Case and departure free    •    Kit or crane 1 AP" if game.sim.mission=="case" else "Space    Disable a relay or use a kit or crane for 1 AP" if game.sim.mission=="relay" else "Space    Use an adjacent kit or crane for 1 AP"
		if not interaction.is_empty() and game.sim.using_stairs(game.nearest_action()):
			tips.interact = "Space    "+interaction.text+"    •    1 AP"
	var line:String = tips.get(active,"")
	if active.begins_with("unit"):
		var a:Dictionary = game.sim.units[int(active[-1])]
		line = "%s    /    %s    /    %d of %d HP    /    %s" % [a.name,a.role,a.hp,a.max_hp,NOTES[a.role]]
	if active=="" and game.mode!="move":
		line = tips[game.mode]+"    •    Right click to cancel"
	var color := WHITE
	var background := DEEP
	if game.prediction.get("friendly",false):
		var confirming:bool = game.confirm_cell==game.hover
		var warning := "CIVILIAN RISK" if game.prediction.get("bystanders",0)>0 else "FRIENDLY FIRE"
		line = warning+"    •    "+("Click the same tile again to confirm. Right-click to cancel." if confirming else "Blast danger. Click to review or choose another tile.")
		color = WARNING
		background = Color("311b18")
	elif not interaction.is_empty() and interaction.cost==0 and (active=="interact" or line==""):
		line = "FREE    •    Space to board the ferry" if game.sim.carrier==u.id else "FREE    •    Space to recover the case"
		color = GOLD
	elif game.sim.exchange and game.sim.boarding().ready and line=="":
		line = tips.ferry
		color = GOLD
	elif line=="" and u.ap==0:
		line = ("%s’s turn is over. " % u.name if u.finished else "")+"Press Tab to select a soldier with actions left."
	if line=="": return
	var length := BODY.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+32
	panel(mid-length*.5,h-158,length,35,background,5)
	text_at(line,mid,h-134,17,color,false,1)

func cover_icon(at:Vector2, level:int, tint:Color, scale_by:float, flank:=false):
	if level==0 and not flank:
		var diamond := [[0,-9],[8,0],[0,9],[-8,0],[0,-9]]
		poly(at,diamond,NAVY,scale_by,false,5)
		poly(at,diamond,tint,scale_by,false,2)
		return
	var outline := [[0,-10],[10,-7],[9,2],[6,7],[0,11],[-6,7],[-9,2],[-10,-7],[0,-10]]
	poly(at,outline,NAVY,scale_by,false,5)
	poly(at,outline,NAVY,scale_by,true)
	poly(at,outline,tint,scale_by,false,2)
	var fill := [[7,1],[5,5],[0,8],[-5,5],[-7,1]]
	if level==2 or flank: fill.append_array([[-7,-5],[0,-7],[7,-5]])
	poly(at,fill,tint,scale_by,true)
	if flank: poly(at,[[3,-12],[-2,0],[2,0],[-3,12]],NAVY,scale_by,false,3.2)

func target_results() -> Dictionary:
	if not game.ready_for_orders() or game.button!="": return {}
	if not game.route.is_empty(): return game.forecast
	if game.chosen!="attack" or game.hover not in game.sim.visible: return {}
	var id:int = game.sim.unit_at(game.hover)
	if id<0 or game.sim.units[id].team==0 or game.prediction.is_empty(): return {}
	return {id:game.prediction}

func place_tag(anchor:Vector2, extent:Vector2, safe:Rect2, occupied:Array[Rect2]) -> Rect2:
	var start := anchor-Vector2(extent.x*.5,extent.y+7)
	start = start.clamp(safe.position,safe.end-extent)
	# Keep the horizontal alignment when possible, then fan out around crowded bars.
	for row in [0,-1,-2,1,2,-3,3,-4,4]:
		for column in [0,1,-1,2,-2,3,-3]:
			var pos := start+Vector2(column*(extent.x+6),row*(extent.y+5))
			var box := Rect2(pos,extent)
			if safe.encloses(box) and not occupied.any(func(area:Rect2):return area.intersects(box)):
				return box
	return Rect2(start,extent)

func damage_labels():
	var occupied:Array[Rect2] = []
	for key in zones:
		if key.begins_with("badge"): occupied.append(zones[key].grow(2))
	var safe := Rect2(8,100,w-16,h-234)
	for m in game.messages:
		var px:Vector2 = game.project(m.at)
		if not safe.grow(40).has_point(px): continue
		var width := TITLE.get_string_size(m.text,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x+9
		var box := place_tag(px-Vector2(0,26),Vector2(width,32),safe,occupied)
		occupied.append(box)
		var x := box.get_center().x
		var y:float = box.end.y-6.-m.age*32
		text_at(m.text,x+2,y+2,30,NAVY,true,1)
		text_at(m.text,x,y,30,m.color,true,1)

func forecast_labels():
	# Informational only, never register a mouse zone or change visibility.
	var safe := Rect2(10,76,w-20,h-245)
	var extra := 53 if game.sim.exchange and game.sim.carrier>=0 else 0
	var occupied:Array[Rect2] = [tile_panel.grow(5),Rect2(23,22,329,82+extra),Rect2(mid-118,22,236,76)]
	if not game.radio.active.is_empty(): occupied.append(Rect2(22,105+extra,330,98))
	if game.toast_time>0: occupied.append(toast_bounds().grow(5))
	if not game.log_lines.is_empty() and game.clock-game.log_lines[0][1]<5:
		occupied.append(Rect2(w-380,80,365,97))
	for key in zones:
		if key.begins_with("badge") or key=="waypoint" or key=="crane":
			occupied.append(zones[key].grow(3))
	for risk in ["spotted","exposure"]:
		if game.prediction.has(risk):
			var at:Vector2 = game.project(game.point(game.prediction[risk]))
			occupied.append(Rect2(at-Vector2(16,16),Vector2(32,32)))
	for id in targets:
		var u:Dictionary = game.sim.units[id]
		if u.hp<=0 or not game.on_floor(u.pos) or u.pos not in game.sim.visible: continue
		var result:Dictionary = targets[id]
		var corner:bool = result.get("target_lean",Vector2i.ZERO)!=Vector2i.ZERO or result.get("lean",Vector2i.ZERO)!=Vector2i.ZERO
		var valid:bool = result.chance>0
		var flank:bool = result.get("flanked",false)
		var tint := FLANK if flank else (Color.WHITE if valid else SOFT)
		var label:String = "%d%%" % result.chance if valid else result.text
		var point:Vector2 = game.project(game.crew[id].position)
		var bar:Rect2 = zones.get("badge"+str(id),Rect2(point,Vector2.ZERO))
		var anchor := Vector2(bar.get_center().x,bar.position.y)
		var edge := not safe.has_point(anchor)
		if edge:
			label = game.sim.label_for(u).to_upper()+"   "+label
			var ray := anchor-safe.get_center()
			anchor = safe.get_center()+ray/(2.*maxf(absf(ray.x)/safe.size.x,absf(ray.y)/safe.size.y))
		var wide:bool = game.sim.exchange and game.zoom>=24
		var size := 27 if valid and not edge and not wide else 19
		var width := ceilf(TITLE.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x)+22
		if corner: width+=17
		if valid: width+=28
		if edge: width+=24
		var box := place_tag(anchor,Vector2(width,38 if valid and not wide else 31),safe,occupied)
		occupied.append(box.grow(4))
		var center := box.get_center()
		if not edge:
			draw_line(center,anchor,NAVY,4,true)
			draw_line(center,anchor,tint,1.5,true)
		var x := box.position.x
		var y := box.position.y
		panel(x-2,y-2,width+4,box.size.y+4,NAVY,7)
		panel(x,y,width,box.size.y,Color("382e10") if flank else DEEP,6)
		rect(x,y,width,2,tint)
		x+=11
		if edge:
			var d := (point-center).normalized()
			var tip := Vector2(x+8,center.y)+d*8
			draw_colored_polygon(PackedVector2Array([tip,tip-d*14+d.orthogonal()*7,tip-d*14-d.orthogonal()*7]),tint)
			x+=24
		if valid:
			cover_icon(Vector2(x+9,center.y),result.cover,tint,.92,flank)
			x+=28
		if corner:
			poly(Vector2(x,center.y),[[1,6],[1,-5],[11,-5],[7,-9],[11,-5],[7,-1]],tint,1)
			x+=17
		text_at(label,x,center.y+size*.36,size,tint,true)

func unit_ring(u:Dictionary):
	var affected:bool = u.id in game.prediction.get("victims",[])
	var flank:bool = targets.get(u.id,{}).get("flanked",false)
	if u.team==1:
		foot_ring(game.project(game.crew[u.id].position),WARNING if affected else RED,false)
		return
	if u.id!=game.selected and game.hover!=u.pos and not affected and not flank: return
	var c := TEAL if u.team==0 else (FLANK if flank else RED)
	var p:Vector2 = game.project(game.crew[u.id].position)
	var sz:float = h/game.zoom
	var ellipse := PackedVector2Array()
	for i in 33: ellipse.append(p+Vector2(cos(i*TAU/32),.68*sin(i*TAU/32))*.45*sz)
	draw_polyline(ellipse,NAVY,5,true)
	draw_polyline(ellipse,WARNING if affected else c,2.5,true)

func badge(u: Dictionary):
	# A barrel pointing upscreen can cross the shooter's own nameplate.
	if game.current.get("type")=="attack" and game.current.id==u.id: return
	var b:Node3D = game.crew[u.id]
	var p:Vector2 = game.project(b.position)
	if not Rect2(-40,-40,w+80,h+80).has_point(p): return
	if u.team==1:
		if game.sim.exchange: guard_badge(u,b.position)
		else:
			# Keep a model-sized target for the legacy controller.
			if game.mode=="attack" or game.mode=="move":
				var height := clampf(h/game.zoom*.78,12.,46.)
				zone("badge"+str(u.id),p.x-7,p.y-height,14,height)
			if u.reactions>0: icon("overwatch",p.x,p.y-32,GOLD,.72)
			if inspecting(b.position,u.pos) or u.id in game.prediction.get("victims",[]):
				var label:String = ("Officer • " if game.sim.officer(u.id) else "")+u.role+" • %d HP"%game.shown_hp[u.id]
				if u.id in game.prediction.get("victims",[]): label += "  −%d"%mini(u.hp,game.prediction.damage)
				observation(b.position,label,WHITE)
		return
	var id:int = u.id
	var target:bool = game.hover==u.pos
	var sel:bool = id==game.selected
	var c := TEAL if u.team==0 else RED
	var officer:bool = game.sim.officer(id)
	var marked:bool = u.team==0 and game.sim.known_mark(id)
	var affected:bool = id in game.prediction.get("victims",[])
	var top:Vector2 = game.project(b.position+Vector3.UP*1.33)
	var x := floorf(top.x)
	var y := floorf(top.y)-7
	var bw := 45.0 if game.zoom<22 else 31.0
	# The area preview must never change the tile under the mouse by
	# expanding a nearby health bar or adding a projected damage label.
	if game.mode!="grenade": zone("badge"+str(id),x-bw/2-3,y-5,bw+6,12)
	rect(x-bw/2-2,y-4,bw+4,10,NAVY)
	var gap:float = bw/u.max_hp
	for i in u.max_hp:
		var left := roundf(x-bw/2+i*gap)
		var right := roundf(x-bw/2+(i+1)*gap)
		rect(left,y-2,right-left-1,5,c if i<game.shown_hp[id] else Color("57616a"))
	if officer:
		icon("Rifleman",x-bw*.5-12,y,GOLD,.74)
	if marked:
		draw_circle(Vector2(x+bw*.5+12,y),11,NAVY)
		icon("attack",x+bw*.5+12,y,RED,.77)
	if sel or target or affected or marked or officer or u.reactions>0 or game.sim.carrier==id:
		var s:String = game.sim.label_for(u).to_upper()
		if officer: s = "OFFICER  " + s
		if marked: s += "   MARKED"
		if affected:
			var damage:int = game.prediction.damage
			var maximum := damage
			if game.sim.exchange:
				damage = 0
				maximum = 0
				for blast in game.prediction.blasts:
					if u.pos in blast.area:
						damage += blast.damage
						maximum += blast.maximum
			s += "   −%d" % mini(u.hp,damage)
			if mini(u.hp,maximum)>damage: s += "–%d" % mini(u.hp,maximum)
		if u.reactions>0: s += "   WATCH ×%d" % u.reactions
		if game.sim.carrier==id: s += "   +"
		var length := TITLE.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+14
		if game.mode!="grenade": zone("badge"+str(id),x-maxf(bw,length)/2-3,y-23,maxf(bw,length)+6,30)
		rect(x-length*.5,y-23,length,20,Color("381d19") if affected else NAVY)
		text_at(s,x,y-8,15,WARNING if affected or marked else (GOLD if officer else c),true,1)

func marker(cell:Vector2i,kind:String,c:Color,key:="waypoint"):
	var p:Vector2 = game.project(game.point(cell)+Vector3.UP*1.4)
	p.y -= 22+sin(game.clock*2.5)*2
	if game.sim.exchange and kind in ["ferry","move"]:
		# Keep every ramp tile and portrait clickable as the squad arrives.
		for exit in game.sim.exits:
			var top:Vector2 = game.project(game.point(exit)+Vector3.UP*1.4)
			p.y = minf(p.y,top.y-60)
	var pinned := Vector2(clampf(p.x,34,w-34),clampf(p.y,125 if game.sim.exchange else 103,h-151))
	if kind=="crane" and (p!=pinned or game.upper_view): return
	if p!=pinned:
		var d := (p-pinned).normalized()
		draw_line(pinned,pinned+d*29,c,4,true)
	p = pinned
	if key=="relay2" and zones.has("waypoint"):
		var other:Vector2 = zones.waypoint.get_center()
		if p.distance_to(other)<53.: p.x = other.x+(55 if other.x<mid else -55)
	zone("crane" if kind=="crane" else key,p.x-20,p.y-20,40,40)
	poly(p,[[0,-24],[24,0],[0,24],[-24,0]],NAVY,1,true)
	poly(p,[[0,-22],[22,0],[0,22],[-22,0],[0,-22]],c,1,false,2)
	icon(kind,p.x,p.y,c,.84)
	if not game.on_floor(cell):
		panel(p.x-32,p.y+23,64,18,NAVY,3)
		text_at("GROUND" if game.upper_view else "UPPER",p.x,p.y+37,13,GOLD,true,1)

func impact():
	var e:Dictionary = game.current
	if "muzzle" not in e or "destination" not in e: return
	var t:float = (game.elapsed/game.duration-.28)/.08
	if t>4.: return
	var a:Vector2 = game.project(e.muzzle)
	var b:Vector2 = game.project(e.destination)
	var c := GOLD if game.sim.units[e.id].team==0 else RED
	if t<1.45:
		var energy := 1.-t/1.45
		var aim := (b-a).normalized()
		var side := aim.orthogonal()
		draw_circle(a,6.*energy,Color(GOLD,energy*.55))
		draw_line(a-side*7.*energy,a+side*7.*energy,Color(GOLD,energy),2.,true)
		draw_line(a-aim*3.,a+aim*13.*energy,Color("fff4cb"),3.5*energy,true)
		var start := a.lerp(b,clampf(t-.46,0.,1.))
		var tip := a.lerp(b,minf(1.,.23+.96*t))
		draw_line(start,tip,Color(c,.35),4.5,true)
		draw_line(start,tip,Color("fff3c3"),1.5,true)
	if t>=1. and e.hit:
		var age := (t-1.)/3.
		for i in 7:
			var axis := Vector2.from_angle(2.4*i)*((13.+i*2.)*sqrt(age))
			var fall := Vector2.DOWN*age*age*12.
			draw_line(b+axis*.49+fall,b+axis+fall,Color(c,1.-age),2.,true)

func tile_shape(center:Vector3) -> PackedVector2Array:
	var verts := PackedVector2Array()
	for v in [Vector3(-.5,0,-.5),Vector3(.5,0,-.5),Vector3(.5,0,.5),Vector3(-.5,0,.5),Vector3(-.5,0,-.5)]:
		verts.append(game.project(v+center))
	return verts

func area_hint(info:Dictionary):
	for cell in info.area:
		if cell not in game.sim.visible: continue
		var at:Vector3 = game.point(cell)
		var corners := tile_shape(at)
		var prop:bool = game.sim._has_prop(cell) if game.sim.exchange else cell in info.objects
		var color := AMBER if prop else WARNING
		draw_colored_polygon(corners.slice(0,4),Color(color,.27 if prop else .16))
		draw_polyline(corners,Color(color,.82),1.5,true)
		if prop:
			var p:Vector2 = game.project(at+Vector3.UP*.46)
			panel(p.x-14,p.y-11,28,22,DEEP,4)
			var label := "−1"
			if game.sim.exchange and game.sim.props[cell].kind!="wall": label = "×"
			text_at(label,p.x,p.y+6,16,AMBER,true,1)

func hint_bounds(at:Vector2, width:float, side:float) -> Rect2:
	# Keep the route cost and AP count clear of soldiers and their badges.
	var bodies:Array[Rect2] = []
	if not game.radio.active.is_empty(): bodies.append(Rect2(22,105,330,98))
	for body in game.crew:
		if not body.visible: continue
		var p:Vector2 = game.project(body.position)
		var height:float = 1.0*h/game.zoom+38
		var half:float = maxf(32,h/game.zoom*.38)
		bodies.append(Rect2(p.x-half,p.y-height,half*2,height+10))
	var preferred := Rect2()
	var fewest := 100
	for y in [at.y+17,at.y-52,at.y+58,at.y-93]:
		for x in [at.x+side,at.x-side-width]:
			if x<10 or x+width>w-10: continue
			var box := Rect2(x,clampf(y,138 if game.toast_time>0 else 104,h-203),width,34)
			var overlaps := 0
			for region in bodies:
				if region.intersects(box): overlaps+=1
			if overlaps==0: return box
			if overlaps<fewest:
				fewest = overlaps
				preferred = box
	return preferred

func route_warnings():
	# Draw on top of health bars and forecast lines at every rotation.
	var info:Dictionary = game.prediction
	if info.has("spotted"):
		var alert:Vector2 = game.project(game.point(info.spotted))
		draw_circle(alert,13,NAVY)
		draw_arc(alert,12,0,TAU,26,WARNING,2,true)
		text_at("!",alert.x,alert.y+7,20,GOLD,true,1)
	if info.has("exposure"):
		var marked:Vector2 = game.project(game.point(info.exposure))
		if info.get("spotted",game.INVALID)==info.exposure: marked.x += 28
		draw_circle(marked,14,NAVY)
		icon("overwatch",marked.x,marked.y,RED,.88)

func tile_hint():
	var p: Vector3 = game.point(game.hover)
	var at:Vector2 = game.project(p)
	var info:Dictionary = game.prediction
	if info.is_empty(): return
	var c := WHITE if info.ok else WARNING
	if info.ok and game.chosen=="attack": c = RED
	if info.ok and info.has("area"):
		area_hint(info)
		c = WARNING if info.friendly else AMBER
	var verts := tile_shape(p)
	draw_colored_polygon(verts.slice(0,4),Color(c,.135))
	draw_polyline(verts,c,2,true)
	var points := PackedVector2Array()
	for tile in game.route:
		if tile not in game.sim.explored: break
		points.append(game.project(game.point(tile)))
	if points.size()>1:
		draw_polyline(points,Color("0e2235a3"),5,true)
		draw_polyline(points,WHITE,2,true)
		for pt in points: draw_circle(pt,3.5,WHITE)
		for direction in [Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]:
			if game.hover+direction not in game.sim.visible: continue
			var level:int = game.sim.cover(game.hover,game.hover+direction)
			if level>0:
				var shield:Vector2 = game.project(p+game.point(direction)*.56+Vector3.UP*.09)
				cover_icon(shield,level,TEAL,clampf(h/game.zoom*.023,.76,1.15))
	if not info.ok and game.mode=="move" and game.chosen!="attack": return
	if not info.ok and not targets.is_empty(): return
	var line:String = info.text
	if game.sim.exchange and game.hover in game.sim.stairs and game.chosen=="move":
		line = "Stairs "+("down" if game.upper_view else "up")+"    •    "+line
	if info.ok and game.chosen=="grenade":
		line = "Grenade    %d–%d DMG" % [info.damage,info.maximum] if game.sim.exchange else "Grenade    %d DMG    −1 cover" % info.damage
	elif info.chance>0:
		if targets.is_empty(): line += "    %d%%" % info.chance
		line += "    %d DMG" % info.damage
		if info.get("lean",Vector2i.ZERO)!=Vector2i.ZERO or info.get("target_lean",Vector2i.ZERO)!=Vector2i.ZERO: line += "    Corner"
	if info.has("stray"): line += "    Miss → "+game.sim.props[info.stray].kind
	if info.has("noise"): line += "    Noise %d" % info.noise
	if info.get("delayed",false): line += "    Burn • 1 turn"
	if info.has("blasts") and info.blasts.size()>int(game.chosen=="grenade"):
		line += "    Blast ×%d • Noise 20" % (info.blasts.size()-int(game.chosen=="grenade"))
	if info.get("ends_turn",false):
		line += "    •    Ends %s’s turn" % game.sim.units[game.selected].name
	elif info.cost>0: line += "    %d AP" % info.cost
	elif info.ok and game.chosen=="interact":
		line += "    FREE"
		c = GOLD
	if info.ok and not game.route.is_empty():
		if info.get("quiet",false): line += "    •    Quiet route   [Ctrl] Direct"
		if info.has("spotted"):
			line += "    •    In guard sight"
			c = WARNING
		if info.has("exposure"):
			line += "    •    Overwatch risk"
			c = WARNING
		var remaining:int = game.sim.units[game.selected].ap-info.cost
		if remaining==0:
			line += "    •    No AP left to attack"
			c = AMBER
		else:
			line += "    •    %d AP left" % remaining
	var width := BODY.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+27
	var side:float = 1.75*h/game.zoom if game.chosen=="grenade" and info.ok else 39
	tile_panel = hint_bounds(at,width,side)
	var x := tile_panel.position.x
	var y := tile_panel.position.y
	panel(x,y,width,34,NAVY,5)
	text_at(line,x+13,y+23,17,c)
