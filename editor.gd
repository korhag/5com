extends "res://hud.gd"
## F2 opens a full-board planning view. No information from this viewport
## enters visibility memory. The live simulation stays still until resume.
const Session = preload("res://workshop.gd")
const L = preload("res://layout.gd")
const Generator = preload("res://generator.gd")
const SLATE := Color("213136")
const INK := Color("0a1115")
const TOOLS := {
	"Ground":["paving","road","parking","water","floor"],
	"Buildings":["room","block","wall","window","door","resize"],
	"Street furniture":["lamp","car","crate","drum","fence","stall","aid"]
}
const COLORS := {"paving":"475759","road":"24343d","water":"112535","floor":"677168","parking":"3d4855",
	"room":"62675e","block":"202d32","wall":"b5bab1","window":"80c6ca","door":"659e98","fence":"97a4a4",
	"crate":"b98153","car":"6d90ae","drum":"e36946","stall":"bd9b78","aid":"88d5bd","lamp":"ffcc70"}
const TABS := ["Map","Crews","Mission","Rules","Library"]
var session = Session.new()
var paused_session
var from_screen := "title"
var tab := "Map"
var tool := "select"
var cursor := Vector2.ZERO
var drag := L.NONE
var panning := false
var origin := Vector2.ZERO
var pitch := 10.
var viewport:Rect2
var raster:ImageTexture
var status := ""
var warning := ""
var rule_set := {}
var seed_text := ""
var typing := false
var preset := 1
var page := 0
var files := []
var partner := -1
var prepared
var confirm := ""
var last_size := Vector2.ZERO
var color_cache := {}

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for k in COLORS: color_cache[k] = Color(COLORS[k])

func open(controller):
	game = controller
	from_screen = game.screen
	rule_set = game.rules.duplicate()
	if from_screen=="title":
		seed_text = str(randi())
		session.reset(Generator.new().generate(int(seed_text),rule_set))
	else:
		if game.sim.layout.is_empty():
			var issue:String = session.dockside(game.sim)
			if issue!="":
				game.notify(issue)
				close()
				return
		else: session.reset(game.sim.layout,game.sim)
		seed_text = str(session.a.seed)
		if Generator.rules_valid(session.a.get("settings")): rule_set = session.a.settings.duplicate()
		paused_session = session
	game.screen = "editor"
	game.dragging = false
	game.hud.hide()
	game.fog.hide()
	files = session.library()
	fit()
	if session.old:
		pitch = maxf(pitch,19.)
		center(session.live[game.selected])
		limit_pan()
	refresh()
	status = "Drag to move • scroll to zoom • right-drag to pan"

func switch_map(design:Dictionary):
	var folder:String = session.folder
	session = Session.new()
	session.folder = folder
	session.reset(design)
	seed_text = str(design.seed)
	if Generator.rules_valid(design.get("settings")): rule_set = design.settings.duplicate()
	tool = "select"
	fit()
	refresh()

func refresh():
	warning = session.error
	confirm = ""
	prepared = null
	var a:Dictionary = session.a
	var b:Dictionary = session.board
	var image := Image.create(a.size,a.size,false,Image.FORMAT_RGBA8)
	image.fill(color_cache.floor if a.setting=="indoor" else color_cache.paving)
	for p in a.terrain: image.set_pixelv(p,color_cache[a.terrain[p]])
	for p in b.rooms: image.set_pixelv(p,color_cache.room)
	for p in b.solid:
		if L.upstairs(p): continue
		if a.terrain.get(p)!="water": image.set_pixelv(p,color_cache.block)
	for p in b.doors:
		if L.inside(a,p): image.set_pixelv(p,color_cache.door)
	for p in b.props:
		if L.upstairs(p): continue
		var o:Dictionary = b.props[p]
		image.set_pixelv(p,color_cache[o.kind])
		if o.kind=="car": image.set_pixelv(p+(Vector2i.RIGHT if o.axis=="x" else Vector2i.DOWN),color_cache.car)
	for p in b.lamps: image.set_pixelv(p,GOLD)
	for p in b.stairs:
		if not L.upstairs(p): image.set_pixelv(p,GOLD)
	raster = ImageTexture.create_from_image(image)
	if partner not in session.a.crews or partner==session.group: partner = other_crew()
	queue_redraw()

