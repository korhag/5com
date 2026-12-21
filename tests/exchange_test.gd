extends SceneTree
## Fixed public orders cover both stealth and combat on the real map.
const X = preload("res://exchange.gd")
const Old = preload("res://sim.gd")
const QUIET := [
	[["special",20,17],["move",25,18]],
	[["special",34,18],["move",39,18]],
	[["move",40,18],["special",41,26]],
	[["move",41,27],["special",45,35]],
	[["move",46,37],["special",48,43]],
	[["move",48,44],["interact",48,45],["special",49,38]],
	[["special",54,32],["move",56,30]],
	[["special",56,21],["move",55,16]],
	[["special",55,9],["move",60,4]],
	[["move",60,3],["special",68,0]],
	[["special",75,0]]
]
const DIVERSION := [
	[], # Wait for the deal to turn the crews towards each other.
	[["move",52,35],["attack",51,46]],
	[["special",56,26],["move",55,21]],
	[["special",55,12],["move",55,7]],
	[["special",64,0],["move",69,0]],
	[["special",75,0]]
]
const SHORE := [Vector2i(27,1),Vector2i(26,0),Vector2i(28,2)]
const RAMP := [Vector2i(76,1),Vector2i(74,0),Vector2i(77,0)]
var checks := 0
var failures := 0
var s = X.new()

func check(test:bool,label:String):
	checks += 1
	if not test:
		printerr("FAILED ",label)
		failures += 1

func advance() -> Array:
	var events:Array = s.end_turn()
	for step in 32:
		if s.team==0 or s.outcome!="": return events
		events.append_array(s.ai_step())
	check(false,"enemy phase did not finish")
	return events

func reload_battle():
	var saved := var_to_bytes(s.dump())
	var other = X.new()
	check(other.restore(bytes_to_var(saved)),"save accepted")
	check(other.dump()==s.dump(),"exact reload")
	s = other

func order(id:int,action:String,p:Vector2i):
	check(p in s.explored and s.preview(id,action,p).ok,"legal order under normal fog")
	check(not s.act(id,action,p).is_empty(),"%s %s %s" % [s.units[id].name,action,p])

func play(style:int,seed_value:int):
	s.reset(seed_value)
	var shots := 0
	var rival_shots := 0
	var plan:Array = QUIET if style!=2 else QUIET.slice(0,6)+DIVERSION
	for turn in plan:
		for step in turn:
			var p := Vector2i(step[1],step[2])
			order(0,step[0],p)
			if p==s.TABLE:
				check(s.carrier==0 and not s.alarm,"no global alarm")
				reload_battle()
			if step[0]=="attack":
				check(s.concealed and s.groups[0].blame>0,"unseen hit starts diversion")
		# The other three cross the waterfront while Mina circles the hall.
		if s.round_no<=6:
			for i in 3:
				order(i+1,"move",RAMP[i] if s.round_no==6 else SHORE[i]+Vector2i.RIGHT*10*(s.round_no-1))
		if style==1 and s.round_no==10:
			for id in [2,3]: order(id,"overwatch",s.units[id].pos)
			order(1,"move",Vector2i(73,11))
		if style==1 and s.round_no==11:
			check(not s.boarding().ready and s.take_ferry().is_empty(),"wait for Arda")
			order(1,"move",RAMP[0])
		if s.boarding().ready:
			check(s.boarding().count==4 and not s.take_ferry().is_empty(),"all four survivors aboard")
			break
		for e in advance():
			if e.type!="attack": continue
			shots += 1
			if e.id>=4 and e.target>=4 and s._rivals(e.id,e.target): rival_shots += 1
	check(s.outcome=="victory" and s.carrier==0,"boarded with case")
	check(s.concealed==(style==0),"expected exposure")
	if style==0: check(s.rating().score==100 and s.units.slice(0,4).all(func(u):return u.hp==u.max_hp),"clean escape")
	if style==1: check(shots>0,"pier firefight")
	if style==2: check(rival_shots>1,"rival firefight")
	print("Exchange ",["silent","pier","diversion"][style]," seed ",seed_value," • ",s.round_no," rounds • ",rival_shots," rival shots • ",s.outcome)
