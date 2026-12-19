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
const ACTIONS = ["move","attack","special","grenade","interact"]
const HOTKEYS = ["","F","R","G","SPACE"]
const AMBER = Color("f5c87b")
const FLANK = Color("ffe042")
var targets := {}
const WARNING = Color("ff987f")
const NOTES = {
	"Scout":"Travel up to 9 steps for 1 AP.",
	"Rifleman":"Spend remaining AP to react to enemy movement.",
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
	for i in 156:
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
		var length_px := BODY.get_string_size(game.toast,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+38
		var y:float = 94.0 if game.screen=="mission" else h-76
		panel(mid-length_px/2,y,length_px,37,DEEP,6)
		text_at(game.toast,mid,y+25,17,WHITE,false,1)
	if game.show_fps and game.screen!="benchmark":
		rect(w-94,h-24,94,24,NAVY)
		text_at("%d FPS" % Engine.get_frames_per_second(),w-45,h-6,16,TEAL,true,1)

func rainfall():
	var drops := PackedVector2Array()
	var t:float = game.clock
	var menu:bool = game.idle_view()
	for i in (rain.size() if menu else 86):
		var s := speeds[i]
		var pt := Vector2(fposmod(rain[i].x-.05*t*s,1.0)*w,fposmod(rain[i].y+.97*t*s,1.0)*h)
		drops.append(pt)
		drops.append(pt+Vector2(-1.1,12)*s*(1 if menu else .69))
	draw_multiline(drops,Color(.84,.91,.96,.12 if menu else .13),1)

func paint_shelter():
	# Keep all four faces in the frame on narrow and ultrawide monitors.
	var image_size := SHELTER.get_size()
	var extent := image_size * minf(w/image_size.x,h/image_size.y)
	var destination := Rect2(w-extent.x,(h-extent.y)*.5,extent.x,extent.y)
	rect(0,0,w,h,Color("0a1115"))
	draw_texture_rect(SHELTER,destination,false)
	draw_texture_rect(gradient,Rect2(0,0,maxf(w*.465,destination.position.x+extent.x*.34),h),false)

func title_screen():
	var x := maxf(58,w*.057)
	var y := cy-241
	mark(x+16,y,.7)
	text_at("5 - C O M    /    T A C T I C A L    O P E R A T I O N S",x+51,y+6,15,SOFT,true)
	text_at("BREAKWATER",x-3,y+111,91,WHITE,true)
	rect(x,y+141,30,2,GOLD)
	text_at("01    /    THE LAST FERRY",x+45,y+149,21,GOLD,true)
	text_at("Recover the case from the customs office.",x,y+193,19)
	text_at("Bring it aboard the last ferry out of port.",x,y+219,19)
	var rows := [["start","DEPLOY SQUAD"],["settings","SETTINGS"],["exit","EXIT"]]
	if game.can_load: rows.insert(1,["load","LOAD CHECKPOINT"])
	for i in rows.size():
		var row:Array = rows[i]
		var sy:float = y+263+i*55
		if i==0:
			menu_row(row[0],row[1],x,sy,293,true)
		else:
			var hot:bool = active==row[0]
			zone(row[0],x,sy,293,50)
			rect(x,sy,293,50,Color("273437dd") if hot else Color("0b1317a2"))
			text_at(row[1],x+18,sy+32,21,GOLD if hot else WHITE,true)
			if hot: icon("next",x+270,sy+25,GOLD,.8)
			rule(x,sy+50,293)
	text_at("F11   FULLSCREEN",x,h-43,17,SOFT,true)
	var badge_width := 112.0+TITLE.get_string_size(game.version,HORIZONTAL_ALIGNMENT_LEFT,-1,28).x
	var left := w-36-badge_width
	panel(left,h-75,badge_width,44,DEEP)
	rect(left,h-75,3,44,GOLD)
	text_at("VERSION",left+18,h-46,18,TEAL,true)
	text_at(game.version,w-54,h-43,28,WHITE,true,2)
	if game.update_tag!="": update_prompt()

func update_prompt():
	var question := "Get version %s from GitHub?" % game.update_tag.trim_prefix("v")
	var width := maxf(410,BODY.get_string_size(question,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x+48)
	var x := w-36-width
	var y := h-256
	panel(x,y,width,167,NAVY,14)
	rect(x,y,width,3,GOLD)
	text_at("UPDATE AVAILABLE",x+22,y+42,28,GOLD,true)
	text_at(question,x+22,y+73,20)
	menu_row("view_update","OPEN GITHUB",x+22,y+94,width-214,true)
	menu_row("later","NOT NOW",x+width-180,y+94,158)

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
			subtitle = "01   /   THE LAST FERRY"
			rows = [["resume","RESUME"],["help","FIELD GUIDE"]]
			if game.ready_for_orders(): rows.append(["checkpoint","SAVE CHECKPOINT"])
			if game.can_load: rows.append(["load","LOAD CHECKPOINT"])
			rows.append_array([["settings","SETTINGS"],["start","RESTART MISSION"],["title","MAIN MENU"]])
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
	text_at("01    /    THE LAST FERRY",x+806,y+58,18,GOLD,true,2)
	var notes = [
		["Mission","Take the case at Customs, then board the ferry with its carrier."],
		["Left click  /  1 – 4","Select an ally by number or click. Click a tile to move."],
		["Tab  /  Shift+Tab","Cycle forward or back through soldiers with actions left."],
		["Movement","Cyan costs 1 AP, gold costs 2. Hover for hit odds from that tile."],
		["Sight","An opening beside full cover allows sight. Fog hides unseen enemies."],
		["F  /  Right click","Target a visible enemy or object in attack mode. Right-click to cancel."],
		["R","Use a class ability once per round. Hover over the button for details."],
		["G","Grenade costs 1 AP. Allies can be hurt. Click again to confirm risk."],
		["Space","Case pickup and ferry boarding are free. The crane costs 1 AP."],
		["End of turn","Turns end automatically once all actions, including free ones, are spent."],
		["WASD  /  Wheel","Pan or zoom. Drag with the middle mouse button to pan."],
		["Q  E  /  V  /  C","Rotate, toggle the roof cutaway, or find your objective."],
		["Enter  /  Esc","End your turn early or pause. F5 saves and F9 loads a checkpoint."]
	]
	for i in notes.size():
		var sy := y+106+i*36
		rule(x+40,sy-24,766)
		text_at(notes[i][0],x+40,sy,19,TEAL,true)
		text_at(notes[i][1],x+201,sy,18)
	for i in 4:
		var sx := x+54+i*186
		cover_icon(Vector2(sx,y+577),[0,1,2,0][i],FLANK if i==3 else TEAL,.9,i==3)
		text_at(["Exposed","Half cover","Full cover","Flanked"][i],sx+20,y+583,18,WHITE,true)
	menu_row("back","BACK",x+40,y+600,766,true)

func radio_panel():
	var msg:Dictionary = game.radio.active
	if msg.is_empty(): return
	var u:Dictionary = game.sim.units[msg.speaker]
	panel(26,109,322,89,PANEL,7)
	rect(26,109,3,89,TEAL)
	portrait(u.id,Rect2(33,115,70,76),true)
	text_at(u.name.to_upper()+"   /   "+u.role.to_upper(),114,133,17,TEAL,true)
	for i in 5:
		var ht := 4.+absf(sin(game.clock*6.+i*.8))*10.
		rect(309+i*5,132-ht,3,ht,TEAL)
	draw_multiline_string(BODY,Vector2(114,157),msg.text,HORIZONTAL_ALIGNMENT_LEFT,224,16,2,WHITE)
	rect(114,190,218*game.radio.remaining/3.6,2,Color(TEAL,.52))

func mission():
	var sim = game.sim
	var unit:Dictionary = sim.units[game.selected]
	var free:bool = game.ready_for_orders()
	tile_panel = Rect2()
	targets = target_results()
	if free and game.hover!=game.INVALID and game.button=="":
		tile_hint()
	if game.current.get("type")=="attack" and game.current.has("played"):
		impact()
	for u in sim.units:
		if game.shown_hp[u.id]>0 and game.crew[u.id].visible: unit_ring(u)
	for u in sim.units:
		if game.shown_hp[u.id]>0 and game.crew[u.id].visible: badge(u)
	marker(game.objective(),"case" if sim.carrier==-1 else "ferry",GOLD)
	if sim.crane_cell in sim.explored: marker(sim.crane_cell,"crane",TEAL)
	if not targets.is_empty():
		forecast_labels()
	for m in game.messages:
		var px:Vector2 = game.project(m.at)
		var yy:float = px.y-m.age*46
		text_at(m.text,px.x+2,yy+2,30,NAVY,true,1)
		text_at(m.text,px.x,yy,30,m.color,true,1)
	# Pin current objective and controls to opposite edges.
	zone("objective",26,24,322,76)
	panel(26,24,322,76,Color("303d41") if active=="objective" else PANEL)
	rect(26,24,4,76,GOLD)
	icon("case" if sim.carrier==-1 else "ferry",62,63,GOLD,1.2)
	text_at("THE LAST FERRY     /     0"+("1" if sim.carrier==-1 else "2"),95,52,16,GOLD,true)
	text_at("Recover the case" if sim.carrier==-1 else "Extract by ferry",94,82,25,WHITE,true)
	radio_panel()
	var mine:bool = sim.team==0
	panel(mid-116,24,232,44)
	text_at("ROUND %02d" % sim.round_no,mid-98,53,19,WHITE,true)
	rect(mid-12,35,1,22,LINE)
	text_at("YOUR TURN" if mine else "ENEMY TURN",mid+10,53,19,TEAL if mine else RED,true)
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
		for j in u.max_hp:
			var bw:float = 60.0/u.max_hp
			rect(x+84+j*bw,by+67,bw-1.2,6,col if hp>j else Color("415463"))
		if sim.carrier==i:
			rect(x+2,by+61,25,22,NAVY)
			icon("case",x+14,by+71,GOLD,.78)
	var nearby:Vector2i = game.nearest_action() if free else game.INVALID
	var interaction:Dictionary = sim.preview(game.selected,"interact",nearby) if nearby!=game.INVALID else {}
	var label_use := "Interact"
	var icon_use := "interact"
	if not interaction.is_empty():
		if interaction.cost>0:
			label_use = "Crane"
			icon_use = "crane"
		elif sim.carrier==game.selected:
			label_use = "Board"
			icon_use = "ferry"
		else:
			label_use = "Recover"
	var stride := minf(115.0,floorf((w-898.0)/ACTIONS.size()))
	var start := floorf((658+w-199-stride*ACTIONS.size()+5)*.5)
	var width := stride-5
	for i in ACTIONS.size():
		var key:String = ACTIONS[i]
		var label:String = ["Move","Attack",game.SPECIAL[unit.role],"Grenade",label_use][i]
		var x := start+stride*i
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
		text_at(HOTKEYS[i],x+width-9,by+18,13,fg,true,2)
		if key=="grenade":
			text_at("×%d" % unit.grenades,x+9,by+19,16,GOLD if available else fg,true)
		if key=="interact" and available:
			text_at("FREE" if interaction.cost==0 else "1 AP",x+8,by+18,14,NAVY,true)
		icon(icon_use if key=="interact" else key,x+width*.5,by+34,fg,1.05)
		text_at(label.to_upper(),x+width*.5,by+70,19,fg,true,1)
	var end_x := w-199
	zone("end",end_x,by,173,86)
	panel(end_x,by,173,86,(WHITE if active=="end" else GOLD) if free else PANEL)
	text_at("END TURN" if free else ("RESOLVING" if mine else "ENEMY"),end_x+86,by+42,25,NAVY if free else WHITE,true,1)
	text_at("ENTER" if free else "WAIT",end_x+86,by+65,16,NAVY if free else SOFT,true,1)
	if free: hint(unit,interaction)

func hint(u:Dictionary,interaction:Dictionary):
	var tips:Dictionary = {
		"left":"Q    Rotate left", "right":"E    Rotate right", "pause":"Esc    Pause and save",
		"objective":"C    Center the objective", "help":"H    Field guide",
		"crane":"Shift the container from the crane controls.",
		"waypoint":"Locate your objective or interact when in reach.",
		"end":"Enter    End the squad turn", "move":"Click a tile to move. Cyan costs 1 AP, gold costs 2 AP.",
		"attack":"F    Target a visible opponent or destructible object.",
		"special":"R    "+NOTES[u.role],
		"grenade":"G    Select a visible tile    •    1 AP    •    2 damage to units, 1 to cover" if u.grenades>0 else "Grenade spent for this mission.",
		"interact":"Space    Case pickup and ferry boarding are free. The crane costs 1 AP."
	}
	var line:String = tips.get(active,"")
	if active.begins_with("unit"):
		var a:Dictionary = game.sim.units[int(active[-1])]
		line = "%s    /    %s    /    %d of %d HP    /    %s" % [a.name,a.role,a.hp,a.max_hp,NOTES[a.role]]
	if active=="" and game.mode!="move":
		line = tips[game.mode]+"    •    Right click to cancel"
	var color := WHITE
	var background := DEEP
	if game.mode=="grenade" and game.prediction.get("friendly",false):
		var confirming:bool = game.confirm_cell==game.hover
		line = "FRIENDLY FIRE    •    " + ("Click the same tile again to confirm. Right-click to cancel." if confirming else "Allies will take damage. Choose another tile or click to review.")
		color = WARNING
		background = Color("311b18")
	elif not interaction.is_empty() and interaction.cost==0 and (active=="interact" or line==""):
		line = "FREE    •    Space to board the ferry" if game.sim.carrier==u.id else "FREE    •    Space to recover the case"
		color = GOLD
	elif line=="" and u.ap==0:
		line = "Press Tab to select a soldier with actions left."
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

func forecast_labels():
	# Informational only, never register a mouse zone or change visibility.
	var safe := Rect2(10,76,w-20,h-245)
	var occupied:Array[Rect2] = [tile_panel.grow(5),Rect2(23,22,329,82)]
	if not game.radio.active.is_empty(): occupied.append(Rect2(22,105,330,98))
	if game.toast_time>0: occupied.append(Rect2(mid-264,89,528,46))
	if not game.log_lines.is_empty() and game.clock-game.log_lines[0][1]<5:
		occupied.append(Rect2(w-380,80,365,97))
	for key in zones:
		if key.begins_with("badge") or key=="waypoint" or key=="crane":
			occupied.append(zones[key].grow(3))
	for id in targets:
		var u:Dictionary = game.sim.units[id]
		if u.hp<=0 or u.pos not in game.sim.visible: continue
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
			label = u.name.to_upper()+"   "+label
			var ray := anchor-safe.get_center()
			anchor = safe.get_center()+ray/(2.*maxf(absf(ray.x)/safe.size.x,absf(ray.y)/safe.size.y))
		var size := 27 if valid and not edge else 19
		var width := ceilf(TITLE.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x)+22
		if corner: width+=17
		if valid: width+=28
		if edge: width+=24
		var box := place_tag(anchor,Vector2(width,38 if valid else 31),safe,occupied)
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
	var affected:bool = game.chosen=="grenade" and u.id in game.prediction.get("victims",[])
	var flank:bool = targets.get(u.id,{}).get("flanked",false)
	if u.id!=game.selected and game.hover!=u.pos and not affected and not flank: return
	var c := TEAL if u.team==0 else (FLANK if flank else RED)
	var p:Vector2 = game.project(game.crew[u.id].position)
	var sz:float = h/game.zoom
	var ellipse := PackedVector2Array()
	for i in 33: ellipse.append(p+Vector2(cos(i*TAU/32),.68*sin(i*TAU/32))*.45*sz)
	draw_polyline(ellipse,NAVY,5,true)
	draw_polyline(ellipse,WARNING if affected else c,2.5,true)

func badge(u: Dictionary):
	var b:Node3D = game.crew[u.id]
	var p:Vector2 = game.project(b.position)
	if not Rect2(-40,-40,w+80,h+80).has_point(p): return
	var id:int = u.id
	var target:bool = game.hover==u.pos
	var sel:bool = id==game.selected
	var c := TEAL if u.team==0 else RED
	var affected:bool = game.chosen=="grenade" and id in game.prediction.get("victims",[])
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
	if sel or target or affected or u.reserve or game.sim.carrier==id:
		var s:String = u.name.to_upper()
		if affected: s += "   −%d" % mini(u.hp,game.prediction.damage)
		if u.reserve: s += "   R"
		if game.sim.carrier==id: s += "   +"
		var length := TITLE.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+14
		if game.mode!="grenade": zone("badge"+str(id),x-maxf(bw,length)/2-3,y-23,maxf(bw,length)+6,30)
		rect(x-length*.5,y-23,length,20,Color("381d19") if affected else NAVY)
		text_at(s,x,y-8,15,WARNING if affected else c,true,1)

func marker(cell:Vector2i,kind:String,c:Color):
	var p:Vector2 = game.project(game.point(cell)+Vector3.UP*1.4)
	p.y -= 22+sin(game.clock*2.5)*2
	var pinned := Vector2(clampf(p.x,34,w-34),clampf(p.y,103,h-151))
	if kind=="crane" and p!=pinned: return
	if p!=pinned:
		var d := (p-pinned).normalized()
		draw_line(pinned,pinned+d*29,c,4,true)
	p = pinned
	zone("crane" if kind=="crane" else "waypoint",p.x-20,p.y-20,40,40)
	poly(p,[[0,-24],[24,0],[0,24],[-24,0]],NAVY,1,true)
	poly(p,[[0,-22],[22,0],[0,22],[-22,0],[0,-22]],c,1,false,2)
	icon(kind,p.x,p.y,c,.84)

func impact():
	var e:Dictionary = game.current
	var t:float = (game.elapsed/game.duration-.27)*2.15
	if t>1: return
	var offset:Vector3 = game.point(e.get("lean",Vector2i.ZERO))*.36
	var a:Vector2 = game.project(game.crew[e.id].position+offset+Vector3.UP*.88)
	var b:Vector2 = game.project(game.point(e.cell)+game.point(e.get("target_lean",Vector2i.ZERO))*.36+Vector3.UP*.76)
	if not e.hit: b+=Vector2(16,-18)
	var c := GOLD if game.sim.units[e.id].team==0 else RED
	draw_line(a.lerp(b,clampf(t*1.6-.22,.12,1)),a.lerp(b,clampf(.25+t*2,0,1)),Color(c,.92),2.5,true)
	if t>.4 and e.hit:
		draw_arc(b,3+t*14,0,TAU,16,Color(c,1-t),2.5,true)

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
		var prop:bool = cell in info.objects
		var color := AMBER if prop else WARNING
		draw_colored_polygon(corners.slice(0,4),Color(color,.27 if prop else .16))
		draw_polyline(corners,Color(color,.82),1.5,true)
		if prop:
			var p:Vector2 = game.project(at+Vector3.UP*.46)
			panel(p.x-14,p.y-11,28,22,DEEP,4)
			text_at("−1",p.x,p.y+6,16,AMBER,true,1)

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

func tile_hint():
	var p: Vector3 = game.point(game.hover)
	var at:Vector2 = game.project(p)
	var info:Dictionary = game.prediction
	if info.is_empty(): return
	var c := WHITE if info.ok else WARNING
	if info.ok and game.chosen=="attack": c = RED
	if info.ok and game.chosen=="grenade":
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
	if info.ok and game.chosen=="grenade":
		line = "Grenade    %d DMG    −1 cover" % info.damage
	elif info.chance>0:
		if targets.is_empty(): line += "    %d%%" % info.chance
		line += "    %d DMG" % info.damage
		if info.get("lean",Vector2i.ZERO)!=Vector2i.ZERO or info.get("target_lean",Vector2i.ZERO)!=Vector2i.ZERO: line += "    Corner"
	if info.cost>0: line += "    %d AP" % info.cost
	elif info.ok and game.chosen=="interact":
		line += "    FREE"
		c = GOLD
	if info.ok and not game.route.is_empty():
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