func other_crew() -> int:
	for key in session.a.crews:
		if key!=session.group: return key
	return -1

func fit():
	last_size = size
	viewport = Rect2(263,71,size.x-546,size.y-127)
	pitch = minf(viewport.size.x-42,viewport.size.y-42)/session.a.size
	origin = viewport.get_center()-Vector2.ONE*(pitch*session.a.size*.5)
	queue_redraw()

func center(p:Vector2i):
	origin = viewport.get_center()-(Vector2(L.footprint(p))+Vector2(.5,.5))*pitch

func limit_pan():
	# Keep the board in reach even when opening at a corner spawn.
	var extent:Vector2 = Vector2.ONE*pitch*session.a.size
	for axis in 2:
		if extent[axis]<=viewport.size[axis]:
			origin[axis] = viewport.get_center()[axis]-extent[axis]*.5
		else:
			origin[axis] = clampf(origin[axis],viewport.end[axis]-extent[axis]-18,viewport.position[axis]+18)

func zoom_at(p:Vector2,amount:float):
	var cell := (p-origin)/pitch
	pitch = clampf(pitch*amount,2.,62.)
	origin = p-cell*pitch
	limit_pan()
	queue_redraw()

func tile(p:Vector2) -> Vector2i:
	return Vector2i(((p-origin)/pitch).floor())

func loc(p:Vector2i) -> Vector2:
	return origin+(Vector2(L.footprint(p))+Vector2(.5,.5))*pitch

func bounds(p:Vector2i,span:=Vector2i.ONE) -> Rect2:
	return Rect2(origin+Vector2(L.footprint(p))*pitch,Vector2(span)*pitch)

func chip(key:String,label:String,x:float,y:float,width:float,on:=false,accent:=false,height:=32.):
	zone(key,x,y,width,height)
	var hot:bool = zones[key].has_point(cursor)
	var bg:Color = GOLD if accent else (TEAL if on else (Color("354a4e") if hot else SLATE))
	if hot and (on or accent): bg = WHITE
	panel(x,y,width,height,bg,5)
	text_at(label,x+width*.5,y+height*.5+6,17,NAVY if on or accent else WHITE,true,1)

func caption(label:String,x:float,y:float):
	text_at(label.to_upper(),x,y,15,TEAL,true)
	rule(x,y+8,218)