func shared_route_checks():
	s.reset()
	s.end_turn()
	s.structures.clear()
	s.props.clear()
	for y in range(3,26): s.structures[Vector2i(40,y)]=true
	s.units[4].pos=Vector2i(45,14)
	s.units[5].pos=Vector2i(39,14)
	s._refresh(true)
	var goal := Vector2i(46,14)
	s._advance(s.units[4],goal,false)
	var steps:Dictionary = s._distances(goal,40)
	var before:int = steps[s.units[5].pos]
	s._advance(s.units[5],goal,false)
	check(steps[s.units[5].pos]<before,"second guard follows detour outside short cached route")

func alarm_checks():
	# A shot from beyond both the patrol cone and Mina's report.
	var witnessed_hit := false
	for seed_value in 12:
		s.reset(seed_value)
		s.units[0].pos = Vector2i(4,1)
		s.units[4].pos = Vector2i(16,1)
		s.units[4].facing = Vector2i.LEFT
		s._refresh(true)
		var result:Array = s.act(0,"attack",s.units[4].pos)
		if result.is_empty() or not result[0].hit: continue
		witnessed_hit = true
		check(s.concealed and s.groups[0].level==s.ALERT and s.groups[0].responded and s.groups[0].goal==Vector2i(16,1),"investigate distant impact without revealing shooter")
		break
	check(witnessed_hit,"distant attack fixture")
	s.reset()
	check(s.extent==96 and s.units.size()==13 and s.people.size()==11,"district size and roster")
	for c in s.people+s.units: check(not s._solid(c.pos),"safe starting cell")
	for p in [Vector2i.ZERO,Vector2i(95,95),Vector2i(95,0),Vector2i(0,95)]:
		check(s._inside(p) and not s._solid(p),"open corner")
	var events := advance()
	check(s.groups.all(func(g):return g.level==0) and s.concealed,"calm patrols")
	check(events.any(func(e):return e.type=="move"),"guards walk")
	s._noise(Vector2i(39,42),7,events)
	check(s.groups[0].level==1 and s.groups[2].level==0 and s.concealed,"local sound only")
	check(s.groups.all(func(g):return g.blame==0),"noise cannot create guilt")
	s.reset()
	s.units[0].pos = Vector2i(48,41)
	s._refresh(true)
	advance()
	check(not s.concealed and s.groups[0].call==2 and s.groups[2].level==0,"one response turn")
	reload_battle()
	var call:Dictionary = s.dump()
	var position:Vector2i = s.groups[0].report
	s._hurt(4,5,events)
	advance()
	check(s.groups[0].call==0 and s.groups[2].level==0 and not s.concealed,"interrupt without re-concealing")
	check(s.restore(call),"restore call")
	s.end_turn()
	s.ai_step()
	check(s.groups[0].sent and s.groups[2].goal==position,"radio carries the sighting")
	s.reset()
	s.units[0].pos = Vector2i(52,41)
	s._refresh(true)
	s.act(0,"attack",Vector2i(45,44))
	check(s.groups[0].blame==2 and not s.hostile(s.units[4],s.units[7]),"warning before retaliation")
	var parties := {}
	for i in 4:
		for e in advance():
			if e.type=="attack" and e.target>=4 and e.id>=4:
				check(s._rivals(e.id,e.target),"only rivals targeted")
				parties[s.patrol(e.id)] = true
	check(parties.has_all([0,1]),"both sides exchanged fire")
	s.reset()
	s.units[0].pos = Vector2i(48,45)
	s._refresh(true)
	s.act(0,"attack",Vector2i(45,44))
	check(s.groups[0].blame==0 and not s.concealed,"identified shooter prevents betrayal")

