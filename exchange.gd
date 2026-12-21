extends "res://sim.gd"
## The Dockside Exchange. Positions are in tiles, north is the waterfront.
const TABLE := Vector2i(48,45)
const FRAG_MIN := 2
const FRAG_MAX := 4
const BLOCKS := [
	[2,11,7,14],[12,14,3,6],[24,9,15,7],[42,11,5,14],[49,11,5,14],[57,9,7,10],[82,10,12,11],
	[13,30,10,6],[13,38,10,12],[2,32,6,13],[45,29,7,4],[81,26,3,13],[86,26,3,13],[91,26,3,13],
	[68,38,9,6],[68,46,9,9],[84,44,9,12],[4,59,6,11],[15,59,7,5],[15,68,7,5],[26,54,9,14],
	[39,58,3,9],[45,58,3,9],[51,58,3,9],[57,56,7,12],[69,64,4,4],[83,63,11,10],
	[2,79,17,6],[3,87,16,5],[23,77,9,16],[36,77,24,6],[36,85,11,8],[49,85,11,8],
	[65,79,10,14],[79,78,13,9],[79,90,13,3]
]
const AID := [Vector2i(22,61),Vector2i(77,53),Vector2i(41,21)]
const CREWS := ["Sellers","Buyers","Pier"]
const ROUTES := [
	[Vector2i(44,42),Vector2i(44,47)], [Vector2i(46,45),Vector2i(43,48)],
	[Vector2i(38,41),Vector2i(32,35),Vector2i(29,40)],
	[Vector2i(52,47),Vector2i(52,42)], [Vector2i(50,45),Vector2i(53,48)],
	[Vector2i(56,41),Vector2i(62,38),Vector2i(59,44)],
	[Vector2i(73,13),Vector2i(69,18)], [Vector2i(71,16),Vector2i(77,20)],
	[Vector2i(70,22),Vector2i(65,23),Vector2i(71,26)]
]

enum { CALM, SUSPICIOUS, ALERT }
const STATES := ["Calm","Suspicious","Alert"]
var concealed := true
var _danger := {}
var _danger_valid := false
var groups := []
var _new_contacts := {}
var routes := {}
var taken := false
var burning := {}
var supplies := {}
const WALKS := [[19,15,27,18],[26,23,33,23],[31,29,31,35],[39,38,46,38],[51,43,49,41],
	[45,51,50,53],[58,36,62,36],[76,12,76,20],[69,7,73,6],[25,51,24,58],[78,47,78,55]]
var people := []

const Layout = preload("res://layout.gd")
var layout := {}
var board := {}
var stairs := {}
var upper := {}
var mission := "case"
var exit_kind := "ferry"
var targets := [TABLE]
var offline := [false,false]
var last_visible := 0
var crew_ids := []
var paths := []
var walks := []
var crew_names := []
var aid := []
var crew_members := []
var channels := []
var sides := []
var actor_ids := []
var civilian_ids := []

func install(a:Dictionary,combat_seed:int) -> void:
	layout = a.duplicate(true)
	reset(combat_seed)

func _definition() -> void:
	structures = {}
	board = {}
	stairs = {}
	upper = {}
	actor_ids = [0,1,2,3]
	civilian_ids = []
	offline = [false,false]
	last_visible = 0
	mission = "case"
	exit_kind = "ferry"
	targets = [TABLE]
	crew_ids = [0,1,2]
	crew_names = CREWS.duplicate()
	aid = AID.duplicate()
	paths = ROUTES.duplicate()
	crew_members = [[4,5,6],[7,8,9],[10,11,12]]
	channels = [2,-1,0]
	sides = [[1],[0,2],[1]]
	walks = []
	if layout.is_empty():
		for w in WALKS: walks.append([Vector2i(w[0],w[1]),Vector2i(w[2],w[3])])
		return
	board = Layout.describe(layout)
	stairs = board.stairs
	upper = board.upper
	structures = board.solid.duplicate()
	extent = layout.size
	mission = layout.mission
	exit_kind = layout.exit_kind
	targets = layout.targets.duplicate()
	crane_cell = layout.crane
	bay_a = crane_cell.x+1
	bay_b = bay_a+4
	bay_z = crane_cell.y-3
	aid.clear()
	for p in board.props:
		if board.props[p].kind=="aid": aid.append(p)
	crew_ids = layout.crews.keys()
	crew_members.clear()
	crew_names.clear()
	channels.clear()
	sides.clear()
	for key in crew_ids:
		var g:Dictionary = layout.crews[key]
		crew_names.append(g.label)
		crew_members.append([])
		channels.append(crew_ids.find(g.radio))
		sides.append(g.rivals.map(func(r):return crew_ids.find(r)))
	paths.clear()
	for key in layout.actors:
		if key<4: continue
		var u:Dictionary = layout.actors[key]
		if u.role=="Civilian":
			walks.append([u.p]+u.route)
			civilian_ids.append(key)
		else:
			crew_members[crew_ids.find(u.crew)].append(actor_ids.size())
			actor_ids.append(key)
			paths.append([u.p]+u.route)


func reset(seed_value:int=42) -> void:
	extent = 96
	bay_a = 59
	bay_b = 63
	bay_z = 27
	crane_cell = Vector2i(58,30)
	_definition()
	_new_contacts.clear()
	routes.clear()
	concealed = true
	taken = false
	people.clear()
	for w in walks:
		people.append({"pos":w[0],"back":false,"waypoint":1%w.size(),"hp":3,"harm":0,
			"threat":INVALID,"hiding":false})
	burning.clear()
	supplies.clear()
	for p in aid: supplies[p] = 1
	groups = []
	for i in crew_ids.size():
		groups.append({"level":CALM,"goal":INVALID,"until":0,"seen":INVALID,"seen_round":0,
			"call":0,"report":INVALID,"sent":false,"missing":false,"blame":0,"responded":false,"blind":false})
	view_radius = 18
	weapon_range = 12
	throw_range = 8
	exchange = true
	super.reset(seed_value)
	for guard in units.slice(4): guard.grenades = 0

func _inside(cell:Vector2i) -> bool:
	return super._inside(cell) or cell in upper

func _place_units() -> void:
	_spawn("Mina","Scout",0,18,8,8)
	_spawn("Arda","Rifleman",0,20,8,9)
	_spawn("Nora","Medic",0,18,6,8)
	_spawn("Cem","Engineer",0,20,6,9)
	if not layout.is_empty():
		for i in 4: units[i].pos = layout.actors[i].p
	for i in paths.size():
		var p:Vector2i = paths[i][0]
		var face := (TABLE-p).sign() if i<6 else Vector2i.LEFT
		var role := "Lookout" if i%3==0 else "Gunman"
		if not layout.is_empty():
			var actor:Dictionary = layout.actors[actor_ids[i+4]]
			face = actor.facing
			role = actor.role
		_spawn(role,role,1,p.x,p.y,5 if role=="Lookout" else 4)
		units.back().waypoint = 1%paths[i].size()
		units.back().facing = face
		units.back().crew = crew_members.find_custom(func(ids):return i+4 in ids)