func draw_board():
	var a:Dictionary = session.a
	var map_bounds := bounds(Vector2i.ZERO,Vector2i.ONE*a.size)
	draw_texture_rect(raster,map_bounds,false)
	if pitch>9:
		for i in a.size+1:
			var tint := Color("0b101535") if i%5 else Color("0b10155c")
			draw_line(origin+Vector2(i,0)*pitch,origin+Vector2(i,a.size)*pitch,tint)
			draw_line(origin+Vector2(0,i)*pitch,origin+Vector2(a.size,i)*pitch,tint)
	for k in a.objects:
		var o:Dictionary = a.objects[k]
		var box := bounds(o.p,o.span)
		if not viewport.intersects(box): continue
		if o.kind=="lamp":
			draw_circle(box.get_center(),maxf(3.,pitch*.72),Color("ffbd5c33"))
			draw_circle(box.get_center(),maxf(1.5,pitch*.16),GOLD)
		if pitch>=9:
			if o.kind!="lamp": draw_rect(box.grow(-1),Color("0f161b95"),false,1.)
			if o.kind=="block":
				var offset := 0.
				while offset<box.size.x:
					var d := minf(box.size.x-offset,box.size.y)
					draw_line(box.position+Vector2(offset,0),box.position+Vector2(offset+d,d),LINE)
					offset += 14.
			elif o.kind=="car":
				draw_rect(box.grow(-pitch*.21),Color("283643"))
			elif pitch>=16 and o.kind not in ["room","lamp"]:
				text_at("+" if o.kind=="aid" else o.kind.left(1).to_upper(),box.get_center().x,box.get_center().y+5,14,NAVY,true,1)
	for p in L.bays(a): draw_rect(bounds(p).grow(-.6),Color("c99246b2"))
	if pitch>=14:
		for p in session.board.stairs:
			if L.upstairs(p): continue
			var at := loc(p)
			text_at("↑",at.x,at.y+5,14,INK,true,1)
	if a.crane!=L.NONE: flag(a.crane,"C",TEAL)
	if a.mission=="case":
		draw_rect(bounds(a.exit,Vector2i(4,2)),GOLD,false,2.)
		flag(a.exit+Vector2i.RIGHT,"E",GOLD)
	flag(a.targets[0],"A",GOLD)
	if a.mission=="relay": flag(a.targets[1],"B",GOLD)
	for id in a.actors:
		var u:Dictionary = a.actors[id]
		var p:Vector2i = session.position(id)
		var tint:Color = TEAL if id<4 else SOFT if u.role=="Civilian" else RED
		var chosen_actor:bool = session.type=="actors" and session.selected==id
		var size_dot := clampf(pitch*.39,3.,13.)
		var at := loc(p)
		if chosen_actor or (tab=="Crews" and u.crew==session.group and u.crew>=0):
			var prev := at
			for goal in u.route:
				var dest := loc(goal)
				draw_dashed_line(prev,dest,tint,1.7,5.)
				draw_circle(dest,4,tint,false,1.6,true)
				prev = dest
			if not session.starting and u.p!=p:
				draw_circle(loc(u.p),size_dot,tint,false,2,true)
				draw_dashed_line(at,loc(u.p),tint,1.,3.)
		if not viewport.grow(20).has_point(at): continue
		draw_circle(at,size_dot+1.8,INK,true,-1,true)
		draw_circle(at,size_dot,tint,true,-1,true)
		if u.role=="Lookout": draw_circle(at,size_dot*.48,INK,true,-1,true)
		if pitch>=17 and id<4: text_at(str(id+1),at.x,at.y+5,14,NAVY,true,1)
		if u.crew>=0 and pitch>=11:
			draw_line(at+Vector2(u.facing).normalized()*size_dot,at+Vector2(u.facing).normalized()*pitch*.73,tint,2.,true)
		if chosen_actor: draw_circle(at,size_dot+4,WHITE,false,2,true)
		if L.upstairs(p) and pitch>=11: text_at("2F",at.x,at.y-size_dot-3,13,GOLD,true,1)
	if session.old and not session.starting:
		# Read the paused battle by identity. The starts view remains intact.
		for key in session.old.actor_ids:
			if key not in a.actors: continue
			var u:Dictionary = session.old.units[session.old.actor_ids.find(key)]
			var at := loc(session.position(key))
			if u.hp<=0:
				draw_circle(at,clampf(pitch*.42,4.,16.),INK)
				draw_line(at-Vector2(4,4),at+Vector2(4,4),SOFT,1.7)
				draw_line(at-Vector2(4,-4),at+Vector2(4,-4),SOFT,1.7)
			elif session.old.carrier==u.id: draw_circle(at,pitch*.48,GOLD,false,2.)
		for q in session.old.burning:
			var id:int = session.old.board.props[q].key.x
			if id in a.objects: flag(a.objects[id].p,"!",WARNING)
	if session.type=="objects" and session.selected in a.objects:
		var o:Dictionary = a.objects[session.selected]
		draw_rect(bounds(o.p,o.span).grow(2),WHITE,false,2.)
	if session.board.at!=L.NONE: draw_rect(bounds(session.board.at).grow(3),WARNING,false,3.)
	if session.suggestion!=L.NONE: draw_circle(loc(session.suggestion),maxf(8.,pitch*.58),TEAL,false,3.,true)
	var p := tile(cursor)
	if viewport.has_point(cursor) and L.inside(a,p):
		var box := bounds(p)
		if drag!=L.NONE: box = bounds(p.min(drag),(p-drag).abs()+Vector2i.ONE)
		if tool=="exit": box = bounds(p,Vector2i(4,2))
		if tool=="car": box = bounds(p,Vector2i(2,1))
		if tool in ["move","copy","select"] and session.type=="objects" and session.selected in a.objects:
			var o:Dictionary = a.objects[session.selected]
			if tool!="select": box = bounds(p,o.span)
			elif drag!=L.NONE and Rect2i(o.p,o.span).has_point(drag): box = bounds(p-(drag-o.p),o.span)
		var tint:Color = WARNING if tool=="lamp" and not L.curb(a,session.board,p) else WHITE
		draw_rect(box,Color(tint,.16))
		draw_rect(box,tint,false,1.6)