func hazard_checks():
	s.reset()
	var car := Vector2i(16,9)
	var before:Dictionary = s.dump()
	var info:Dictionary = s.preview(0,"attack",car)
	check(info.noise==7 and info.delayed and s.preview(1,"attack",car).noise==11,"gun noise and fuse")
	check(before==s.dump(),"no mutation in preview")
	var events:Array = s.act(0,"attack",car)
	check(s.burning[car].due==2 and events.any(func(e):return e.type=="wave"),"ignition")
	reload_battle()
	advance()
	check(s._has_prop(car) and s.burning.has(car),"full response")
	reload_battle()
	events = s.end_turn()
	check(not s._has_prop(car) and s.burning.is_empty() and events.any(func(e):return e.type=="blast"),"timed explosion")
	s.reset()
	s.act(0,"attack",car)
	s.act(1,"attack",car+Vector2i.DOWN)
	check(not s._has_prop(car) and s.burning.is_empty(),"second hit on rear")
	s.reset()
	s.end_turn()
	s._damage_prop(4,car,1,[])
	s.end_turn()
	check(s._has_prop(car) and s.burning[car].due==s.round_no,"enemy phase gives one response")
	s.end_turn()
	check(not s._has_prop(car),"enemy ignition resolves after response")
	s.reset()
	s._prop("drum",17,10)
	s._refresh(true)
	s.visible.erase(car)
	s.visible.erase(car+Vector2i.DOWN)
	s.props[car].hp = 0
	s.props[car+Vector2i.DOWN].hp = 0
	check(s.explosions(Vector2i(17,10),false,true).size()==2,"preview uses last seen car")
	check(s.explosions(Vector2i(17,10),false,false).size()==1,"reality uses current car")
	s.reset()
	var drum := Vector2i(17,10)
	s._prop("drum",17,10)
	s.people[0].pos = Vector2i(17,9)
	s._refresh(true)
	info = s.preview(0,"grenade",car)
	check(info.noise==16 and info.blasts.size()==3 and info.friendly and info.bystanders==1,"chain and civilian preview")
	events = s.act(0,"grenade",car)
	check(events.filter(func(e):return e.type=="blast").size()==2 and not s._has_prop(drum),"one blast each")
	check(s.rating().lost==1 and s.rating().score==75,"count worst harm once")
	check(events.filter(func(e):return e.type=="scream").size()==1,"one cry per bystander")
	s.reset()
	s.people[0].pos = Vector2i(17,9)
	s._blast(4,car,false,[])
	check(s.rating().gang==1 and s.rating().score==100,"gang harm separate")
	s.reset()
	s._prop("crate",19,9)
	s._prop("wall",19,10)
	s._refresh(true)
	s.act(0,"grenade",Vector2i(19,9))
	check(not s._has_prop(Vector2i(19,9)) and s.props[Vector2i(19,10)].hp==1,"grenade clears light but leaves heavy cover")
	var missed := false
	for seed_value in 50:
		s.reset(seed_value)
		s.units[0].pos = Vector2i(22,9)
		s.units[4].pos = Vector2i(17,9)
		s._refresh(true)
		info = s.preview(0,"attack",s.units[4].pos)
		events = s.act(0,"attack",s.units[4].pos)
		if events.is_empty() or events[0].hit: continue
		check(info.get("stray")==car and s.burning.has(car) and s.units[4].hp==5,"miss lights car only")
		missed = true
		break
	check(missed,"miss fixture")

func supply_checks():
	s.reset()
	var p:Vector2i = s.AID[0]
	s.units[0].pos = p+Vector2i.RIGHT
	s._refresh(true)
	check(not s.preview(0,"interact",p).ok,"full health cannot waste aid")
	s.units[0].hp = 2
	s.act(0,"interact",p)
	check(s.units[0].hp==6 and s.units[0].ap==1,"healed for one AP")
	reload_battle()
	check(not s.preview(0,"interact",p).ok,"empty cabinet")
	var invalid:Dictionary = s.dump()
	invalid.groups[0].call = 2
	check(not s.restore(invalid) and s.supplies[p]==0,"reject invalid call atomically")
	check(not s.restore(Old.new().dump()) and not Old.new().restore(s.dump()),"formats separate")
	s.reset()
	s.units[0].pos = s.TABLE
	s.act(0,"interact",s.TABLE)
	s._hurt(0,8,[])
	check(s.carrier==-1 and s.case_cell==s.TABLE and s.taken,"dropped case")

