extends RefCounted
## Paused editing session. Commands are reversible deltas against authored
## data and a separate layer of current positions. No game orders run here.
const L = preload("res://layout.gd")
const Exchange = preload("res://exchange.gd")
const Generator = preload("res://generator.gd")
const ROOT := "user://workshop/"
const GROUPS := ["terrain","objects","actors","crews"]
var folder := ROOT
var a := {}
var live := {}
var board := {}
var undo_stack := []
var redo_stack := []
var pending := []
var old
var source := {}
var old_positions := {}
var error := ""
var suggestion := L.NONE
var selected := -1
var type := ""
var group := -1
var starting := false
var last_validation := ""

static func read_file(path:String):
	var file := FileAccess.open(path,FileAccess.READ)
	if not file: return null
	return file.get_var(false)

static func replace(path:String,data) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))!=OK: return false
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if not file: return false
	file.store_var(data)
	file.flush()
	var success := file.get_error()==OK
	file.close()
	if not success or read_file(path+".tmp")!=data: return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))==OK

func read_rules(key:="active") -> Dictionary:
	var settings = read_file(folder+key+".rules")
	return settings if Generator.rules_valid(settings) else Generator.DEFAULTS.duplicate()

func library() -> Array:
	var names := []
	var path := ProjectSettings.globalize_path(folder)
	if not DirAccess.dir_exists_absolute(path): return names
	for file in DirAccess.get_files_at(path):
		if file.ends_with(".map") or file.ends_with(".draft"): names.append(file)
	names.sort()
	return names

func reset(design:Dictionary,battle=null):
	old = battle
	a = design.duplicate(true)
	source = a.duplicate(true)
	live.clear()
	if old:
		for i in old.units.size(): live[old.actor_ids[i]] = old.units[i].pos
		for i in old.people.size(): live[old.civilian_ids[i]] = old.people[i].pos
	old_positions = live.duplicate()
	undo_stack.clear()
	redo_stack.clear()
	pending.clear()
	starting = not old
	group = a.crews.keys()[0] if not a.crews.is_empty() else -1
	type = ""
	selected = -1
	rebuild()

func rebuild():
	board = L.describe(a)
	error = board.error
	suggestion = L.NONE
	if selected not in a.get(type,{}): selected = -1
	if group not in a.crews: group = -1
	last_validation = ""

func position(id:int) -> Vector2i:
	return a.actors[id].p if starting else live.get(id,a.actors[id].p)

func select_at(p:Vector2i) -> bool:
	type = ""
	selected = -1
	for id in a.actors:
		if L.footprint(position(id))==p:
			selected = id
			type = "actors"
			if a.actors[id].crew>=0: group = a.actors[id].crew
			return true
	for id in a.objects:
		var o:Dictionary = a.objects[id]
		if o.kind!="room" and Rect2i(o.p,o.span).has_point(p):
			selected = id
			type = "objects"
			return true
	if p in board.rooms:
		selected = board.rooms[p]
		type = "objects"
	return selected>=0

func before() -> Dictionary:
	return {"a":a.duplicate(true),"live":live.duplicate()}

func _diff(list:Array,key:String,left:Dictionary,right:Dictionary):
	var keys := left.duplicate()
	keys.merge(right)
	for id in keys:
		var was = left.get(id)
		var now = right.get(id)
		if was==now: continue
		list.append({"type":key,"id":id,"before":was,"after":now})

func record(snapshot:Dictionary,action:String) -> bool:
	var changes := []
	for key in GROUPS: _diff(changes,key,snapshot.a[key],a[key])
	_diff(changes,"live",snapshot.live,live)
	for k in ["targets","crane","exit","exit_kind","mission","setting","title","next"]:
		if snapshot.a[k]!=a[k]: changes.append({"type":"map","id":k,"before":snapshot.a[k],"after":a[k]})
	if changes.is_empty(): return false
	var op := {"action":action,"changes":changes.duplicate(true)}
	undo_stack.append(op)
	if undo_stack.size()>100: undo_stack.pop_front()
	redo_stack.clear()
	pending.append(op)
	rebuild()
	return true