func flag(p:Vector2i,label:String,tint:Color):
	var at := loc(p)
	poly(at,[[0,-13],[13,0],[0,13],[-13,0]],INK,1,true)
	poly(at,[[0,-11],[11,0],[0,11],[-11,0],[0,-11]],tint,1,false,1.7)
	text_at(label,at.x,at.y+5,14,tint,true,1)

func _draw():
	if session.a.is_empty(): return
	if last_size!=size: fit()
	w = size.x
	h = size.y
	mid = w/2.
	cy = h/2.
	zones.clear()
	var a:Dictionary = session.a
	rect(0,0,w,h,INK)
	draw_board()
	rect(0,0,w,71,DEEP)
	rect(0,71,263,h-71,Color(PANEL,1.))
	rect(w-283,71,283,h-71,Color(PANEL,1.))
	rect(0,h-56,w,56,DEEP)
	rule(0,70,w)
	rule(0,h-56,w)
	mark(35,33,.62)
	text_at("MAP WORKSHOP",67,34,25,WHITE,true)
	text_at("LIVE   /   PAUSED" if session.old else "LAYOUT   /   PREVIEW",68,53,14,GOLD,true)
	for i in TABS.size(): chip("tab/"+TABS[i],TABS[i],278+i*98,17,92,tab==TABS[i],false,37.)
	chip("undo","Undo",w-611,17,66)
	chip("redo","Redo",w-540,17,66)
	chip("draft","Draft",w-460,17,76)
	chip("save","Save layout",w-378,17,113)
	chip("play","Resume" if session.old else "Deploy",w-254,17,134,false,true)
	chip("close","Close",w-114,17,94)
	match tab:
		"Map": draw_palette()
		"Crews": draw_crews()
		"Mission": draw_mission()
		"Rules": draw_rules()
		"Library": draw_library()
	draw_inspector()
	var p := tile(cursor)
	var cell:String = "%03d, %03d"%[p.x,p.y] if L.inside(a,p) and viewport.has_point(cursor) else "—"
	text_at(tool.to_upper(),23,h-23,19,GOLD,true)
	text_at(cell,139,h-23,16,SOFT)
	text_at(warning if warning!="" else status,279,h-23,16,WARNING if warning!="" else WHITE)
	chip("minus","−",w-253,h-44,43)
	chip("fit","Fit map",w-204,h-44,83)
	chip("plus","+",w-115,h-44,43)
	text_at("%d×"%roundi(pitch),w-21,h-23,16,SOFT,true,2)
	if confirm!="":
		rect(0,0,w,h,Color("080d10a9"))
		zones.clear()
		panel(mid-248,cy-95,496,190,DEEP)
		text_at("CONFIRM CHANGE",mid,cy-52,24,GOLD,true,1)
		text_at(confirm,mid,cy-9,17,WHITE,false,1)
		chip("cancel","Back",mid-192,cy+25,172)
		chip("proceed","Continue",mid+20,cy+25,172,false,true)

func tools(keys:Array,y:int) -> int:
	for i in keys.size():
		var key:String = keys[i]
		var x := 20+(i%2)*114
		var top := y+(i/2)*39
		chip("tool/"+key,key.capitalize(),x,top,108,tool==key)
		if key in color_cache and key!=tool: rect(x+6,top+11,5,11,color_cache[key])
	return y+((keys.size()+1)/2)*39

func draw_palette():
	caption("Transform",20,108)
	var y := tools(["select","move","copy","erase"],128)
	for name in TOOLS:
		caption(name,20,y+21)
		y = tools(TOOLS[name],y+40)
	text_at("R   Rotate     Del   Remove",20,y+15,15,SOFT)

func draw_crews():
	caption("Roster",20,108)
	tools(["select","move","crew","Civilian","Lookout","Gunman","waypoint","erase"],128)
	var a:Dictionary = session.a
	caption("Active crew",20,314)
	var id:int = session.group
	if id<0:
		text_at("Select a guard or place a crew",20,356,15,SOFT)
		if not a.crews.is_empty(): chip("group","Choose crew",20,376,222)
		return
	var g:Dictionary = a.crews[id]
	chip("group",g.label+"    ›",20,335,222)
	chip("recruit","Assign selected guard",20,375,222)
	chip("leader","Make selected lookout",20,414,222)
	caption("Relationships",20,478)
	if partner>=0:
		chip("partner","With   /   "+a.crews[partner].label+"   ›",20,502,222)
		chip("rival","Rival" if partner in g.rivals else "Ally",20,542,108,partner in g.rivals)
		chip("link","Radio link",134,542,108,g.radio==partner)
		var target:String = a.crews[g.radio].label if g.radio>=0 else "None"
		text_at("Reports to  /  "+target,20,604,16,SOFT)
	chip("disband","Remove entire crew",20,650,222)