func lookout():
	s.reset()
	s.units[0].pos = Vector2i(7,7)
	s.units[4].pos = Vector2i(10,8)
	s.units[5].pos = Vector2i(13,9)
	s.units[6].pos = Vector2i(7,10)
	for guard in s.units.slice(4,7): guard.facing = Vector2i.DOWN
	s._refresh(true)

func range_checks():
	s.reset()
	var origin := Vector2i(4,1)
	var guard:Dictionary = s.units[4]
	s.units[0].pos = origin
	guard.pos = Vector2i(16,1)
	guard.facing = Vector2i.LEFT
	s._refresh(true)
	check(Vector2i(22,1) in s._sight[0].cells and Vector2i(22,2) not in s._sight[0].cells,"18 tile sight, no diagonal extension")
	check(s.preview(0,"attack",guard.pos).ok and s._attack_from(guard.pos,origin).chance>0,"both guns reach twelve")
	guard.reactions = 1
	check(s.first_exposure([origin,Vector2i(4,2),origin])==origin,"reaction fire starts at twelve")
	guard.pos.y += 1
	s._refresh()
	check(not s.preview(0,"attack",guard.pos).ok and not s._attack_from(guard.pos,origin).chance,"both guns stop beyond twelve")
	guard.pos = Vector2i(22,1)
	guard.facing = Vector2i.RIGHT
	for level in [s.CALM,s.SUSPICIOUS]:
		s.groups[0].level = level
		check(s._spots(guard,Vector2i(29,1)) and not s._spots(guard,Vector2i(30,1)),"seven ahead")
		check(s._spots(guard,Vector2i(20,1)) and not s._spots(guard,Vector2i(19,1)),"two behind")
	s._alert(s.groups[0],origin,s.ALERT)
	check(s._spots(guard,origin) and not s._spots(guard,Vector2i(4,2)),"alert vision in all directions stops at eighteen")
	check(s.groups[0].seen_round==0 and s.concealed,"alert alone does not consume the reaction")
	var old = Old.new()
	check(old.view_radius==9 and old.weapon_range==8 and old.throw_range==5,"legacy distances unchanged")

func route_checks():
	var dest := Vector2i(12,7)
	for action in ["move","special"]:
		lookout()
		var direct:Array = s.path(0,dest,action,true)
		var quiet:Array = s.path(0,dest,action)
		check(s.detection_tile(direct)==Vector2i(9,7) and s.detection_tile(quiet)==s.INVALID,"first danger and safe detour")
		check(s.preview(0,action,dest).cost==1 and quiet!=direct,"one AP either way")
		var events:Array = s.act(0,action,dest)
		check(events[0].path==quiet and s.concealed and s.units[0].ap==1,"commit previewed route")
	lookout()
	var risk := Vector2i(9,7)
	check(s.detection_tile(s.path(0,risk))==risk,"unavoidable risk")
	s.units[4].facing = Vector2i.UP
	s._refresh()
	check(Vector2i(10,5) in s.danger_tiles(),"facing change updates danger")
	s._refresh()
	s.visible.erase(s.units[4].pos)
	check(risk not in s.danger_tiles() and s.path(0,dest)==s.path(0,dest,"move",true),"no warning or detour around a hidden guard")

