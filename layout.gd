extends RefCounted
## Authored data contains only starting conditions. All coordinates are tile
## centres. Keys in actors, crews and objects survive reordering and play.
const NONE := Vector2i(-1,-1)
const CARDINAL := [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]
const SIZES := [48,96,192]
# Two disjoint bands let existing Vector2i paths, prop keys and saves
# distinguish floors. Leave more than one sight radius between bands.
const UP := Vector2i(256,0)
const RISE := 1.82

static func upstairs(p:Vector2i) -> bool:
	return p.x>=UP.x

static func footprint(p:Vector2i) -> Vector2i:
	return p-UP if upstairs(p) else p

const MISSIONS := ["case","clear","relay"]
const EXITS := ["ferry","van","lift","loading door"]
const OBJECTS := ["room","block","wall","window","fence","crate","drum","car","stall","aid","lamp"]
const SURFACES := ["paving","road","floor","water","parking"]
const ROLES := ["Scout","Rifleman","Medic","Engineer","Lookout","Gunman","Civilian"]
const FORMAT := 1

static func blank(n:int,seed_value:int) -> Dictionary:
	var a := {"format":FORMAT,"id":"%d-%d"%[seed_value,n],"revision":0,"seed":seed_value,"rules":1,
		"title":"Custom district","size":n,"setting":"mixed","pace":"local","mission":"case",
		"exit_kind":"van","exit":Vector2i(n-7,2),"targets":[Vector2i(n/2,n/2),Vector2i(n-8,9)],
		"crane":NONE,"terrain":{},"objects":{},"actors":{},"crews":{},"next":4}
	for i in 4:
		a.actors[i] = actor(ROLES[i],Vector2i(5+i%2*2,n-7+i/2*2))
	return a

static func actor(role:String,p:Vector2i,crew:=-1) -> Dictionary:
	return {"role":role,"p":p,"crew":crew,"route":[],"facing":Vector2i.UP}

static func add(a:Dictionary,collection:String,value:Dictionary) -> int:
	var id:int = a.next
	a[collection][id] = value
	a.next += 1
	return id

static func item(kind:String,p:Vector2i,axis:="x",span:=Vector2i.ONE) -> Dictionary:
	if kind=="car": span = Vector2i(2,1) if axis=="x" else Vector2i(1,2)
	return {"kind":kind,"p":p,"axis":axis,"span":span,"edges":{}}

static func cells(p:Vector2i,span:Vector2i) -> Array:
	var result := []
	for y in span.y:
		for x in span.x: result.append(p+Vector2i(x,y))
	return result

static func exits(a:Dictionary) -> Array:
	return cells(a.exit,Vector2i(4,2)) if a.mission=="case" else []

static func bays(a:Dictionary) -> Array:
	return cells(a.crane+Vector2i(1,-3),Vector2i(8,2)) if a.crane!=NONE else []

static func inside(a:Dictionary,p:Vector2i) -> bool:
	return p.x>=0 and p.y>=0 and p.x<a.size and p.y<a.size

static func road(a:Dictionary,p:Vector2i) -> bool:
	return a.terrain.get(p)=="road"

# A doorway includes the approach on each side of its threshold.
static func edge(o:Dictionary,p:Vector2i) -> String:
	var d:Vector2i = p-o.p
	var last:Vector2i = o.span-Vector2i.ONE
	var x_side:bool = d.x==0 or d.x==last.x
	if not x_side and d.y!=0 and d.y!=last.y: return ""
	if d in o.edges: return o.edges[d]
	var t:int = d.y if x_side else d.x
	var width:int = last.y if x_side else last.x
	if t in [width/2,width/2+1]: return "door"
	return "window" if t in [2,width-2] else "wall"

static func wall_axis(o:Dictionary,p:Vector2i) -> String:
	return "z" if p.x in [o.p.x,o.p.x+o.span.x-1] else "x"