func patrol(id:int) -> int:
	return units[id].crew if id>=4 else -1

func officer(id:int) -> bool:
	return id>=4 and units[id].role=="Lookout"

func known_mark(_id:int) -> bool:
	return false

func members(i:int) -> Array:
	return crew_members[i].map(func(id):return units[id])

func _build_port() -> void:
	if not layout.is_empty():
		case_cell = targets[0]
		exits = Layout.exits(layout)
		for p in board.props:
			var piece:Dictionary = board.props[p]
			_prop("wall" if piece.kind=="aid" else piece.kind,p.x,p.y,piece.axis)
		return
	case_cell = TABLE
	exits = []
	for y in 2:
		for x in range(74,78): exits.append(Vector2i(x,y))
	for b in BLOCKS:
		for x in range(b[0],b[0]+b[2]):
			for z in range(b[1],b[1]+b[3]): structures[Vector2i(x,z)] = true
	# Meeting hall. The open north doors and two loading doors admit different angles.
	for z in [39,50]:
		for x in range(42,55):
			if x not in [47,48,49]: _prop("window" if x in [44,52] else "wall",x,z)
	for x in [42,54]:
		for z in range(40,50):
			if z not in [44,45,46]: _prop("window" if z==42 else "wall",x,z,"z")
	for x in [25,30,35]:
		for z in [21,22,24]: _prop("stall",x,z,"z")
	for x in [32,35,38]:
		for z in [28,30,31]: _prop("stall",x,z,"z")
	for x in range(57,69):
		if x not in [59,60,61,62,64,65,66]:
			_prop("fence",x,26)
			_prop("fence",x,29)
	for x in [57,58,67,68]: _prop("crate",x,27)
	for x in [11,12,13,14,21,22,23,24,25,26,27,34,35,36,37,38,39,40,65,66,67,68]:
		_prop("fence",x,10 if x<25 else 34)
	for c in [[15,5],[16,5],[21,10],[22,10],[16,13],[21,16],[17,19],[20,23],[22,24],
			[25,30],[28,32],[31,37],[33,39],[35,36],[37,36],[41,33],[40,37],[44,36],[49,35],
			[43,41],[46,42],[45,46],[50,48],[51,44],[53,40],[43,49],[48,46],[51,37],[56,45],
			[57,41],[55,37],[61,35],[58,32],[63,31],[68,28],[71,24],[69,21],[73,22],[79,15],
			[74,11],[71,8],[77,7],[78,4],[73,3],[70,3],[62,7],[41,8],[53,6],[9,26],[12,31],
			[25,44],[31,50],[36,54],[41,52],[50,54],[57,49],[65,46],[79,51],[24,60],[72,59]]:
		_prop("crate",c[0],c[1])
	for c in [[16,9],[22,18],[28,26],[40,30],[37,43],[45,44],[51,46],[56,39],[60,34],
			[70,17],[74,6],[68,9],[30,6],[51,8],[10,37],[26,40],[39,55],[54,52],[66,51],[80,43]]:
		_prop("car",c[0],c[1],"z")
	for c in [[21,18],[29,26],[39,43],[55,40],[62,34],[68,17],[32,6],[26,43],[67,51]]:
		_prop("drum",c[0],c[1])
	# Freight stacks and parked cars on the long outer approaches.
	for z in [4,27,49,57,70,75,87]:
		for x in range(4,94,7):
			var p := Vector2i(x,z)
			if x<13 or x>81 or z>55:
				if _solid(p) or _solid(p+Vector2i.RIGHT) or p in AID: continue
				_prop("car" if (x+z)%3==0 else "crate",x,z)
	for p in AID: _prop("wall",p.x,p.y,"z")

func _rivals(a:int,b:int) -> bool:
	return patrol(b) in sides[patrol(a)]

func hostile(a:Dictionary,b:Dictionary) -> bool:
	if a.team!=b.team: return true
	if a.team==0 or not _rivals(a.id,b.id): return false
	var start:int = groups[patrol(a.id)].blame
	return start>0 and round_no>=start

func _spots(guard:Dictionary,p:Vector2i,memory:=false) -> bool:
	var d:Vector2i = p-guard.pos
	var g:Dictionary = groups[patrol(guard.id)]
	var alert:bool = g.level==ALERT and not g.blind
	if d.length_squared() > (view_radius*view_radius if alert else 49): return false
	if not alert and d.length_squared()>4:
		if Vector2(guard.facing).normalized().dot(Vector2(d).normalized())<.5: return false
	return _attack_from(guard.pos,p,memory,view_radius).chance>0

func _refresh(terrain_changed:=false) -> void:
	_danger_valid = false
	super._refresh(terrain_changed)

# Use only the same knowledge available to the route forecast. Cache the
# union, so hovering several destinations does not recast every guard ray.
func danger_tiles() -> Dictionary:
	if not concealed or team!=0: return {}
	if _danger_valid: return _danger
	_danger.clear()
	for guard in units.slice(4):
		if guard.hp<=0 or guard.pos not in visible: continue
		var radius := view_radius if groups[patrol(guard.id)].level==ALERT else 7
		for y in range(guard.pos.y-radius,guard.pos.y+radius+1):
			for x in range(guard.pos.x-radius,guard.pos.x+radius+1):
				var p := Vector2i(x,y)
				if p in _danger or p not in visible or _known_solid(p): continue
				if _spots(guard,p,true): _danger[p] = true
	_danger_valid = true
	return _danger

func detection_tile(route:Array) -> Vector2i:
	if concealed and team==0:
		var danger := danger_tiles()
		for i in range(1,route.size()):
			if route[i] in danger: return route[i]
		return INVALID
	for p in route.slice(1):
		if p not in visible: continue
		for guard in units.slice(4):
			if guard.hp>0 and guard.pos in visible and _spots(guard,p,true): return p
	return INVALID