func contact_checks():
	lookout()
	var dest := Vector2i(12,7)
	s.act(1,"overwatch",s.units[1].pos)
	var direct:Array = s.path(0,dest,"move",true)
	var events:Array = s.act(0,"move",dest,true)
	check(events.size()==2 and events[0].path==direct and events[0].spotted.step==Vector2i(9,7),"spotted mid-move, order finishes first")
	check(events.back().type=="contact" and events.back().runs.size()==3 and s.groups[0].seen==dest,"one crew response to the actual mover")
	check(s.units[1].reactions==2 and s.units[0].ap==1 and s.groups[0].call==0 and s.team==0,"no shot, call or change of turn")
	var occupied := {}
	var crossings := {}
	for run in events.back().runs: occupied[run.path.front()] = true
	for run in events.back().runs:
		check(run.path.size()<=6 and run.path.back()==s.units[run.id].pos,"one stride to the final tile")
		if run.path.size()==1: continue
		check(s.cover(run.path.back(),dest)>s.cover(run.path.front(),dest),"improved directional cover")
		for i in range(1,run.path.size()):
			var p:Vector2i = run.path[i]
			var midpoint:Vector2i = p+run.path[i-1]
			check(p not in occupied and midpoint not in crossings and not s._solid(p) and s._distance(p,run.path[i-1])==1,"unobstructed concurrent steps")
			occupied[p] = true
			crossings[midpoint] = true
	reload_battle()
	s.groups[0].level = s.CALM
	s.units[4].pos = Vector2i(11,7)
	s._refresh()
	events = s.end_turn()
	check(not events.any(func(e):return e.type=="contact"),"no second run after a reload and alert decay")
	lookout()
	s.units[0].pos = Vector2i(9,7)
	s.units[7].pos = Vector2i(8,7)
	s._refresh()
	events = s.end_turn()
	check(events.back().type=="contact" and events.back().runs.size()==6 and s.team==1,"two crews share a single enemy-turn response")
	check(s.units[4].ap==2 and s.units[7].ap==2 and s.groups[2].seen_round==0,"enemy actions and uninvolved crew intact")

	# The original patrol order may trigger a reaction and resume. Its
	# subsequent free run must not spend Arda's second reserved shot.
	s.reset()
	s.units[0].pos = Vector2i(3,1)
	s.units[1].pos = Vector2i(5,1)
	s.units[4].pos = Vector2i(14,1)
	s.units[4].facing = Vector2i.UP
	s._refresh()
	s.act(1,"overwatch",s.units[1].pos)
	s.end_turn()
	events = s.act(4,"move",Vector2i(10,1))
	check(events.filter(func(e):return e.type=="move").size()==2 and events.back().type=="contact","interrupted patrol completes before response")
	check(events.back().runs[0].path[0]==Vector2i(10,1) and s.units[1].reactions==1,"one reaction for the whole order")

func frag_checks():
	var landing := Vector2i(12,1)
	for seed_value in [0,1,6]:
		s.reset(seed_value)
		s.units[0].pos = Vector2i(4,1)
		s.units[4].pos = landing
		s.units[5].pos = landing+Vector2i.RIGHT
		for guard in s.units.slice(4,6): guard.facing = Vector2i.LEFT
		s._refresh(true)
		var before:Dictionary = s.dump()
		var info:Dictionary = s.preview(0,"grenade",landing)
		check(info.ok and info.damage==2 and info.maximum==4 and info.victims==[4,5],"eight tile throw reaches a ninth tile")
		check(not s.preview(0,"grenade",landing+Vector2i.RIGHT).ok and s.dump()==before,"throw limit and preview preserve random state")
		var events:Array = s.act(0,"grenade",landing)
		var rolls:Array = events[0].impacts.filter(func(e):return e.type=="hit").map(func(e):return e.damage)
		check(rolls=={0:[4,2],1:[2,2],6:[3,4]}[seed_value],"independent rolls, including equal damage and lethal hits")
		check(s.units[0].grenades==0 and s.units[0].finished and s.units[0].ap==0,"one grenade ends the turn")
		check(s.concealed and s.groups[0].level==s.ALERT and s.groups[0].responded and s.groups[0].goal==landing and s.groups[0].seen_round==0,"investigate blast without identifying the thrower")
		var after:Dictionary = s.dump()
		check(s.restore(before) and s.act(0,"grenade",landing)==events and s.dump()==after,"saved random state reproduces all damage")
	# The guard can see the thrower only after the grenade breaks the wall.
	s.reset(6)
	s.units[0].pos = Vector2i(6,1)
	s.units[4].pos = landing
	s.units[5].pos = landing+Vector2i.DOWN
	for guard in s.units.slice(4,6): guard.facing = Vector2i.LEFT
	for y in range(3): s._prop("wall",11,y)
	s.props[Vector2i(11,1)].hp = 1
	s._refresh(true)
	check(not s._spots(s.units[4],s.units[0].pos) and not s.preview(0,"grenade",landing).ok,"wall blocks sight and throw")
	var events:Array = s.act(0,"grenade",Vector2i(11,1))
	check(events.back().type=="contact" and not s.concealed,"breaking cover opens sight before response")
	check(s.units[5].hp==0 and not events.back().runs.any(func(r):return r.id==5),"casualties cannot run")