func draw_mission():
	var a:Dictionary = session.a
	caption("Win condition",20,108)
	for i in 3:
		var k:String = L.MISSIONS[i]
		chip("mission/"+k,["Recover the case","Clear all hostiles","Disable two relays"][i],20,130+i*40,222,a.mission==k)
	caption("Locations",20,281)
	chip("tool/A",{"case":"A   /   Case","clear":"A   /   Search area","relay":"A   /   First relay"}[a.mission],20,302,222,tool=="A")
	if a.mission=="case":
		chip("exit_kind","Exit    /    "+a.exit_kind.capitalize()+"   ›",20,342,222)
		chip("tool/exit","E   /   Place exit",20,382,222,tool=="exit")
		text_at("Ferries use the north shore.",20,441,15,SOFT)
	elif a.mission=="relay":
		chip("tool/B","B   /   Second relay",20,342,222,tool=="B")
	caption("Infrastructure",20,485)
	chip("tool/crane","C   /   Crane + two bays",20,508,222,tool=="crane")
	chip("remove_crane","Remove crane",20,548,222)
	chip("setting","Setting    /    "+a.setting.capitalize()+"   ›",20,608,222)

func draw_rules():
	caption("Next deployment",20,105)
	var names := {"street":"Street width","spacing":"Patrol spacing","lamps":"Lamp spacing","density":"Buildings %"}
	var i := 0
	for key in Generator.RULES:
		var y := 123+i*34
		text_at(names.get(key,key.capitalize()),20,y+20,16,WHITE)
		var v = rule_set[key]
		chip("rule/"+key,("Any" if str(v)=="0" and key in ["size","crews"] else str(v).capitalize())+"   ›",137,y,105,false,false,28.)
		i += 1
	chip("defaults","Defaults",20,582,108)
	chip("preset","Preset %d   ›"%preset,134,582,108)
	chip("store","Save preset",20,621,108)
	chip("recall","Load preset",134,621,108)
	chip("apply","Apply to new missions",20,676,222,true)

func draw_library():
	caption("Blank board",20,108)
	for i in 3: chip("blank/"+str(L.SIZES[i]),str(L.SIZES[i]),20+i*76,128,70)
	caption("Saved designs",20,206)
	if files.is_empty(): text_at("No saved layouts yet",20,252,16,SOFT)
	for i in 9:
		var j := page*9+i
		if j>=files.size(): break
		chip("load/"+str(j),files[j].left(24),20,232+i*42,222)
	if files.size()>9:
		chip("prev","Previous",20,620,108)
		chip("next","Next",134,620,108)
	if paused_session and session!=paused_session: chip("return","Return to live edits",20,680,222,true)