func path(id:int,cell:Vector2i,action:="move",direct:=false) -> Array:
	var route := super.path(id,cell,action,direct)
	if direct or not concealed or team!=0 or route.is_empty() or cell not in visible: return route
	if detection_tile(route)==INVALID or cell in danger_tiles(): return route
	var field := _reach(id)
	if not field.has("quiet"):
		var avoid := danger_tiles().duplicate()
		for u in units:
			if u.hp>0 and u.pos in visible: avoid[u.pos] = true
		var limit := maxi(STRIDE*units[id].ap,SPRINT if units[id].role=="Scout" else 0)
		field.quiet = _walk_field(units[id].pos,limit,avoid,true,true)
	var budget:int = SPRINT if action=="special" else STRIDE*field.cost.get(cell,0)
	if field.quiet.steps.get(cell,budget+1)>budget: return route
	var alternate := _path_to(field.quiet.parents,cell)
	# Never silently redirect the soldier into known reaction fire.
	return alternate if first_exposure(alternate)==INVALID else route

func _alert(g:Dictionary,p:Vector2i,level:int) -> void:
	if level<g.level and g.until>=round_no: return
	g.level = level
	g.goal = p
	g.until = round_no+(3 if level==ALERT else 2)

func _observe(guard:Dictionary,events:Array) -> int:
	if guard.hp<=0: return -1
	var g:Dictionary = groups[patrol(guard.id)]
	var best := -1
	var high := -1
	for target in units:
		if target.hp<=0 or not hostile(guard,target) or not _spots(guard,target.pos): continue
		var value:int = _attack_from(guard.pos,target.pos).chance
		if target.id==carrier: value += 12
		if value>high:
			best = target.id
			high = value
		if target.team==0:
			# Keep tracking the soldier who triggered the response until
			# the order ends or they disappear behind cover.
			var crew := patrol(guard.id)
			g.blind = false
			if not g.responded and _new_contacts.get(crew,-1)<0:
				_new_contacts[crew] = target.id
			if _new_contacts.get(crew,target.id)!=target.id: continue
			if concealed:
				concealed = false
				events.append(_event("notice",-1,target.pos,"%s spotted • Squad exposed" % target.name))
				events.back().exposed = true
			_last_contact = target.pos
			g.seen = target.pos
			g.seen_round = round_no
	if best>=0:
		_alert(g,units[best].pos,ALERT)
	elif taken and not g.missing and _spots(guard,targets[0]):
		g.missing = true
		if g.level!=ALERT: _alert(g,targets[0],SUSPICIOUS)
	return best

func _step_taken(u:Dictionary,previous:Vector2i,events:Array) -> void:
	var hidden := concealed
	if u.team==0:
		for guard in units.slice(4): _observe(guard,events)
	else:
		if Layout.upstairs(u.pos)==Layout.upstairs(previous):
			u.facing = (u.pos-previous).sign()
		_observe(u,events)
		for guard in units.slice(4):
			if hostile(guard,u): _observe(guard,events)
	if hidden and not concealed:
		# The simulation has already stepped onto this tile, but the
		# playback segment is emitted later, at the next interruption.
		events.back().step = u.pos

func _move_segment(id:int,route:Array,events:Array) -> void:
	super._move_segment(id,route,events)
	if Layout.upstairs(route[0])!=Layout.upstairs(route.back()):
		events.back().type = "stairs"
		events.back().text = label_for(units[id])+(" • Upstairs" if Layout.upstairs(route.back()) else " • Ground floor")
	if events.size()<2: return
	var previous:Dictionary = events[-2]
	if not previous.has("step"): return
	events.back().spotted = previous
	events.remove_at(events.size()-2)

# This response is independent of side, AP, weapons and normal reactions.
# Reserve the whole path to keep concurrent runners out of one another.
func _cover_run(u:Dictionary,threat:Vector2i,reserved:Dictionary,crossings:Dictionary) -> Array:
	var current := cover(u.pos,threat)
	if current==2: return [u.pos]
	var field := _walk_field(u.pos,STRIDE,reserved,false)
	var chosen := [u.pos]
	var high := 0
	for p in field.steps:
		var protection := cover(p,threat)
		if protection<=current or p in burning: continue
		var score:int = protection*100-field.steps[p]*5
		if _clear(threat,p): score -= 12
		if score<=high: continue
		var route := _path_to(field.parents,p)
		var clear := true
		for i in range(1,route.size()):
			if route[i]+route[i-1] in crossings:
				clear = false
				break
		if clear:
			high = score
			chosen = route
	for i in range(1,chosen.size()):
		reserved[chosen[i]] = true
		crossings[chosen[i]+chosen[i-1]] = true
	return chosen

func _respond(events:Array) -> Array:
	_check_outcome()
	if _new_contacts.is_empty(): return events
	var triggered := _new_contacts
	_new_contacts = {}
	if outcome!="": return events
	var reserved := {}
	for u in units:
		if u.hp>0: reserved[u.pos] = true
	for i in triggered: groups[i].responded = true
	var crossings := {}
	var response := _event("contact",-1,INVALID,"")
	response.runs = []
	for u in units.slice(4):
		if u.hp<=0 or patrol(u.id) not in triggered: continue
		var g:Dictionary = groups[patrol(u.id)]
		var threat:Vector2i = g.goal if triggered[patrol(u.id)]<0 else g.seen
		if upper.get(u.pos)!=upper.get(threat): continue
		var route := _cover_run(u,threat,reserved,crossings)
		u.pos = route.back()
		if threat!=u.pos: u.facing = (threat-u.pos).sign()
		response.runs.append({"id":u.id,"path":route})
	_refresh()
	if not response.runs.is_empty(): events.append(response)
	return events

# Hearing a shot, coming under fire and identifying a shooter convey
# different information. A blind alert keeps the guard's normal sight cone.
func _incoming(crew:int,impact:Vector2i) -> void:
	var g:Dictionary = groups[crew]
	if g.seen_round!=round_no and crew not in _new_contacts:
		g.blind = g.seen_round==0
		_alert(g,impact,ALERT)
	if not g.responded and crew not in _new_contacts: _new_contacts[crew] = -1

func _bullet(id:int,origin:Vector2i,end:Vector2i) -> void:
	# Clip before damaging scenery. A car destroyed by this shot still
	# shields someone beyond it. Corner pairs follow the visibility ray.
	for offset in _ray(end-origin):
		if offset is Array:
			if not (_opaque(origin+offset[0]) and _opaque(origin+offset[1])): continue
			end = origin+offset[0]
			break
		if _opaque(origin+offset):
			end = origin+offset
			break
	if end==origin: return
	for u in units.slice(4):
		if u.hp<=0 or id==u.id or (id>=4 and patrol(id)==patrol(u.id)): continue
		var close := Geometry2D.get_closest_point_to_segment(Vector2(u.pos),Vector2(origin),Vector2(end))
		if close.distance_squared_to(Vector2(u.pos))>1.001: continue
		if Vector2(u.pos-end).dot(Vector2(end-origin))>0 or not _clear(origin,u.pos): continue
		_incoming(patrol(u.id),end)