func undo(redo:=false):
	var stack:Array = redo_stack if redo else undo_stack
	if stack.is_empty(): return
	var op:Dictionary = stack.pop_back()
	var direction := "after" if redo else "before"
	for change in op.changes:
		var bucket:Dictionary = live if change.type=="live" else a if change.type=="map" else a[change.type]
		var value = change[direction]
		if value==null: bucket.erase(change.id)
		elif value is Dictionary or value is Array: bucket[change.id] = value.duplicate(true)
		else: bucket[change.id] = value
	var reverse:Array = undo_stack if redo else redo_stack
	reverse.append(op)
	if not redo and not pending.is_empty() and pending.back()==op:
		pending.pop_back()
	else:
		var inverse := op.duplicate(true)
		if not redo:
			inverse.action = "Undo "+op.action
			for c in inverse.changes:
				var tmp = c.after
				c.after = c.before
				c.before = tmp
		pending.append(inverse)
	rebuild()

func add_actor(role:String,p:Vector2i,crew:=-1) -> int:
	var id := L.add(a,"actors",L.actor(role,p,crew))
	if old: live[id] = p
	return id

func add_crew(p:Vector2i):
	group = L.add(a,"crews",{"label":"Crew %d"%a.next,"rivals":[],"radio":-1})
	selected = add_actor("Lookout",p,group)
	add_actor("Gunman",p+Vector2i(2,0),group)
	add_actor("Gunman",p+Vector2i(1,2),group)
	type = "actors"

func remove_crew(key:int):
	for id in a.actors.keys():
		if a.actors[id].crew==key:
			a.actors.erase(id)
			live.erase(id)
	for g in a.crews.values():
		g.rivals.erase(key)
		if g.radio==key: g.radio = -1
	a.crews.erase(key)
	if group==key: group = -1

func relationship(other:int,radio:bool):
	if group not in a.crews or other not in a.crews or group==other: return
	var g:Dictionary = a.crews[group]
	var h:Dictionary = a.crews[other]
	if radio:
		g.radio = -1 if g.radio==other else other
		if g.radio==other:
			g.rivals.erase(other)
			h.rivals.erase(group)
	elif other in g.rivals:
		g.rivals.erase(other)
		h.rivals.erase(group)
	else:
		if g.radio==other: g.radio = -1
		if h.radio==group: h.radio = -1
		g.rivals.append(other)
		h.rivals.append(group)

func delete_selection():
	if selected<0: return
	if type=="actors":
		if selected<4:
			error = "Keep all four squad members"
			return
		var crew:int = a.actors[selected].crew
		a.actors.erase(selected)
		live.erase(selected)
		if crew!=-1 and not a.actors.values().any(func(u):return u.crew==crew): remove_crew(crew)
	elif type=="objects": a.objects.erase(selected)
	selected = -1

func _transform(p:Vector2i,rect:Rect2i,at:Vector2i,rotate:bool) -> Vector2i:
	var base := L.footprint(p)
	if not rect.has_point(base): return p
	var local := base-rect.position
	return at+(p-base)+(Vector2i(rect.size.y-1-local.y,local.x) if rotate else local)

func move_building(id:int,dest:Vector2i,rotate:=false):
	var room:Dictionary = a.objects[id]
	var rect := Rect2i(room.p,room.span)
	if room.kind=="room":
		for i in 2: a.targets[i] = _transform(a.targets[i],rect,dest,rotate)
		for k in a.actors:
			var u:Dictionary = a.actors[k]
			if rect.has_point(L.footprint(u.p)) and rotate: u.facing = Vector2i(-u.facing.y,u.facing.x)
			u.p = _transform(u.p,rect,dest,rotate)
			if k in live: live[k] = _transform(live[k],rect,dest,rotate)
			for i in u.route.size(): u.route[i] = _transform(u.route[i],rect,dest,rotate)
		for k in a.objects:
			var o:Dictionary = a.objects[k]
			if k==id or not rect.has_point(o.p): continue
			o.p = _transform(o.p,rect,dest,rotate)
			if rotate:
				if o.kind=="car" and o.span.y==2: o.p.x -= 1
				rotate_piece(o)
	if rotate: rotate_piece(room)
	room.p = dest