func draw_inspector():
	var x := w-260
	var a:Dictionary = session.a
	text_at(a.title.to_upper(),x,115,23,WHITE,true)
	text_at("%d × %d    /    %s    /    %s"%[a.size,a.size,a.setting.capitalize(),a.pace.capitalize()],x,144,16,SOFT)
	text_at("Seed  %s     •     Rev  %d"%[a.seed,a.revision],x,169,15,SOFT)
	if tab=="Rules":
		caption("Compare layouts",x,213)
		chip("seed",seed_text+(" ▏" if typing else "     /   Edit seed"),x,237,230,typing)
		chip("preview","Preview same seed",x,280,230,true)
		chip("shuffle","Random seed",x,322,230)
		text_at("A preview keeps the current",x,389,16,SOFT)
		text_at("battle paused. Use Library",x,413,16,SOFT)
		text_at("to return to live edits.",x,437,16,SOFT)
		text_at("Weights apply to Any mission.",x,484,16,SOFT)
		text_at("Right-click to cycle back.",x,508,16,SOFT)
	else:
		caption("Positions",x,213)
		if session.old:
			chip("live","Live",x,236,110,not session.starting)
			chip("starts","Starts",x+116,236,110,session.starting)
		else: text_at("Starting positions",x,257,17,SOFT)
		caption("Selection",x,312)
		var id:int = session.selected
		if id>=0:
			var actor:bool = session.type=="actors"
			var o:Dictionary = a[session.type][id]
			var title:String = o.role if actor else o.kind.capitalize()
			if actor and id<4: title = ["Mina","Arda","Nora","Cem"][id]
			text_at(title,x,353,22,WHITE,true)
			var p:Vector2i = session.position(id) if actor else o.p
			text_at(("2F " if L.upstairs(p) else "")+str(L.footprint(p)),x+229,352,16,SOFT,false,2)
			chip("tool/move","Move",x,375,110,tool=="move")
			chip("rotate","Rotate",x+116,375,110)
			if not actor or id>=4:
				chip("tool/copy","Copy",x,415,110,tool=="copy")
				chip("delete","Remove",x+116,415,110)
			if actor and id>=4:
				chip("tool/waypoint","Waypoint",x,461,110,tool=="waypoint")
				chip("route","Reset route",x+116,461,110)
				if o.crew>=0 and L.footprint(p)+L.UP in session.board.upper:
					chip("guard_floor","Move downstairs" if L.upstairs(p) else "Move upstairs",x,501,226,L.upstairs(p))
				else: text_at("%d patrol points"%o.route.size(),x,525,16,SOFT)
			elif not actor and o.kind in ["room","block"]:
				chip("tool/resize","Set far corner",x,461,226,tool=="resize")
				text_at("%d × %d tiles"%[o.span.x,o.span.y],x,525,16,SOFT)
				if o.kind=="room":
					chip("storeys","Floors    /    %d    ›"%o.get("storeys",1),x,539,226,o.get("storeys",1)==2)
		else:
			text_at("Click a unit or structure.",x,353,16,SOFT)
			text_at("Drag a selection to move it.",x,381,16,SOFT)
		if session.type=="actors" and session.old and id in session.old.actor_ids:
			var u:Dictionary = session.old.units[session.old.actor_ids.find(id)]
			text_at("%d HP    /    %d AP"%[u.hp,u.ap] if u.hp else "Fallen",x,551,15,SOFT)
		if session.suggestion!=L.NONE: chip("curb","Use highlighted curb",x,540,227,true)
	caption("Operation",x,599)
	text_at({"case":"Case  /  "+a.exit_kind,"clear":"Eliminate all guards","relay":"Sabotage both relays"}[a.mission],x,638,17,WHITE)
	text_at("%d crews    •    %d edits pending"%[a.crews.size(),session.pending.size()],x,665,16,SOFT)
	chip("validate","Check routes and placement",x,689,227)

var deferred_key := ""
var seed_initial := ""

func ask(key:String,message:String):
	confirm = message
	deferred_key = key
	queue_redraw()

func close():
	game.screen = from_screen
	game.editor = null
	game.hud.show()
	if from_screen=="mission": game.fog.track(game)
	game.hud.queue_redraw()
	queue_free()

func play(confirmed:=false):
	if session.old and session.a==game.sim.layout and session.old_positions==session.live:
		close()
		return
	if not confirmed:
		prepared = session.preview_battle()
		if not prepared:
			warning = session.error
			return
		if session.sightings(prepared):
			if not session.old:
				warning = "Exposed start • move guards, rotate them or add cover"
				return
			ask("play","A guard gains a sightline. Resolve it on resume?")
			return
		if not session.old and paused_session:
			ask("play","Start a new battle and leave the paused mission?")
			return
	if not session.commit():
		warning = "Could not record edits. Check local storage"
		return
	close()
	if session.old:
		game.resume_design(session,prepared)
	else:
		game.begin(false,false,session.a)

func cycle(list:Array,value,direction:int):
	return list[posmod(list.find(value)+direction,list.size())]