func _hurt(victim_id:int,amount:int,events:Array) -> void:
	var victim:Dictionary = units[victim_id]
	if amount>0 and victim.hp>0 and victim.team==1:
		_incoming(patrol(victim_id),victim.pos)
		for w in units.slice(4):
			if w.hp>0 and w.pos.distance_squared_to(victim.pos)<=25 and _sees(w.pos,victim.pos):
				_incoming(patrol(w.id),victim.pos)
	super._hurt(victim_id,amount,events)
	var u:Dictionary = units[victim_id]
	if officer(victim_id) and u.hp<=0:
		var g:Dictionary = groups[patrol(victim_id)]
		if g.call>0 and u.pos in visible:
			events.append(_event("notice",-1,u.pos,"Radio interrupted • No reinforcements"))
		g.call = 0
		g.report = INVALID


func _radio(u:Dictionary,g:Dictionary,events:Array) -> bool:
	var channel:int = channels[patrol(u.id)]
	if channel<0: return false
	var other:Dictionary = groups[channel]
	if g.call>0 and g.call<=round_no:
		_alert(other,g.report,ALERT)
		g.call = 0
		g.report = INVALID
		g.sent = true
		if u.pos in visible: events.append(_event("notice",u.id,u.pos,"Call complete • Last sighting relayed"))
	elif g.seen_round>=maxi(1,round_no-1) and g.level==ALERT and not g.sent and other.level!=ALERT:
		g.report = g.seen
		g.call = round_no+1
		u.ap = 0
		u.finished = true
		if u.pos in visible: events.append(_event("notice",u.id,u.pos,"Radio • Drop %s before the next enemy turn" % u.name))
		return true
	return false

# Nearby allies reuse a reverse distance field around buildings.
func _advance(u:Dictionary,goal:Vector2i,fighting:bool) -> Array:
	if u.pos==goal: return []
	# Route each leg on its own floor. Patrols and alerted reinforcements
	# use the same stairs, costs and overwatch checkpoints as the squad.
	if upper.get(u.pos)!=upper.get(goal):
		var best_distance := 100000
		var next := INVALID
		for p in stairs:
			if upper.get(p)!=upper.get(u.pos): continue
			if not Layout.upstairs(p) and upper.get(stairs[p])!=upper.get(goal): continue
			var distance := _distance(u.pos,p)+_distance(Layout.footprint(stairs[p]),Layout.footprint(goal))
			if distance<best_distance and _landing(p)!=INVALID:
				best_distance = distance
				next = p
		if next==INVALID: return []
		if preview(u.id,"interact",next).ok: return act(u.id,"interact",next)
		goal = next
		fighting = false
	var choice:Vector2i = u.pos
	var limit := _distance(u.pos,goal)
	if not fighting and not routes.get(goal,{}).has(u.pos):
		# A nearby guard may have cached only the last few steps. Expand
		# around obstacles until this guard can follow a real route too.
		var radius := limit+STRIDE
		while true:
			var field := _distances(goal,radius)
			routes[goal] = field
			if field.has(u.pos): break
			if not field.values().has(radius): return []
			radius *= 2
	var best := -10000
	var steps:Dictionary = _reach(u.id).steps
	for p in steps:
		if steps[p]>STRIDE: continue
		var score:int
		if fighting:
			# Keep a good firing position instead of shuffling every turn.
			score = _attack_from(p,goal).chance+cover(p,goal)*18-absi(_distance(p,goal)-4)*4
			if p!=u.pos: score -= 6+steps[p]
		else:
			if p not in routes[goal]: continue
			var gap:int = routes[goal][p]
			score = -gap*10-steps[p]
			if groups[patrol(u.id)].level==ALERT: score += cover(p,goal)*3
		if score>best:
			best = score
			choice = p
	if choice==u.pos: return []
	return act(u.id,"move",choice)

func ai_step() -> Array:
	if team!=1 or outcome!="": return []
	var events := []
	for u in units:
		if not _can_act(u.id): continue
		var g:Dictionary = groups[patrol(u.id)]
		var contact := _observe(u,events)
		if not _new_contacts.is_empty(): return _respond(events)
		if officer(u.id) and u.ap==2 and _radio(u,g,events):
			if events.is_empty(): continue
			return events
		if g.level==CALM:
			var path_points:Array = paths[u.id-4]
			var p:Vector2i = path_points[u.waypoint]
			# Negotiators break away to inspect their cars. Their lookouts
			# check the side doors, leaving a short gap on the central aisle.
			if layout.is_empty() and u.id in [4,5,7,8]:
				var outward := round_no%6 in [4,5,0]
				var side := -1 if u.id<7 else 1
				p = Vector2i(48+side*4,42 if officer(u.id) else 47) if outward else path_points[0]
				events.append_array(_advance(u,p,false))
				if u.hp>0 and g.level==CALM:
					u.facing = Vector2i(side,0) if outward else (TABLE-u.pos).sign()
					if u.facing==Vector2i.ZERO: u.facing = Vector2i.UP
					_observe(u,events)
			elif (round_no+u.id)%3!=0:
				events.append_array(_advance(u,p,false))
				if _distance(u.pos,p)<=1:
					u.waypoint = (u.waypoint+1)%path_points.size()
			u.ap = 0
		elif contact>=0:
			var target:Vector2i = units[contact].pos
			u.facing = (target-u.pos).sign()
			var move := _advance(u,target,true) if u.ap==2 else []
			if not move.is_empty():
				events.append_array(move)
			elif _attack_from(u.pos,target).chance>0:
				events.append_array(act(u.id,"attack",target))
			else:
				events.append_array(act(u.id,"overwatch",u.pos))
		else:
			var advance := _advance(u,g.goal,false) if u.ap==2 else []
			if advance.is_empty() and g.level==ALERT and _distance(u.pos,g.goal)<=weapon_range:
				events.append_array(act(u.id,"overwatch",u.pos))
			elif advance.is_empty():
				u.ap = 0
			else:
				events.append_array(advance)
		if not events.is_empty() or not _new_contacts.is_empty(): return _respond(events)
	return end_turn()

func end_turn() -> Array:
	if outcome!="": return []
	_danger_valid = false
	var events := []
	if team==1: _civil_turn(events)
	if team==0:
		for p in burning.keys():
			if p in burning and burning[p].due<=round_no:
				_blast(burning[p].owner,p,false,events)
		if not events.is_empty(): _refresh(true)
	_check_outcome()
	if outcome!="": return _respond(events)
	events.append_array(super.end_turn())
	routes.clear()
	if team==0:
		for g in groups:
			if g.until<round_no and g.level>CALM:
				g.level -= 1
				g.until = round_no+1
				if g.level==CALM: g.goal = INVALID
	for guard in units.slice(4): _observe(guard,events)
	return _respond(events)