func rotate_piece(o:Dictionary):
	var edges := {}
	for p in o.edges: edges[Vector2i(o.span.y-1-p.y,p.x)] = o.edges[p]
	o.edges = edges
	o.span = Vector2i(o.span.y,o.span.x)
	o.axis = "z" if o.axis=="x" else "x"

# The workshop is a plan view. Keep guards on the selected floor while
# dragging them or setting a waypoint inside a two-storey building.
func actor_floor(p:Vector2i) -> Vector2i:
	return p+L.UP if L.upstairs(position(selected)) and p+L.UP in board.upper else p

func move_to(dest:Vector2i,duplicate:=false):
	if selected<0: return
	if type=="actors":
		dest = actor_floor(dest)
		if duplicate and selected>=4:
			var u:Dictionary = a.actors[selected].duplicate(true)
			u.p = dest
			u.route = []
			if u.role=="Lookout": u.role = "Gunman"
			selected = L.add(a,"actors",u)
			if old: live[selected] = dest
		elif starting: a.actors[selected].p = dest
		else: live[selected] = dest
		return
	var o:Dictionary = a.objects[selected]
	if o.kind=="lamp":
		var copy := a.duplicate(true)
		if not duplicate: copy.objects.erase(selected)
		var b := L.describe(copy)
		if not L.curb(copy,b,dest):
			suggestion = L.nearest_curb(copy,b,dest,a.size)
			error = "Needs a clear curb • nearest "+str(suggestion)
			return
	if duplicate:
		o = o.duplicate(true)
		selected = L.add(a,"objects",o)
		o.p = dest
	elif o.kind in ["room","block"]: move_building(selected,dest)
	else: o.p = dest

func place(tool:String,p:Vector2i,end:Vector2i):
	if not L.inside(a,p) or not L.inside(a,end): return
	var was := before()
	var rect := Rect2i(p.min(end),(end-p).abs()+Vector2i.ONE)
	error = ""
	suggestion = L.NONE
	if tool in L.SURFACES:
		for cell in L.cells(rect.position,rect.size):
			if tool=="paving": a.terrain.erase(cell)
			else: a.terrain[cell] = tool
	elif tool in ["door","wall","window"] and p in board.rooms and L.edge(a.objects[board.rooms[p]],p)!="":
		var room:Dictionary = a.objects[board.rooms[p]]
		room.edges[p-room.p] = tool
	elif tool=="door":
		error = "Click an existing room wall to create a door"
		return
	elif tool in L.OBJECTS:
		if tool=="lamp" and not L.curb(a,board,p):
			suggestion = L.nearest_curb(a,board,p,a.size)
			error = "Lamp needs a clear curb • nearest "+str(suggestion)
			return
		if tool in ["room","block"]:
			if rect.size==Vector2i.ONE: rect.size = Vector2i(9,8)
			if mini(rect.size.x,rect.size.y)<5:
				error = "Drag at least 5 × 5 tiles"
				return
		else: rect.size = Vector2i.ONE
		selected = L.add(a,"objects",L.item(tool,rect.position,"x",rect.size))
		type = "objects"
	elif tool=="crew": add_crew(p)
	elif tool in ["Lookout","Gunman","Civilian"]:
		if group<0 and tool!="Civilian":
			error = "Place or select a crew first"
			return
		selected = add_actor(tool,p,-1 if tool=="Civilian" else group)
		type = "actors"
	elif tool=="waypoint" and type=="actors" and selected>=4: a.actors[selected].route.append(actor_floor(p))
	elif tool=="A": a.targets[0] = p
	elif tool=="B": a.targets[1] = p
	elif tool=="exit": a.exit = p
	elif tool=="crane": a.crane = p
	elif tool=="resize" and type=="objects" and selected>=0:
		var o:Dictionary = a.objects[selected]
		if o.kind in ["room","block"]:
			o.span = (end-o.p+Vector2i.ONE).max(Vector2i(5,5))
	elif tool in ["move","copy"]: move_to(end,tool=="copy")
	elif tool=="erase" and select_at(p): delete_selection()
	elif tool=="select":
		if not select_at(p) or p==end: return
		var offset:Vector2i = p-a.objects[selected].p if type=="objects" else Vector2i.ZERO
		move_to(end-offset)
	if not L.schema(a):
		a = was.a
		live = was.live
		rebuild()
		error = "Keep the complete footprint on the board"
		return
	record(was,tool)