func action(key:String,direction:=1,confirmed:=false):
	var a:Dictionary = session.a
	var id:int = session.selected
	var g:int = session.group
	var value := key.get_slice("/",1)
	if key=="proceed":
		confirm = ""
		action(deferred_key,1,true)
		return
	if key=="cancel":
		confirm = ""
		queue_redraw()
		return
	warning = ""
	typing = false
	drag = L.NONE
	queue_redraw()
	if not confirmed:
		if key=="close" and (not session.pending.is_empty() or paused_session and not paused_session.pending.is_empty()):
			ask(key,"Close without applying the remaining edits?")
			return
		if key.get_slice("/",0) in ["preview","shuffle","load","blank","return"] and not session.old and not session.pending.is_empty():
			ask(key,"Replace this preview and discard unsaved edits?")
			return
		if key=="disband":
			ask(key,"Remove this crew and clear its radio links?")
			return
	match key.get_slice("/",0):
		"close": close()
		"play": play(confirmed)
		"tab":
			tab = value
			tool = "select"
			if tab=="Library": files = session.library()
		"tool":
			tool = value
			status = "Click a tile • drag to paint terrain or size a building"
			if tool=="door": status = "Click a room wall to open a doorway"
			if tool=="waypoint": status = "Click to extend the selected patrol"
		"save","draft":
			if session.save(key=="draft"):
				files = session.library()
				status = "Saved "+("draft" if key=="draft" else "layout")+"  •  "+a.id+"   /   revision "+str(a.revision)
			warning = session.error
		"undo","redo":
			session.undo(key=="redo")
			refresh()
		"fit": fit()
		"plus","minus": zoom_at(viewport.get_center(),1.3 if key=="plus" else 1./1.3)
		"live","starts":
			session.starting = key=="starts"
			status = "Moving only the starting positions" if session.starting else "Moving units in this battle"
		"validate":
			var next = session.preview_battle()
			if not next:
				warning = session.error
				if session.board.at!=L.NONE: center(session.board.at)
			elif session.sightings(next): warning = "A guard can see the squad"
			else: status = "Placement and routes clear"
		"group":
			session.group = cycle(a.crews.keys(),g,direction)
			partner = other_crew()
		"partner":
			var others:Array = a.crews.keys()
			others.erase(g)
			if not others.is_empty(): partner = cycle(others,partner,direction)
		"curb":
			var p:Vector2i = session.suggestion
			if p==L.NONE: return
			session.place("move" if tool=="select" else tool if tool in ["move","copy"] else "lamp",p,p)
			refresh()
		"rule":
			rule_set[value] = cycle(Generator.RULES[value],rule_set[value],direction)
			status = "Preview with the current seed or roll a new one"
		"defaults": rule_set = Generator.DEFAULTS.duplicate()
		"seed":
			typing = true
			seed_initial = seed_text
			seed_text = ""
			status = "Type a seed and press Enter"
		"preset": preset = posmod(preset-1+direction,3)+1
		"apply","store":
			var dest := "active" if key=="apply" else "preset"+str(preset)
			if Session.replace(session.folder+dest+".rules",rule_set):
				if key=="apply":
					game.rules = rule_set.duplicate()
					game.deployment_setting = ""
				status = "Rules saved for future deployments" if key=="apply" else "Preset saved"
			else: warning = "Could not save these rules"
		"recall":
			var slot := "preset"+str(preset)
			if FileAccess.file_exists(session.folder+slot+".rules"): rule_set = session.read_rules(slot)
			else: warning = "This preset slot is empty"
		"preview","shuffle":
			if key=="shuffle": seed_text = str(randi())
			switch_map(Generator.new().generate(int(seed_text),rule_set))
			status = "Preview only • Apply to new missions saves the rules"
		"blank":
			switch_map(L.blank(int(value),randi()))
			tab = "Map"
		"load":
			var map = Session.read_file(session.folder+files[int(value)])
			if not L.schema(map): warning = "Could not read this map"
			else:
				switch_map(map)
				tab = "Map"
				status = "Saved design • Deploy starts a fresh battle"
		"prev": page = maxi(page-1,0)
		"next": page = mini(page+1,(files.size()-1)/9)
		"return":
			session = paused_session
			seed_text = str(session.a.seed)
			fit()
			refresh()
			tab = "Map"
		_:
			var was:Dictionary = session.before()
			match key.get_slice("/",0):
				"mission": a.mission = value
				"exit_kind": a.exit_kind = cycle(L.EXITS,a.exit_kind,direction)
				"setting": a.setting = cycle(["indoor","mixed","outdoor"],a.setting,direction)
				"storeys":
					var room:Dictionary = a.objects[id]
					if mini(room.span.x,room.span.y)<7:
						warning = "Two floors need a room at least 7 × 7"
						return
					if room.get("storeys",1)==2:
						for p in session.board.upper:
							if session.board.upper[p]==id and (p in session.board.reserved or p in session.live.values()):
								warning = "Move upstairs units and patrol points off this floor first"
								return
					room.storeys = 3-room.get("storeys",1)
				"guard_floor":
					var at:Vector2i = session.position(id)
					var target := at-L.UP if L.upstairs(at) else at+L.UP
					if target in session.board.solid or target in session.board.claimed:
						warning = "Choose a clear tile on the other floor"
						return
					if session.starting: a.actors[id].p = target
					else: session.live[id] = target
				"remove_crane": a.crane = L.NONE
				"disband": session.remove_crew(g)
				"rival","link": session.relationship(partner,key=="link")
				"leader","recruit":
					if id<4 or session.type!="actors" or a.actors[id].crew<0:
						warning = "Select a guard first"
						return
					var previous:int = a.actors[id].crew
					if key=="leader":
						for u in a.actors.values():
							if u.crew==previous: u.role = "Gunman"
						a.actors[id].role = "Lookout"
					else:
						if previous!=g: a.actors[id].role = "Gunman"
						a.actors[id].crew = g
						if not a.actors.values().any(func(u):return u.crew==previous): session.remove_crew(previous)
				"delete": session.delete_selection()
				"route": a.actors[id].route.clear()
				"rotate":
					if id<0: return
					if session.type=="actors":
						var u:Dictionary = a.actors[id]
						u.facing = Vector2i(-u.facing.y,u.facing.x)
					else:
						var o:Dictionary = a.objects[id]
						if o.kind in ["room","block"]: session.move_building(id,o.p,true)
						else: session.rotate_piece(o)
			if not L.schema(a):
				session.a = was.a
				session.live = was.live
				warning = "Keep the full footprint inside the map"
				return
			session.record(was,key)
			refresh()