func gun_radius(id:int) -> int:
	return 7 if units[id].role in ["Scout","Medic","Lookout"] else 11

func _noise(p:Vector2i,radius:int,events:Array,source:=-1) -> void:
	if radius>=7 and radius!=13:
		for c in people:
			if c.hp<=0 or c.pos.distance_squared_to(p)>mini(radius,10)**2: continue
			if c.threat==INVALID:
				if c.pos in visible: events.append(_event("scream",-1,c.pos,"Bystanders fleeing"))
				_noise(c.pos,5,events)
			c.threat = p
			c.hiding = false
	var nearest := 999
	var ear := INVALID
	for u in units:
		if u.hp<=0: continue
		var d:int = u.pos.distance_squared_to(p)
		if u.team==0:
			if d<nearest:
				nearest = d
				ear = u.pos
			continue
		if d>radius*radius: continue
		if radius<16 and source>=4 and not _rivals(u.id,source): continue
		var g:Dictionary = groups[patrol(u.id)]
		if g.level!=ALERT: _alert(g,p,SUSPICIOUS)
	if p in visible or source in [0,1,2,3] and units[source].pos==p:
		var wave := _event("wave",-1,p,"")
		wave.radius = radius
		if radius in [7,11] and source>=0: wave.gun = source
		events.append(wave)
	elif ear!=INVALID and nearest<=radius*radius:
		var d := p-ear
		var direction := ("east" if d.x>0 else "west") if absi(d.x)>absi(d.y) else ("south" if d.y>0 else "north")
		events.append(_event("heard",-1,INVALID,("Blast" if radius>=16 else "Noise")+" to the "+direction))

# A witness needs both a plausible direction and a visible rival. Never pass
# the actual hidden shooter to an investigator as a confirmed target.
func _evidence(id:int,impact:Vector2i,victim:int,events:Array) -> void:
	var origin:Vector2i = units[id].pos
	for i in groups.size():
		if victim>=0 and (victim<4 or patrol(victim)!=i): continue
		if victim<0 and (not props.has(impact) or props[impact].kind!="car"): continue
		if id>=4 and i not in sides[patrol(id)]: continue
		var witness := false
		var suspect := -1
		var g:Dictionary = groups[i]
		for w in members(i):
			if w.hp<=0: continue
			if _spots(w,origin):
				witness = true
				if id>=4 and g.blame==0:
					# An identified rival firing on this crew is direct evidence.
					g.blame = round_no+1
					_alert(g,origin,ALERT)
					if w.pos in visible:
						events.append(_event("notice",-1,w.pos,"%s saw the attack • Return fire next round" % crew_names[i]))
				_observe(w,events)
				break
			if w.id!=victim and (w.pos.distance_squared_to(impact)>25 or not _sees(w.pos,impact)): continue
			for rival in units.slice(4):
				if rival.hp<=0 or not _rivals(w.id,rival.id) or not _spots(w,rival.pos): continue
				if Vector2(origin-impact).normalized().dot(Vector2(rival.pos-impact).normalized())>=.75:
					suspect = rival.id
					break
		if witness or suspect==-1 or g.blame!=0: continue
		g.blame = round_no+1
		_alert(g,units[suspect].pos,SUSPICIOUS)
		if impact in visible and members(i).any(func(w):return w.hp>0 and w.pos in visible):
			events.append(_event("notice",-1,impact,"%s suspect betrayal • Retaliation next round" % crew_names[i]))

func _stray(origin:Vector2i,target:Vector2i,memory:bool) -> Vector2i:
	var line := Vector2(target-origin).normalized()
	for step in [-1,1,2]:
		var p := target+Vector2i((line*step).round())
		if not _inside(p) or (memory and p not in visible): break
		if p in structures or p in container_cells: break
		if _has_prop(p): return p
	return INVALID

func _attack(id:int,victim_id:int,events:Array,reaction:=false) -> void:
	var start := events.size()
	var origin:Vector2i = units[id].pos
	super._attack(id,victim_id,events,reaction)
	var shot:Dictionary = events[start]
	if shot.hit:
		_bullet(id,origin+shot.lean,shot.cell+shot.target_lean)
		_evidence(id,shot.cell,victim_id,events)
	else:
		var stray := _stray(origin+shot.lean,shot.cell,false)
		if victim_id>=4: _incoming(patrol(victim_id),shot.cell)
		_bullet(id,origin+shot.lean,stray if stray!=INVALID else shot.cell+shot.target_lean)
		if stray!=INVALID:
			_damage_prop(id,stray,1,events)
			_evidence(id,stray,-1,events)
			if stray in visible: shot.stray = stray
	_noise(origin,gun_radius(id),events,id)

# A teammate on the landing can make room on the next tile. Never put
# two actors on one tile or step through a blocked corner on arrival.
func _landing(cell:Vector2i,known:=false) -> Vector2i:
	var top:Vector2i = stairs[cell]
	for d in [Vector2i.ZERO]+Layout.CARDINAL:
		var q:Vector2i = top+d
		if not _inside(q) or _solid(q): continue
		var id := unit_at(q)
		if id<0 or known and team==0 and id>=4 and q not in visible: return q
	return INVALID

func using_stairs(cell:Vector2i) -> bool:
	return cell in stairs and not (mission=="case" and carrier<0 and cell==case_cell and team==0)

