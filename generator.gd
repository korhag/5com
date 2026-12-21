extends RefCounted
## All randomness here belongs to the layout. Previewing even hundreds of
## maps never steps the combat or effects generators.
const L = preload("res://layout.gd")
const RULES := {
	"size":[0,48,96,192], "setting":["any","indoor","outdoor","mixed"],
	"mission":["any","case","clear","relay"], "pace":["any","local","medium","long"],
	"density":[25,45,65,85], "street":[2,3,4,5], "cover":[1,2,3,4],
	"lamps":[6,9,12,16], "spacing":[4,6,8,10], "crews":[0,1,2,3,4,5,6],
	"case_weight":[0,1,2,3,4], "clear_weight":[0,1,2,3,4], "relay_weight":[0,1,2,3,4]
}
const DEFAULTS := {"size":0,"setting":"any","mission":"any","pace":"any","density":65,
	"street":3,"cover":2,"lamps":9,"spacing":6,"crews":0,"case_weight":3,"clear_weight":2,"relay_weight":2}
var rng := RandomNumberGenerator.new()
var a:Dictionary
var r:Dictionary
var busy:Dictionary
var spawn:Vector2i
var target:Vector2i
var other:Vector2i
var attempts := 0
var reason := ""

static func rules_valid(settings) -> bool:
	if not settings is Dictionary: return false
	for key in RULES:
		if settings.get(key) not in RULES[key]: return false
	return true

func pick(list:Array):
	return list[rng.randi_range(0,list.size()-1)]

func choose(key:String,choices:Array) -> String:
	return pick(choices) if r[key]=="any" else r[key]

static func signature(map:Dictionary) -> String:
	return "%s/%s/%s"%[map.mission,map.setting,map.pace]

func generate(seed_value:int,settings:=DEFAULTS,recent:=[]) -> Dictionary:
	r = settings if rules_valid(settings) else DEFAULTS
	rng.seed = seed_value
	var n:int
	var pool := []
	for kind in L.MISSIONS:
		for i in r[kind+"_weight"]: pool.append(kind)
	if pool.is_empty(): pool = L.MISSIONS.duplicate()
	# Rejection sampling advances to a new seed, so the accepted seed
	# reproduces the deployment even without the recent-mission list.
	for choice in 10:
		if choice>0:
			seed_value = rng.randi()
			rng.seed = seed_value
		n = r.size if r.size else pick([48,48,96,96,96,192])
		a = L.blank(n,seed_value)
		a.settings = r.duplicate()
		a.setting = choose("setting",["indoor","outdoor","mixed"])
		a.mission = choose("mission",pool)
		a.pace = choose("pace",["local","local","medium","medium","medium","long"])
		if signature(a) not in recent or r.mission!="any" and r.setting!="any" and r.pace!="any": break
	a.exit_kind = pick(["lift","loading door"]) if a.setting=="indoor" else pick(["ferry","van"])
	a.title = pick({"indoor":["Customs House","Freight Terminal","Bonded Stores"],
		"outdoor":["South Wharf","Saltwater Quay","Night Market"],
		"mixed":["The Foundry","Old Fish Market","Harbor Row"]}[a.setting])
	var template := a.duplicate(true)
	for attempt in 5:
		attempts = attempt+1
		a = template.duplicate(true)
		var simple := attempt==4
		_ground(n,simple)
		if not _deploy(n,simple): continue
		_furnish(n,simple)
		reason = L.validate(a)
		if reason.is_empty(): return a
		print_verbose("Retry ",attempt," • ",reason)
	# Even the emergency layout retains the advertised setting and stairs.
	a = template
	var depot := L.item("room",Vector2i(7,6),"x",Vector2i(10,9))
	depot.storeys = 2
	L.add(a,"objects",depot)
	if a.setting!="indoor":
		for x in n:
			for y in range(16,19): a.terrain[Vector2i(x,y)] = "road"
	spawn = Vector2i(5,18)
	a.exit = Vector2i(24,0)
	a.targets = [Vector2i(22,14),Vector2i(27,5)]
	for i in 4: a.actors[i].p = spawn+Vector2i(i%2*2,i/2*2)
	var key := L.add(a,"crews",{"label":"Docks","rivals":[],"radio":-1})
	for i in 3:
		L.add(a,"actors",L.actor("Lookout" if i==0 else "Gunman",Vector2i(18,12+i),key))
	assert(L.validate(a)=="")
	return a

func _bands(n:int,indoor:bool) -> Array:
	var spans := []
	var pos := 1
	while n-pos>=8:
		var length := mini(n-pos-1,rng.randi_range(9,15) if indoor else rng.randi_range(10,19))
		if length<7: break
		spans.append(Vector2i(pos,length))
		pos += length+(2 if indoor else r.street+3)
	return spans