static func upper_floor(o:Dictionary,id:int,b:Dictionary):
	if mini(o.span.x,o.span.y)<7:
		fail(b,o.p,"Two floors need a room at least 7 × 7")
		return
	# Landings are walkable on both floors. Keep both approaches clear.
	for local in [Vector2i.ONE,o.span-Vector2i(2,2)]:
		var foot:Vector2i = o.p+local
		if foot in b.reserved: fail(b,foot,"Keep stairs clear of objectives and cargo")
		b.reserved[foot] = true
		b.stairs[foot] = foot+UP
		b.stairs[foot+UP] = foot
	var origin:Vector2i = o.p+UP
	for p in cells(origin,o.span):
		b.upper[p] = id
		b.covered[p] = true
		if edge(o,p-UP)!="": b.solid[p] = true
	# Leave the outer aisle and the diagonal between landings open.
	var mid:Vector2i = o.span/2
	for local in [Vector2i(mid.x,1),Vector2i(2,mid.y),Vector2i(o.span.x-3,mid.y)]:
		var p:Vector2i = origin+local
		var kind := "aid" if local.y==1 else "crate"
		b.props[p] = {"kind":kind,"axis":"x","key":Vector2i(id,-1-local.y*256-local.x)}
		b.claimed[p] = id

static func describe(a:Dictionary) -> Dictionary:
	# A single rasterization is reused for collisions, rendering, the
	# simulation and editing. Keep links from wall cells back to their room.
	var b := {"solid":{},"props":{},"rooms":{},"doors":{},"claimed":{},"owners":{},
		"lamps":[],"reserved":{},"covered":{},"upper":{},"stairs":{},"error":"","at":NONE}
	for p in a.terrain:
		if a.terrain[p]=="water": b.solid[p] = true
		if a.terrain[p]=="floor": b.covered[p] = true
	for id in a.objects:
		var o:Dictionary = a.objects[id]
		if o.kind not in ["room","block"]: continue
		for p in cells(o.p,o.span):
			if p in b.owners or p in b.solid or road(a,p): fail(b,p,"Building overlaps another footprint or road")
			b.owners[p] = id
			if o.kind=="block":
				b.solid[p] = true
				continue
			b.rooms[p] = id
			b.covered[p] = true
			var kind := edge(o,p)
			if kind.is_empty(): continue
			var axis := wall_axis(o,p)
			if kind=="door":
				var normal := Vector2i.RIGHT if axis=="z" else Vector2i.DOWN
				for t in [p,p-normal,p+normal]: b.doors[t] = true
			else:
				b.props[p] = {"kind":kind,"axis":axis,"key":Vector2i(id,(p.y-o.p.y)*256+p.x-o.p.x)}
				b.claimed[p] = id
	for p in exits(a)+bays(a)+([] if a.crane==NONE else [a.crane]):
		if p in b.reserved or p in b.solid or p in b.claimed or not inside(a,p): fail(b,p,"Keep both bays and the departure area clear")
		b.reserved[p] = true
	for p in a.targets.slice(0,2 if a.mission=="relay" else 1):
		if not inside(a,p) or p in b.reserved or p in b.solid or p in b.claimed: fail(b,p,"Move the objective to open ground")
		b.reserved[p] = true
	for id in a.objects:
		var o:Dictionary = a.objects[id]
		if o.get("storeys",1)==2: upper_floor(o,id,b)
	for id in a.actors:
		var u:Dictionary = a.actors[id]
		for p in [u.p]+u.route:
			if not (inside(a,p) or p in b.upper) or p in b.solid or p in b.claimed: fail(b,p,"Actor or waypoint inside a wall")
			b.reserved[p] = true
	for id in a.objects:
		var o:Dictionary = a.objects[id]
		if o.kind in ["room","block"]: continue
		if o.kind=="lamp":
			b.lamps.append(o.p)
			continue
		for p in cells(o.p,o.span):
			if p in b.solid or p in b.claimed or p in b.doors or p in b.reserved: fail(b,p,"Occupied footprint, route or doorway")
			if road(a,p) and o.kind not in ["fence","crate"]: fail(b,p,"Keep traffic lanes clear. Paint a parking bay for a vehicle")
			if road(a,p) and CARDINAL.all(func(d):return road(a,p+d)):
				fail(b,p,"Keep the through lane clear")
			b.claimed[p] = id
		b.props[o.p] = {"kind":o.kind,"axis":o.axis,"key":Vector2i(id,0)}
	for p in b.doors:
		if p in b.solid or p in b.claimed: fail(b,p,"Doorway blocked")
	for p in b.lamps:
		if not curb(a,b,p): fail(b,p,"Lamp needs a free curb")
		b.claimed[p] = -1
	return b