func act(id:int,action:String,cell:Vector2i,direct:=false) -> Array:
	if action=="interact" and using_stairs(cell):
		if not preview(id,action,cell).ok: return []
		var landing := _landing(cell)
		if landing==INVALID: return [_event("notice",id,cell,"Stairs blocked • Try the other landing")]
		var changes := []
		units[id].ap -= 1
		_move(id,[landing],changes)
		_refresh(_has_terrain_event(changes))
		if not _check_outcome():
			for guard in units.slice(4): _observe(guard,changes)
		return _respond(changes)
	if mission=="relay" and action=="interact" and cell in targets:
		if not preview(id,action,cell).ok: return []
		var index := targets.find(cell)
		offline[index] = true
		units[id].ap -= 1
		_frontier.clear()
		var order := [_event("interact",id,cell,"Relay %s disabled" % ["A" if index==0 else "B"])]
		if not _check_outcome():
			for guard in units.slice(4): _observe(guard,order)
		return _respond(order)
	if action=="interact" and cell in supplies and preview(id,action,cell).ok:
		var u:Dictionary = units[id]
		var amount := mini(4,u.max_hp-u.hp)
		u.hp += amount
		u.ap -= 1
		supplies[cell] = 0
		_frontier.clear()
		var heal := _event("interact",id,cell,"%s used the wall kit • +%d HP" % [u.name,amount])
		heal.heal = amount
		return [heal]
	if action=="grenade":
		if not preview(id,action,cell).ok: return []
		var u:Dictionary = units[id]
		u.grenades = 0
		u.ap = 0
		u.finished = true
		var result := [_event("grenade",id,cell,"%s • Grenade" % u.name)]
		_blast(id,cell,true,result)
		_refresh(true)
		if _check_outcome(): return _respond(result)
		for guard in units.slice(4): _observe(guard,result)
		return _respond(result)
	var against_prop := action=="attack" and _has_prop(cell)
	if against_prop:
		var shot := preview(id,action,cell)
		if shot.ok: _bullet(id,units[id].pos+shot.get("lean",Vector2i.ZERO),cell)
	var events := super.act(id,action,cell,direct)
	if events.is_empty(): return events
	if against_prop:
		_evidence(id,cell,-1,events)
		_noise(units[id].pos,gun_radius(id),events,id)
	if events[0].type=="crane":
		_noise(crane_cell,13,events)
		routes.clear()
	if not taken and carrier>=0: taken = true
	if _check_outcome(): return _respond(events)
	for guard in units.slice(4): _observe(guard,events)
	return _respond(events)

func living_guards() -> Array:
	return units.slice(4).filter(func(u):return u.hp>0)

func _check_outcome() -> bool:
	if outcome!="": return true
	if not units.slice(0,4).any(func(u):return u.hp>0):
		outcome = "defeat"
	elif mission=="clear":
		var alive := living_guards()
		if alive.is_empty(): outcome = "victory"
		elif alive.any(func(u):return u.pos in visible): last_visible = round_no
	elif mission=="relay" and offline.all(func(value):return value):
		outcome = "victory"
	return outcome!=""

func search_hint() -> Vector2i:
	if mission!="clear" or round_no-maxi(1,last_visible)<2: return INVALID
	var alive := living_guards()
	if alive.is_empty() or alive.any(func(u):return u.pos in visible or u.crew!=alive[0].crew): return INVALID
	# Quantize to the centre of a whole 12 x 12 sector. Never give the
	# camera or the HUD an individual guard's tile.
	return (alive[0].pos/12)*12+Vector2i(6,6)

func destination() -> Vector2i:
	if mission=="relay": return targets[1] if offline[0] else targets[0]
	if mission=="clear":
		var hint := search_hint()
		return targets[0] if hint==INVALID else hint
	return case_cell if carrier<0 else exits[1]

func departure() -> String:
	return ["Take the ferry","Board the van","Ride the lift","Leave the dock"][Layout.EXITS.find(exit_kind)]

func task() -> String:
	if mission=="clear": return "Clear area  •  %d left" % living_guards().size()
	if mission=="relay": return "Disable relays  •  %d/2" % offline.count(true)
	if carrier>=0: return "Reach the "+exit_kind
	return "Recover the case"

func briefing() -> String:
	if mission=="relay": return "Disable both relays • Stand beside each station and press Space for 1 AP."
	if mission=="clear": return "Neutralize all hostile crews. Protect civilians. No extraction required."
	return "Recover the case and gather every survivor at the "+exit_kind+"."

# Departure belongs to the squad. An exhausted or finished soldier can
# still be selected when the last teammate reaches the boarding zone.
func boarding() -> Dictionary:
	var missing:Array[String] = []
	var living := 0
	for u in units.slice(0,4):
		if u.hp<=0: continue
		living += 1
		if u.pos not in exits: missing.append(u.name)
	var ready:bool = mission=="case" and team==0 and outcome=="" and carrier>=0 and units[carrier].hp>0 and missing.is_empty()
	return {"ready":ready,"count":living-missing.size(),"total":living,"missing":missing}

func take_ferry() -> Array:
	if not boarding().ready: return []
	outcome = "victory"
	return [_event("depart",-1,exits[1],"Squad aboard • Case delivered")]

func interaction_cell(id:int) -> Vector2i:
	if mission=="relay":
		for p in targets:
			if preview(id,"interact",p).ok: return p
	var objective := super.interaction_cell(id)
	if objective!=INVALID: return objective
	for p in supplies:
		if preview(id,"interact",p).ok: return p
	if team==0 and _can_act(id):
		for d in DIRECTIONS:
			var p:Vector2i = units[id].pos+d
			if p in stairs and p in visible and preview(id,"interact",p).ok: return p
	return INVALID

func _base(p:Vector2i) -> Vector2i:
	return props[p].other if props[p].get("trailing",false) else p

func _volatile(p:Vector2i,memory:=false) -> bool:
	if p not in props or props[p].kind not in ["car","drum"]: return false
	if memory and p not in visible: return observed_hp.get(p,0)>0
	return _has_prop(p)

# Use a queue, including each wreck once even if several blasts reach both halves.
# Preview walks the known part of the same queue, without changing any HP.
func explosions(center:Vector2i,grenade:bool,memory:bool) -> Array:
	var queue := [center if grenade else _base(center)]
	var visited := {} if grenade else {queue[0]:true}
	var result := []
	while not queue.is_empty():
		var c:Vector2i = queue.pop_front()
		var primary := grenade and result.is_empty()
		var area := []
		var origins := [c]
		if not primary and props[c].has("other"): origins.append(props[c].other)
		for origin in origins:
			for d in [Vector2i.ZERO]+DIRECTIONS:
				var p:Vector2i = origin+d
				if not _inside(p) or p in structures or p in area: continue
				if memory and p not in visible and p not in observed_hp: continue
				if d.x and d.y and _sight_at(origin+Vector2i(d.x,0),memory)==Sight.BLOCKED and _sight_at(origin+Vector2i(0,d.y),memory)==Sight.BLOCKED: continue
				# Remember a known fuel source across fog without consulting live
				# HP or disclosing the people now standing beside it.
				if not memory or p in visible: area.append(p)
				if _volatile(p,memory) and _base(p) not in visited:
					visited[_base(p)] = true
					queue.append(_base(p))
		result.append({"center":c,"area":area,"primary":primary,
			"damage":FRAG_MIN if primary else 3,"maximum":FRAG_MAX if primary else 3})
	return result