func _ground(n:int,simple:bool):
	var indoor:bool = a.setting=="indoor"
	var cols := _bands(n,indoor)
	var rows := _bands(n,indoor)
	if not indoor:
		for i in 2:
			var bands := rows if i==0 else cols
			for v in bands:
				for t in range(v.x+v.y+1,mini(v.x+v.y+1+r.street,n)):
					for j in n: a.terrain[Vector2i(j,t) if i==0 else Vector2i(t,j)] = "road"
	# A street map always has a usable building, even on the most
	# open preset. Reserve a generous lot before thinning the others.
	var guaranteed:Vector2i = Vector2i(pick(cols).x,pick(rows).x)
	for row in rows:
		for col in cols:
			var required:bool = guaranteed==Vector2i(col.x,row.x)
			if not required and (simple or rng.randi_range(1,100)>r.density+(12 if indoor else 0)): continue
			var room:bool = indoor or required or rng.randf()<(.75 if a.setting=="mixed" else .42)
			var span := Vector2i(col.y,row.y)
			if not required: span -= Vector2i(rng.randi_range(0,3),rng.randi_range(0,3))
			if not room:
				span.x = maxi(5,span.x-2)
				span.y = maxi(5,span.y-2)
			var p := Vector2i(col.x,row.x)
			if p.y==1 and not indoor:
				p.y += 2
				span.y -= 2
			if p.y+span.y>=n: span.y = n-p.y-1
			if mini(span.x,span.y)<6: continue
			var building := L.item("room" if room else "block",p,"x",span)
			if room and mini(span.x,span.y)>=7 and (required or rng.randf()<.35):
				building.storeys = 2
			L.add(a,"objects",building)

func _near(p:Vector2i,avoid:=0,radius:=16) -> Vector2i:
	for d in range(radius+1):
		for y in range(-d,d+1):
			for x in range(-d,d+1):
				if maxi(absi(x),absi(y))!=d: continue
				var q := p+Vector2i(x,y)
				if q in busy or not L.inside(a,q): continue
				if avoid and q.distance_squared_to(spawn)<avoid*avoid: continue
				busy[q] = true
				return q
	return L.NONE

func _reserve(b:Dictionary):
	busy = b.solid.duplicate()
	busy.merge(b.claimed)
	busy.merge(b.doors)
	busy.merge(b.reserved)

func _entry(desired:Vector2i,rooms:Dictionary) -> Vector2i:
	# Pick a formation, not four independent free tiles on opposite
	# sides of a wall. Prefer a real room on an indoor deployment.
	var best := L.NONE
	var score := 99999
	for y in range(-13,14):
		for x in range(-13,14):
			var p := desired+Vector2i(x,y)
			if p.x<2 or p.y<2 or p.x>a.size-5 or p.y>a.size-5: continue
			var weight := x*x+y*y
			if a.setting=="indoor":
				if not rooms.has(p): weight += 145
			else:
				# Every member deploys under open sky, even in dense districts.
				if p in rooms: continue
				if not L.road(a,p+Vector2i.ONE): weight += 18
			if weight>=score: continue
			var clear := true
			for q in L.cells(p,Vector2i(3,3)):
				if q in busy or rooms.get(p)!=rooms.get(q):
					clear = false
					break
			if clear:
				score = weight
				best = p
	return best