static func fail(b:Dictionary,p:Vector2i,reason:String):
	if b.error.is_empty():
		b.error = reason+"  "+str(p)
		b.at = p

static func curb(a:Dictionary,b:Dictionary,p:Vector2i) -> bool:
	if not inside(a,p) or a.terrain.get(p,"paving")!="paving" or p in b.covered: return false
	if p in b.solid or p in b.claimed or p in b.reserved or p in b.doors: return false
	var neighbors := 0
	for d in CARDINAL:
		var q:Vector2i = p+d
		if q in b.claimed or q in b.doors: return false
		if road(a,q): neighbors += 1
	return neighbors==1

static func nearest_curb(a:Dictionary,b:Dictionary,p:Vector2i,radius:=12) -> Vector2i:
	for r in range(radius+1):
		for y in range(-r,r+1):
			for x in range(-r,r+1):
				if maxi(absi(x),absi(y))!=r: continue
				var q := p+Vector2i(x,y)
				if curb(a,b,q): return q
	return NONE

# Validate untrusted files before indexing anything or allocating a board.
static func schema(a) -> bool:
	if not a is Dictionary or a.get("format")!=FORMAT or a.get("size") not in SIZES: return false
	for k in ["seed","revision","rules","next"]:
		if not a.get(k) is int: return false
	for k in ["title","id","setting","pace"]:
		if not a.get(k) is String: return false
	if a.id.is_empty() or not a.id.is_valid_filename() or "/" in a.id or "\\" in a.id: return false
	if a.setting not in ["mixed","indoor","outdoor"] or a.pace not in ["local","medium","long"]: return false
	if "settings" in a and (not a.settings is Dictionary or a.settings.get("street") not in [2,3,4,5]): return false
	if a.get("mission") not in MISSIONS or a.get("exit_kind") not in EXITS: return false
	if not a.get("targets") is Array or a.targets.size()!=2: return false
	for p in a.targets+[a.get("exit"),a.get("crane")]:
		if not p is Vector2i or (p!=NONE and not inside(a,p)): return false
	for k in ["objects","actors","crews","terrain"]:
		if not a.get(k) is Dictionary: return false
	for p in a.terrain:
		if not p is Vector2i or not inside(a,p) or a.terrain[p] not in SURFACES: return false
	for k in ["objects","crews","actors"]:
		for i in a[k]:
			if not i is int or i<0 or i>=a.next or not a[k][i] is Dictionary: return false
	for o in a.objects.values():
		if o.get("kind") not in OBJECTS or o.get("axis") not in ["x","z"] or not o.get("edges") is Dictionary: return false
		if not o.get("p") is Vector2i or not o.get("span") is Vector2i: return false
		if not inside(a,o.p) or not inside(a,o.p+o.span-Vector2i.ONE) or o.span.x<1 or o.span.y<1: return false
		if o.kind=="room" and mini(o.span.x,o.span.y)<5: return false
		if not o.get("storeys",1) is int or o.get("storeys",1) not in [1,2]: return false
		if o.get("storeys",1)==2 and o.kind!="room": return false
		if o.kind not in ["block","room"] and o.span!=item(o.kind,o.p,o.axis).span: return false
		for p in o.edges:
			if not p is Vector2i or o.edges[p] not in ["wall","window","door"]: return false
	for i in 4:
		if i not in a.actors or a.actors[i].get("role")!=ROLES[i]: return false
	for i in a.actors:
		var u:Dictionary = a.actors[i]
		if u.get("role") not in ROLES or not u.get("p") is Vector2i or not u.get("route") is Array: return false
		if not inside(a,u.p) and (u.role not in ["Lookout","Gunman"] or not inside(a,u.p-UP)): return false
		if not u.get("crew") is int or not u.get("facing") is Vector2i or u.facing==Vector2i.ZERO: return false
		if u.facing!=u.facing.sign() or i>=4 and u.role in ROLES.slice(0,4): return false
		if u.role in ["Lookout","Gunman"]:
			if u.crew not in a.crews: return false
		elif u.crew!=-1: return false
		for p in u.route:
			if not p is Vector2i or not (inside(a,p) or u.role in ["Lookout","Gunman"] and inside(a,p-UP)): return false
	for i in a.crews:
		var g:Dictionary = a.crews[i]
		if not g.get("rivals") is Array or not g.get("radio") is int or not g.get("label") is String: return false
		if g.radio!=-1 and (g.radio not in a.crews or g.radio==i or g.radio in g.rivals): return false
		for r in g.rivals:
			if r==i or r not in a.crews or not a.crews[r].get("rivals") is Array or i not in a.crews[r].rivals: return false
	return true