func _blast(id:int,p:Vector2i,grenade:bool,events:Array) -> void:
	var blasts := explosions(p,grenade,false)
	for blast in blasts:
		var effect:Dictionary
		if blast.primary:
			effect = events.back()
		else:
			effect = _event("blast",-1,blast.center,"Secondary explosion")
			effect.area = blast.area
			events.append(effect)
		var first := events.size()
		if not blast.primary:
			burning.erase(blast.center)
			super._damage_prop(id,blast.center,9,events)
		var radius := 16 if blast.primary else 20
		_noise(blast.center,radius,events,id)
		for i in people.size():
			var c:Dictionary = people[i]
			if c.hp<=0 or c.pos not in blast.area: continue
			var damage := _rng.randi_range(FRAG_MIN,FRAG_MAX) if blast.primary else 3
			damage = mini(c.hp,damage)
			c.hp -= damage
			if id in [0,1,2,3]: c.harm = 2 if c.hp==0 else 1
			if c.pos in visible:
				var harm := _event("notice",-1,c.pos,"Civilian killed" if c.hp==0 else "Civilian injured")
				harm.person = i
				harm.damage = damage
				harm.fatal = c.hp==0
				events.append(harm)
		for cell in blast.area:
			var victim := unit_at(cell)
			if victim>=0:
				_hurt(victim,_rng.randi_range(FRAG_MIN,FRAG_MAX) if blast.primary else 3,events)
			if _has_prop(cell) and not _volatile(cell):
				super._damage_prop(id,cell,1 if props[cell].kind=="wall" else 2,events)
		# Keep the event history for game logic, but give playback a single
		# impact frame with the state of this blast, before the next one.
		effect.impacts = []
		for i in range(first,events.size()):
			var e:Dictionary = events[i]
			if e.type not in ["hit","down","prop","notice","scream"]: continue
			e.simultaneous = true
			if e.type=="prop":
				e.health = props[e.cell].hp
				if e.cell not in visible and props[e.cell].get("other",INVALID) not in visible: continue
			elif e.cell not in visible and e.id not in [0,1,2,3]: continue
			effect.impacts.append(e)
	routes.clear()

func _damage_prop(id:int,cell:Vector2i,damage:int,events:Array) -> void:
	routes.clear()
	if not _volatile(cell):
		super._damage_prop(id,cell,damage,events)
		return
	var base := _base(cell)
	if props[base].kind=="drum" or damage>=props[base].hp:
		_blast(id,base,false,events)
		return
	super._damage_prop(id,base,damage,events)
	burning[base] = {"owner":id,"due":round_no+1}
	if base in visible or props[base].other in visible:
		events.append(_event("notice",-1,cell,"Car burning • Explodes after your next turn or on another hit"))

func preview(id:int,action:String,cell:Vector2i) -> Dictionary:
	if action=="interact" and using_stairs(cell):
		if not _can_act(id): return _no("Stairs need 1 AP")
		var pos:Vector2i = units[id].pos
		if _distance(pos,cell)>1 or not _clear(pos,cell): return _no("Stand beside the stairs")
		if pos!=cell and (unit_at(cell)>=0 or pos.x!=cell.x and pos.y!=cell.y and
				(_solid(Vector2i(pos.x,cell.y)) or _solid(Vector2i(cell.x,pos.y)))):
			return _no("Stair entrance blocked")
		if _landing(cell,true)==INVALID: return _no("Landing blocked")
		return _yes("Go downstairs" if Layout.upstairs(cell) else "Go upstairs",1)
	if action=="interact" and mission=="relay" and cell in targets:
		if offline[targets.find(cell)]: return _no("Relay already offline")
		if team!=0 or not _can_act(id): return _no("Disable relay • 1 AP required")
		if _distance(units[id].pos,cell)!=1 or not _clear(units[id].pos,cell): return _no("Stand beside the relay")
		return _yes("Disable relay quietly",1)
	if action=="interact" and mission!="case" and cell==case_cell: return _no("Search the district")
	if action=="interact" and cell==INVALID: return _no("No objective here")
	if action=="interact" and cell in exits and (carrier>=0 or cell!=case_cell):
		return _no("Gather the squad • "+departure())
	if action=="interact" and cell in supplies:
		if team!=0 or not _can_act(id): return _no("Wall kit needs 1 AP")
		var u:Dictionary = units[id]
		if _distance(u.pos,cell)>1 or not _clear(u.pos,cell): return _no("Stand beside the wall kit")
		if supplies[cell]==0: return _no("Wall kit empty")
		if u.hp==u.max_hp: return _no("Already at full health")
		return _yes("Wall kit • +%d HP" % mini(4,u.max_hp-u.hp),1)
	var info := super.preview(id,action,cell)
	if not info.ok or team!=0: return info
	if action=="interact" and cell==crane_cell: info.noise = 13
	var risk := INVALID
	var grenade := action=="grenade"
	if grenade:
		info.noise = 16
		info.damage = FRAG_MIN
		info.maximum = FRAG_MAX
		risk = cell
	elif action=="attack" or (action=="special" and units[id].role=="Engineer"):
		if action=="attack": info.noise = gun_radius(id)
		if _volatile(cell): risk = cell
		elif info.chance<100:
			var stray := _stray(units[id].pos+info.lean,cell,true)
			if stray!=INVALID:
				info.stray = stray
				if _volatile(stray): risk = stray
	if risk==INVALID: return info
	info.blasts = explosions(risk,grenade,true)
	info.area = []
	info.victims = []
	info.friendly = false
	info.bystanders = 0
	info.delayed = not grenade and props[risk].kind=="car" and props[risk].hp>1 and action=="attack"
	for blast in info.blasts:
		for p in blast.area:
			if p in info.area: continue
			info.area.append(p)
			for c in people:
				if c.pos==p and c.hp>0:
					info.bystanders += 1
					info.friendly = true
			var victim := unit_at(p)
			if victim>=0:
				info.victims.append(victim)
				if victim<4: info.friendly = true
	return info

func _civil_turn(events:Array) -> void:
	# Bystanders never own a movement tile, fire a reaction or become a target.
	for i in people.size():
		var c:Dictionary = people[i]
		if c.hp<=0: continue
		var w:Array = walks[i]
		var goal:Vector2i = w[c.waypoint]
		if c.pos==goal and c.threat==INVALID:
			c.waypoint = (c.waypoint+1)%w.size()
			continue
		var fleeing:bool = c.threat!=INVALID
		if c.hiding and cover(c.pos,c.threat)>0 and unit_at(c.pos)<0: continue
		c.hiding = false
		var route := [c.pos]
		for step in (5 if fleeing else 2):
			var choice:Vector2i = c.pos
			var best := -10000
			for d in DIRECTIONS:
				var p:Vector2i = c.pos+d
				if not _inside(p) or _solid(p) or unit_at(p)>=0 or p in route: continue
				if d.x and d.y and (_solid(Vector2i(c.pos.x,p.y)) or _solid(Vector2i(p.x,c.pos.y))): continue
				if people.any(func(other): return other.pos==p): continue
				var score := -p.distance_squared_to(goal)
				if fleeing:
					score = p.distance_squared_to(c.threat)+cover(p,c.threat)*40
				if score>best:
					best = score
					choice = p
			if c.pos==choice: break
			c.pos = choice
			route.append(choice)
			if fleeing and cover(c.pos,c.threat)>0 and _distance(c.pos,c.threat)>2:
				c.hiding = true
				break
			if not fleeing and c.pos==goal:
				c.back = not c.back
				c.waypoint = (c.waypoint+1)%w.size()
				break
		if route.size()>1 and route.any(func(p): return p in visible):
			var walk := _event("walk",-1,c.pos,"")
			walk.person = i
			walk.path = route
			events.append(walk)