func handle_input(event:InputEvent):
	if event is InputEventKey and event.pressed:
		if typing:
			if event.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER]:
				if event.keycode==KEY_ESCAPE or seed_text=="": seed_text = seed_initial
				typing = false
			elif event.keycode==KEY_BACKSPACE: seed_text = seed_text.left(-1)
			elif event.unicode in range(48,58) and seed_text.length()<10: seed_text += char(event.unicode)
			queue_redraw()
			return
		if event.echo: return
		if confirm!="":
			if event.keycode==KEY_ESCAPE: action("cancel")
			elif event.keycode==KEY_ENTER: action("proceed")
			return
		match event.keycode:
			KEY_F2: action("play" if session.old else "close")
			KEY_ESCAPE:
				if drag!=L.NONE or tool!="select":
					tool = "select"
					drag = L.NONE
					queue_redraw()
				else: action("close")
			KEY_Z:
				if event.ctrl_pressed: action("redo" if event.shift_pressed else "undo")
			KEY_Y:
				if event.ctrl_pressed: action("redo")
			KEY_S:
				if event.ctrl_pressed: action("save")
			KEY_DELETE: action("delete")
			KEY_R: action("rotate")
			KEY_HOME: fit()
	if event is InputEventMouseMotion:
		cursor = event.position
		if panning:
			origin += event.relative
			limit_pan()
		queue_redraw()
	if not event is InputEventMouseButton: return
	cursor = event.position
	var key := hit(cursor)
	if event.pressed and key!="" and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		if event.button_index==MOUSE_BUTTON_RIGHT and not key.begins_with("rule/"): return
		action(key,-1 if event.button_index==MOUSE_BUTTON_RIGHT else 1)
		return
	if confirm!="": return
	var p := tile(cursor)
	var valid := viewport.has_point(cursor) and L.inside(session.a,p)
	if event.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
		panning = event.pressed and viewport.has_point(cursor)
		drag = L.NONE
	elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if viewport.has_point(cursor) and event.pressed: zoom_at(cursor,1.2 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.2)
	elif event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			drag = p if valid else L.NONE
		elif drag!=L.NONE:
			if valid:
				session.place(tool,drag,p)
				status = "Drag to move • scroll to zoom • right-drag to pan"
				refresh()
			drag = L.NONE
	queue_redraw()