# A diagonal in the game requires both intervening cardinal squares to
# be open. Replacing it by two cardinal steps preserves connectivity.
static func reachable(n:int,start:Vector2i,blocked:Dictionary,needed:Dictionary,board:Dictionary={}) -> bool:
	if start in blocked: return false
	var links:Dictionary = board.get("stairs",{})
	var upper:Dictionary = board.get("upper",{})
	var queue := [start]
	var seen := {start:true}
	var cursor := 0
	while cursor<queue.size():
		var p:Vector2i = queue[cursor]
		cursor += 1
		needed.erase(p)
		if needed.is_empty(): return true
		if p in links and links[p] not in seen and links[p] not in blocked:
			seen[links[p]] = true
			queue.append(links[p])
		for d in CARDINAL:
			var q:Vector2i = p+d
			if q in blocked or q in seen: continue
			if (q.x<0 or q.y<0 or q.x>=n or q.y>=n) and q not in upper: continue
			seen[q] = true
			queue.append(q)
	return false

static func validate(a) -> String:
	if not schema(a): return "Incomplete or invalid map data"
	if a.mission=="case" and a.exit_kind=="ferry" and a.exit.y!=0: return "The ferry needs the north quay"
	var b := describe(a)
	if b.error!="": return b.error
	var blocked:Dictionary = b.solid.duplicate()
	blocked.merge(b.claimed)
	for p in b.lamps: blocked.erase(p)
	for p in bays(a).slice(0,8): blocked[p] = true
	var occupied := {}
	var needed := {}
	var count := {}
	var leaders := {}
	for u in a.actors.values():
		if u.p in bays(a): return "Keep starts clear of crane bays at "+str(u.p)
		if u.p in occupied: return "Two actors start on "+str(u.p)
		occupied[u.p] = true
		for p in [u.p]+u.route: needed[p] = true
		if u.crew<0: continue
		count[u.crew] = true
		if u.role=="Lookout":
			if u.crew in leaders: return "Choose just one lookout per crew"
			leaders[u.crew] = true
	if count.size()!=a.crews.size(): return "Empty crew. Add a guard or remove the crew"
	if count.is_empty() and a.mission=="clear": return "A clearance mission needs a hostile crew"
	for p in exits(a)+a.targets.slice(0,2 if a.mission=="relay" else 1): needed[p] = true
	if a.crane!=NONE: needed[a.crane] = true
	for p in b.stairs: needed[p] = true
	if not reachable(a.size,a.actors[0].p,blocked,needed,b): return "No route to "+str(needed.keys()[0])
	return ""

const STREETS := [[6,18,36,52,71,87],[10,28,40,55,66,79,94]]

static func district_lamps(sim) -> Array:
	# Classic strips are 4.1 units wide. Keep even the pole bases outside
	# the painted kerb, including where two streets cross.
	var a := blank(96,0)
	for i in 2:
		for lane in STREETS[i]:
			for offset in range(-2,3):
				for j in 96:
					a.terrain[Vector2i(j,lane+offset) if i==0 else Vector2i(lane+offset,j)] = "road"
	var b := {"solid":sim.structures,"claimed":{},"reserved":{},"doors":{},"covered":{}}
	for p in sim.props: b.claimed[p] = true
	for p in sim.exits+sim._bay(sim.bay_a)+sim._bay(sim.bay_b)+[sim.crane_cell]: b.reserved[p] = true
	for p in cells(Vector2i(41,38),Vector2i(15,14)): b.covered[p] = true
	for u in sim.units+sim.people: b.reserved[u.pos] = true
	var poles := []
	for row in range(3,96,12):
		for lane in STREETS[1]:
			var p := nearest_curb(a,b,Vector2i(lane,row),7)
			if p==NONE: continue
			poles.append(p)
			for q in cells(p-Vector2i(2,2),Vector2i(5,5)): b.reserved[q] = true
	return poles