func _deploy(n:int,simple:bool) -> bool:
	var b := L.describe(a)
	busy = b.solid.duplicate()
	busy.merge(b.claimed)
	busy.merge(b.doors)
	for p in b.stairs: busy[p] = true
	var distance := mini(n-13,{"local":18,"medium":mini(42,n/2+3),"long":n-14}[a.pace])
	var ferry:bool = a.mission=="case" and a.exit_kind=="ferry"
	var corner := Vector2i(rng.randi_range(5,n-distance-5),1 if ferry else rng.randi_range(4,n-distance-5))
	var dir := -1 if rng.randf()<.5 else 1
	var edge := corner.x if dir==1 else corner.x+distance
	var sy := corner.y+distance
	var ty := corner.y
	if not ferry and rng.randf()<.5:
		sy = corner.y
		ty = corner.y+distance
	var end := Vector2i(edge+dir*distance,ty)
	a.exit = Vector2i(clampi(end.x-2,0,n-4),0 if ferry else clampi(end.y-1,0,n-2))
	if a.mission=="case":
		# Keep the whole van apron on the street side of the doors. Look
		# along this block first, then across the nearest parallel streets.
		var origin:Vector2i = a.exit
		var found := false
		for row in (1 if ferry else n*2):
			var y := origin.y+(row+1)/2*(1 if row%2==0 else -1)
			if y<0 or y>n-2: continue
			for col in n*2:
				var x := origin.x+(col+1)/2*(1 if col%2==0 else -1)
				if x<0 or x>n-4: continue
				a.exit = Vector2i(x,y)
				if L.exits(a).any(func(p):return p in busy or (a.exit_kind=="van" and p in b.rooms)): continue
				found = true
				break
			if found: break
		if not found: return false
		for p in L.exits(a): busy[p] = true
	spawn = _entry(Vector2i(edge,sy),b.rooms)
	if spawn==L.NONE: return false
	for i in 4:
		var p := spawn+Vector2i(i%2*2,i/2*2)
		busy[p] = true
		a.actors[i].p = p
	var mid := Vector2i(edge+dir*int(.69*distance),roundi(lerpf(sy,ty,rng.randf_range(.32,.72))))
	target = _near(mid,12)
	other = _near(end,12)
	if target==L.NONE or other==L.NONE: return false
	a.targets = [target,other]
	var crews:int = r.crews if r.crews else {"local":2,"medium":3,"long":5}[a.pace]
	if simple: crews = 1
	var previous := -1
	for i in crews:
		var g := {"label":["Wharf","Market","Customs","Harbor","Yard","Gate"][i],"radio":-1,"rivals":[]}
		var key := L.add(a,"crews",g)
		if previous!=-1:
			if i%2==0 or rng.randf()<.45:
				g.rivals.append(previous)
				a.crews[previous].rivals.append(key)
			else:
				g.radio = previous
				a.crews[previous].radio = key
		previous = key
		var anchor := target if i==0 else other
		if i>1:
			var offset := rng.randf_range(.22,.86)
			anchor = Vector2i(Vector2(spawn).lerp(Vector2(target if i%2==0 else other),offset))
		anchor += Vector2i(rng.randi_range(-4,4),rng.randi_range(-4,4))
		for j in rng.randi_range(2,3):
			var p := _near(anchor+Vector2i(j*2,0),13,24)
			if p==L.NONE: return false
			var u := L.actor("Lookout" if j==0 else "Gunman",p,key)
			var next := _near(p+pick(L.CARDINAL)*r.spacing,10,5)
			if next!=L.NONE:
				u.route = [next]
				u.facing = (next-p).sign()
			L.add(a,"actors",u)
	for i in crews*2+1:
		var mid_point := Vector2i(Vector2(spawn).lerp(Vector2(other),rng.randf()))
		var p := _near(mid_point+Vector2i(rng.randi_range(-7,7),rng.randi_range(-7,7)))
		if p==L.NONE or p.distance_squared_to(spawn)<25: continue
		var u := L.actor("Civilian",p)
		var next := _near(p+pick(L.CARDINAL)*5)
		if next!=L.NONE: u.route = [next]
		L.add(a,"actors",u)
	# An upstairs sentry near a mission target can patrol down to the
	# street. Keep clearance targets on the main floor for search hints.
	if not simple and a.mission!="clear":
		var room_id := -1
		var best_dist := 21.
		for id in a.objects:
			var room:Dictionary = a.objects[id]
			if room.get("storeys",1)!=2: continue
			var distance_to_target:float = target.distance_to(room.p+room.span/2)
			if distance_to_target<best_dist:
				room_id = id
				best_dist = distance_to_target
		if room_id!=-1:
			var room:Dictionary = a.objects[room_id]
			for u in a.actors.values():
				if u.role!="Gunman": continue
				u.route = [room.p+L.UP+Vector2i(1,room.span.y-2),u.p]
				u.p = room.p+L.UP+Vector2i(room.span.x-2,1)
				u.facing = Vector2i(-1,1)
				break
	if not simple and a.setting!="indoor":
		for i in 45:
			var p := Vector2i(clampi(target.x+rng.randi_range(-14,14),1,n-10),clampi(target.y+rng.randi_range(-12,12),4,n-2))
			a.crane = p
			if not (L.bays(a)+[p]).any(func(t):return t in busy or t in b.rooms or L.road(a,t)): break
			a.crane = L.NONE
	return true

func _furnish(n:int,simple:bool):
	var b := L.describe(a)
	_reserve(b)
	if not simple:
		for i in range(n*n*r.cover/65):
			var p := Vector2i(rng.randi_range(1,n-2),rng.randi_range(1,n-2))
			if p in busy or L.road(a,p): continue
			var kind:String = pick(["crate","crate","drum","fence","stall","car"])
			if p in b.rooms or a.setting=="indoor": kind = pick(["crate","crate","drum","fence"])
			var o := L.item(kind,p,pick(["x","z"]))
			var spots := L.cells(p,o.span)
			if spots.any(func(q):return q in busy or L.road(a,q) or b.rooms.get(q)!=b.rooms.get(p)): continue
			L.add(a,"objects",o)
			for q in spots: busy[q] = true
		for anchor in [target,other,spawn+Vector2i(4,4)]:
			var p := _near(anchor+Vector2i(3,1))
			if p!=L.NONE and not L.road(a,p): L.add(a,"objects",L.item("aid",p,"z"))
	if a.setting=="indoor": return
	b = L.describe(a)
	var space:int = r.lamps
	for y in range(space/2,n,space):
		for x in range(space/2,n,space):
			var p := L.nearest_curb(a,b,Vector2i(x,y),space/2)
			if p==L.NONE: continue
			L.add(a,"objects",L.item("lamp",p))
			for q in L.cells(p-Vector2i.ONE*(space/3),Vector2i.ONE*(space/3*2+1)): b.reserved[q] = true