func boarding_checks():
	s.reset()
	s.units[0].pos = s.exits[0]
	s.carrier = 0
	s.case_cell = s.units[0].pos
	s.taken = true
	s._refresh()
	check(s.exits.size()==8 and s.boarding().count==1 and s.boarding().total==4,"two-row ramp")
	check(s.act(0,"interact",s.case_cell).is_empty() and s.take_ferry().is_empty(),"carrier cannot board alone")
	s.units[1].pos = s.exits[1]
	s.units[2].pos = s.exits[2]
	s.units[3].pos = s.exits[7]+Vector2i.DOWN
	check(s.boarding().missing==["Cem"] and not s.boarding().ready,"one tile outside")
	s._hurt(3,9,[])
	check(s.boarding().ready and s.boarding().total==3,"only survivors must board")
	s._hurt(0,8,[])
	check(s.take_ferry().is_empty(),"case on the ramp must be recovered")
	s.act(1,"interact",s.case_cell)
	s._hurt(2,8,[])
	s.units[1].ap = 0
	s.units[1].finished = true
	s._refresh()
	reload_battle()
	check(s.boarding().ready and s.boarding().total==1 and s.carrier==1,"last exhausted survivor with case")
	check(not s.take_ferry().is_empty() and s.outcome=="victory" and s.take_ferry().is_empty(),"depart exactly once for free")

func _initialize():
	quit(1)
	range_checks()
	route_checks()
	contact_checks()
	incoming_checks()
	frag_checks()
	boarding_checks()
	alarm_checks()
	shared_route_checks()
	hazard_checks()
	supply_checks()
	play(0,42)
	play(1,42)
	for value in [1,42,113]: play(2,value)
	print("Dockside checks: ",checks,", failures: ",failures)
	quit(int(failures>0))

func incoming_checks():
	s.reset()
	s.units[4].pos = Vector2i(9,2)
	s.units[7].pos = Vector2i(13,1)
	s._prop("wall",11,1)
	s._refresh(true)
	s._bullet(0,Vector2i(1,1),Vector2i(15,1))
	check(s.groups[0].level==s.ALERT and s.groups[1].level==s.CALM,"near miss stops at solid cover")
	var events:Array = s._respond([])
	check(events.back().type=="contact" and s.concealed and s.groups[0].seen_round==0,"unidentified shot triggers cover only")
	s.reset()
	s.units[4].pos = Vector2i(10,1)
	s.units[7].pos = Vector2i(13,1)
	s._hurt(4,6,[])
	events = s._respond([])
	check(s.groups[0].responded and s.groups[1].responded and not s.groups[2].responded,"witnessed death alerts both crews")
	check(not events.back().runs.any(func(r):return r.id==4),"dead guards never run")
	check(s.restore(s.dump()),"reload blind alert")
	s.units[5].pos = Vector2i(8,1)
	s.units[5].facing = Vector2i.LEFT
	s.units[0].pos = Vector2i(4,1)
	s._observe(s.units[5],[])
	check(not s.concealed and s._respond([]).is_empty(),"later identification cannot spend the cover run again")