func rating() -> Dictionary:
	var tally := {"injured":0,"lost":0,"gang":0,"score":100}
	for c in people:
		if c.harm==2: tally.lost += 1
		elif c.harm==1: tally.injured += 1
		elif c.hp<3: tally.gang += 1
	tally.score = maxi(0,100-10*tally.injured-25*tally.lost)
	return tally


func dump() -> Dictionary:
	var data := super.dump()
	data.version = 6 if layout.is_empty() else 7
	if data.version==7: data.layout = layout.duplicate(true)
	data.mission = "exchange"
	data.concealed = concealed
	data.taken = taken
	data.offline = offline.duplicate()
	data.last_visible = last_visible
	data.groups = groups.duplicate(true)
	data.people = people.duplicate(true)
	data.burning = burning.duplicate(true)
	data.supplies = supplies.duplicate()
	return data

func _valid_snapshot(data:Dictionary) -> bool:
	if data.get("mission")!="exchange" or not super._valid_snapshot(data): return false
	if data.version==7:
		if not data.get("offline") is Array or data.offline.size()!=2 or not data.offline.all(func(x):return x is bool): return false
		if not data.get("last_visible") is int or data.last_visible<0 or data.last_visible>data.round_no: return false
		if mission!="case" and (data.carrier!=-1 or data.get("taken")!=false or data.case_cell!=targets[0]): return false
		if mission!="relay" and true in data.offline: return false
	if not data.get("concealed") is bool or not data.get("taken") is bool: return false
	if not data.get("groups") is Array or data.groups.size()!=crew_ids.size(): return false
	if not data.get("people") is Array or data.people.size()!=walks.size(): return false
	if not data.get("burning") is Dictionary or not data.get("supplies") is Dictionary: return false
	if data.supplies.size()!=aid.size(): return false
	for p in aid:
		if data.supplies.get(p) not in [0,1]: return false
	for p in data.explored:
		if not p is Vector2i or not _inside(p): return false
	for p in data.burning:
		var fire = data.burning[p]
		if not fire is Dictionary or p not in props or _base(p)!=p or props[p].kind!="car" or data.props[p].hp!=1: return false
		if not fire.get("owner") is int or fire.owner<(-1 if data.version==7 else 0) or fire.owner>=units.size(): return false
		if not fire.get("due") is int or fire.due<data.round_no or fire.due>data.round_no+2: return false
	for p in props:
		if props[p].kind!="car": continue
		if data.props[p].hp!=data.props[props[p].other].hp: return false
		if (data.props[p].hp==1)!=(_base(p) in data.burning): return false
	var occupied := {}
	for u in data.units:
		if u.hp>0:
			if u.pos in structures or u.pos in data.container_cells or u.pos in occupied: return false
			if u.pos in props and data.props[u.pos].hp>0: return false
			occupied[u.pos] = true
		if u.team==1:
			if u.get("crew",patrol(u.id))!=patrol(u.id): return false
			if u.get("facing") not in DIRECTIONS or not u.get("waypoint") is int: return false
			if u.waypoint<0 or u.waypoint>=paths[u.id-4].size(): return false
	if data.carrier>=0 and (not data.taken or data.units[data.carrier].pos!=data.case_cell or data.units[data.carrier].hp<=0): return false
	for i in data.groups.size():
		var g = data.groups[i]
		if not g is Dictionary or g.get("level") not in [CALM,SUSPICIOUS,ALERT]: return false
		if not g.get("blind",false) is bool or not g.get("responded",false) is bool: return false
		if not g.get("sent") is bool or not g.get("missing") is bool: return false
		for key in ["call","until","seen_round","blame"]:
			if not g.get(key) is int or g[key]<0 or g[key]>data.round_no+3: return false
		for key in ["goal","seen","report"]:
			if not g.get(key) is Vector2i or (g[key]!=INVALID and not _inside(g[key])): return false
		if g.call>0 and (g.report==INVALID or channels[i]<0 or not crew_members[i].any(func(id):return officer(id) and data.units[id].hp>0)): return false
		if g.level!=CALM and g.goal==INVALID: return false
	for i in data.people.size():
		var c = data.people[i]
		if not c is Dictionary or not c.get("pos") is Vector2i or not _inside(c.pos): return false
		if not c.get("waypoint",0) is int or c.get("waypoint",0)<0 or c.get("waypoint",0)>=walks[i].size(): return false
		if not c.get("threat") is Vector2i or (c.threat!=INVALID and not _inside(c.threat)): return false
		if c.get("hp") not in [0,1,2,3] or c.get("harm") not in [0,1,2]: return false
		if not c.get("hiding") is bool or not c.get("back") is bool: return false
	return true

func restore(data:Dictionary) -> bool:
	if data.get("version")==7:
		if Layout.validate(data.get("layout"))!="": return false
		if data.layout!=layout:
			var candidate = get_script().new()
			candidate.install(data.layout,42)
			if not candidate._valid_snapshot(data): return false
			install(data.layout,42)
	elif not layout.is_empty(): return false
	if not super.restore(data): return false
	for i in crew_members.size():
		for id in crew_members[i]:
			units[id].crew = i
			units[id].name = units[id].role
	_new_contacts.clear()
	_danger_valid = false
	groups = data.groups.duplicate(true)
	for g in groups:
		g.get_or_add("responded",g.seen_round>0)
		g.get_or_add("blind",false)
	people = data.people.duplicate(true)
	for i in people.size(): people[i].get_or_add("waypoint",0 if people[i].back else 1%walks[i].size())
	burning = data.burning.duplicate(true)
	supplies = data.supplies.duplicate()
	concealed = data.concealed
	taken = data.taken
	offline = data.offline.duplicate() if data.version==7 else [false,false]
	last_visible = data.last_visible if data.version==7 else 0
	routes.clear()
	return true