func _context(p:Vector2i) -> Array:
	var nearby := []
	for q in L.cells(p-Vector2i.ONE,Vector2i(3,3)):
		if q in board.claimed: nearby.append(board.props.get(q,{}).get("kind","occupied"))
		elif q in board.rooms: nearby.append("room")
		else: nearby.append(a.terrain.get(q,"paving"))
	return nearby

func commit() -> bool:
	if pending.is_empty(): return true
	var path := folder+"edits.jsonl"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var file := FileAccess.open(path,FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if not file: return false
	file.seek_end()
	for op in pending:
		for c in op.changes:
			if c.type=="map" and c.id=="next": continue
			var value = c.after if c.after!=null else c.before
			var p = value.get("p") if value is Dictionary else c.id if c.id is Vector2i else value
			file.store_line(JSON.stringify({"map":a.id,"revision":a.revision,"seed":a.seed,"rules":a.rules,
				"action":op.action,"type":c.type,"id":c.id,"before":c.before,"after":c.after,
				"nearby":_context(p) if p is Vector2i else [],"time":Time.get_datetime_string_from_system(true)}))
	file.flush()
	if file.get_error()!=OK: return false
	file.close()
	pending.clear()
	return true

func save(draft:=false) -> bool:
	error = "" if draft else L.validate(a)
	if error!="" or not L.schema(a): return false
	var copy := a.duplicate(true)
	var path:String = folder+a.id+(".draft" if draft else ".map")
	var prior = read_file(path)
	copy.revision = maxi(copy.revision,prior.revision if L.schema(prior) else 0)+1
	if not replace(path,copy):
		error = "Could not write layout"
		return false
	a.revision = copy.revision
	if not commit(): error = "Layout saved • history could not be written"
	return true

# Match physical pieces by authoring identity, including each local wall
# segment. Current damage must follow a moved object, never its old tile.
func _transfer_props(next):
	var previous := {}
	for p in old.board.props: previous[old.board.props[p].key] = p
	for p in next.board.props:
		var key:Vector2i = next.board.props[p].key
		if key not in previous: continue
		var from:Vector2i = previous[key]
		if next.props[p].kind!=old.props[from].kind: continue
		var cells := [p]
		if next.props[p].has("other"): cells.append(next.props[p].other)
		for cell in cells:
			next.props[cell].hp = old.props[from].hp
			if from in old.observed_hp: next.observed_hp[cell] = old.observed_hp[from]
		if p in next.supplies and from in old.supplies: next.supplies[p] = old.supplies[from]
		if from in old.burning:
			var fire:Dictionary = old.burning[from].duplicate()
			if fire.owner>=0: fire.owner = next.actor_ids.find(old.actor_ids[fire.owner])
			next.burning[p] = fire
	if a.crane!=L.NONE and source.crane!=L.NONE and old.container_cells[0].x==old.bay_b:
		next.container_cells = next._bay(next.bay_b)

func _transfer_cast(next):
	for u in next.units:
		var key:int = next.actor_ids[u.id]
		var prior:int = old.actor_ids.find(key)
		u.pos = live.get(key,u.pos)
		if prior<0: continue
		var from:Dictionary = old.units[prior]
		for field in ["ap","finished","grenades","special_round","reactions"]: u[field] = from[field]
		u.hp = mini(u.max_hp,from.hp)
		if u.team==1:
			if source.actors[key].facing==a.actors[key].facing: u.facing = from.facing
			u.waypoint = from.waypoint%next.paths[u.id-4].size()
			if old.groups[from.crew].responded: next.groups[u.crew].responded = true
	for i in next.civilian_ids.size():
		var id:int = next.civilian_ids[i]
		var prior:int = old.civilian_ids.find(id)
		if prior>=0:
			next.people[i] = old.people[prior].duplicate()
			next.people[i].waypoint %= next.walks[i].size()
			if not next._inside(next.people[i].threat):
				next.people[i].threat = L.footprint(next.people[i].threat)
		next.people[i].pos = live.get(id,next.people[i].pos)
	for i in next.crew_ids.size():
		var key:int = next.crew_ids[i]
		var prior:int = old.crew_ids.find(key)
		if prior==-1: continue
		var g:Dictionary = old.groups[prior].duplicate()
		g.responded = g.responded or next.groups[i].responded
		if a.crews[key].radio!=source.crews[key].radio or not next.members(i).any(func(u):return u.role=="Lookout" and u.hp>0):
			g.call = 0
			g.report = L.NONE
		for field in ["goal","seen","report"]:
			if not next._inside(g[field]): g[field] = L.footprint(g[field])
		next.groups[i] = g

func _live_error(next) -> String:
	if next.mission=="clear" and next.living_guards().is_empty():
		return "Replace the last living guard or change the objective"
	var needed := {}
	var start := L.NONE
	var blocked:Dictionary = next.structures.duplicate()
	for p in next.container_cells: blocked[p] = true
	for p in next.props:
		if next.props[p].hp>0: blocked[p] = true
	for u in next.units:
		if not next._inside(u.pos): return "Keep the floor beneath "+u.role+" at "+str(L.footprint(u.pos))
		if u.hp<=0: continue
		if u.pos in needed or u.pos in blocked: return "Blocked or occupied live tile "+str(L.footprint(u.pos))
		needed[u.pos] = true
		if u.team==0: start = u.pos
	for c in next.people:
		if c.hp>0 and (c.pos in blocked or not L.inside(a,c.pos)): return "Civilian blocked at "+str(c.pos)
	if next.mission=="case":
		needed[next.case_cell] = true
		for p in next.exits: needed[p] = true
	if next.mission=="relay":
		for p in next.targets: needed[p] = true
	if next.crane_cell!=L.NONE: needed[next.crane_cell] = true
	for route in next.paths:
		for p in route: needed[p] = true
	if not L.reachable(a.size,start,blocked,needed,next.board): return "Live route blocked near "+str(needed.keys()[0])
	return ""

func preview_battle():
	error = L.validate(a)
	if error!="": return null
	var next := Exchange.new()
	next.install(a,42)
	if not old: return next
	next.round_no = old.round_no
	next.team = old.team
	next._rng.state = old._rng.state
	next._last_contact = old._last_contact if next._inside(old._last_contact) else L.footprint(old._last_contact)
	next._crane_round = old._crane_round
	next.last_visible = old.last_visible
	next.concealed = old.concealed
	next.observed_hp.clear()
	next.explored.clear()
	for p in old.explored:
		if next._inside(p): next.explored[p] = old.explored[p]
	_transfer_cast(next)
	_transfer_props(next)
	if old.mission==a.mission:
		if a.mission=="relay": next.offline = old.offline.duplicate()
		if a.mission=="case":
			next.taken = old.taken
			next.carrier = old.carrier
			if old.carrier>=0: next.case_cell = next.units[old.carrier].pos
			elif old.taken: next.case_cell = old.case_cell
	error = _live_error(next)
	if error!="": return null
	next._refresh(true)
	return next

func sightings(next) -> bool:
	for guard in next.living_guards():
		for ally in next.units.slice(0,4):
			if ally.hp>0 and next._spots(guard,ally.pos):
				if not old: return true
				var prior:int = old.actor_ids.find(next.actor_ids[guard.id])
				if prior<0 or not old._spots(old.units[prior],old.units[ally.id].pos): return true
	return false

func settle(next) -> Array:
	var events := []
	for guard in next.living_guards(): next._observe(guard,events)
	return next._respond(events)

# Upgrade a copy of a fixed Dockside save. Closing F2 without applying
# leaves the original v6 checkpoint and the running battle untouched.
func dockside(battle) -> String:
	var base := Exchange.new()
	var design := L.blank(96,0)
	design.id = "dockside"
	design.title = "Dockside Exchange"
	design.targets[0] = base.TABLE
	design.exit_kind = "ferry"
	design.exit = base.exits[0]
	design.crane = base.crane_cell
	design.pace = "long"
	for i in 4: design.actors[i].p = base.units[i].pos
	for i in 3:
		var g := {"label":base.CREWS[i],"radio":-1,"rivals":[]}
		L.add(design,"crews",g)
	var keys:Array = design.crews.keys()
	for i in 3:
		var g:Dictionary = design.crews[keys[i]]
		if base.channels[i]>=0: g.radio = keys[base.channels[i]]
		for j in base.sides[i]: g.rivals.append(keys[j])
	for u in base.units.slice(4):
		var actor := L.actor(u.role,u.pos,keys[u.crew])
		actor.facing = u.facing
		actor.route = base.paths[u.id-4].slice(1)
		base.actor_ids.append(L.add(design,"actors",actor))
	for walk in base.walks:
		var person := L.actor("Civilian",walk[0])
		person.route = walk.slice(1)
		base.civilian_ids.append(L.add(design,"actors",person))
	var hall := L.item("room",Vector2i(42,39),"x",Vector2i(13,12))
	L.add(design,"objects",hall)
	for p in L.cells(hall.p,hall.span):
		if L.edge(hall,p)!="": hall.edges[p-hall.p] = base.props[p].kind if p in base.props else "door"
	for b in base.BLOCKS: L.add(design,"objects",L.item("block",Vector2i(b[0],b[1]),"x",Vector2i(b[2],b[3])))
	for p in base.props:
		var o:Dictionary = base.props[p]
		if p in base.structures: continue # A v6 fence is buried inside the warehouse at (24,10).
		if o.get("trailing",false) or Rect2i(hall.p,hall.span).has_point(p) and L.edge(hall,p)!="": continue
		L.add(design,"objects",L.item("aid" if p in base.aid else o.kind,p,o.axis))
	for y in 96:
		for x in 96:
			var p := Vector2i(x,y)
			if p in base.structures or Rect2i(hall.p,hall.span).has_point(p): continue
			if p in base.props:
				if base.props[p].kind=="car": design.terrain[p] = "parking"
				continue
			if L.STREETS[0].any(func(z):return abs(z-y)<=2) or L.STREETS[1].any(func(lane):return abs(lane-x)<=2):
				design.terrain[p] = "road"
	var grid := L.describe(design)
	for p in L.district_lamps(base):
		if L.curb(design,grid,p):
			L.add(design,"objects",L.item("lamp",p))
			grid.claimed[p] = -1
	var issue := L.validate(design)
	if issue!="": return issue
	if not base.restore(battle.dump()): return "Could not read the checkpoint"
	base.crew_ids = keys
	base.board = L.describe(design)
	reset(design,base)
	return ""
