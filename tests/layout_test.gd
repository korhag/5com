extends SceneTree

const Exchange = preload("res://exchange.gd")
const L = preload("res://layout.gd")
const Generator = preload("res://generator.gd")
var failures := 0
var checks := 0

func check(value:bool,why:String):
	checks += 1
	if value: return
	print("FAILED "+why)
	failures += 1

func _initialize():
	check_floors()
	var gen := Generator.new()
	var rules := Generator.DEFAULTS.duplicate()
	var s := Exchange.new()
	var repeat := gen.generate(738)
	var fresh := gen.generate(738,Generator.DEFAULTS,[Generator.signature(repeat)])
	check(Generator.signature(fresh)!=Generator.signature(repeat) and fresh==gen.generate(fresh.seed,fresh.settings),"rerolled deployment reproducible from displayed seed")
	var peak := 0
	var retries := 0
	for i in 18:
		rules.size = L.SIZES[i%3]
		rules.setting = ["indoor","mixed","outdoor"][i/3%3]
		rules.mission = L.MISSIONS[(i+i/3)%3]
		rules.pace = ["local","medium","long"][(i+i/3+i/9)%3]
		var start := Time.get_ticks_msec()
		var map := gen.generate(i+100,rules)
		var ms := Time.get_ticks_msec()-start
		peak = maxi(ms,peak)
		retries += gen.attempts-1
		check(L.validate(map)=="","playable seed %d"%i)
		check(gen.attempts<5,"avoided fallback %d • %s"%[i,gen.reason])
		if i%3==0: check(map==gen.generate(i+100,rules),"seed repeatability")
		s.install(map,i)
		check(s.stairs.size()>=4 and s.stairs.keys().all(func(p):return s.stairs[s.stairs[p]]==p),"paired stairways")
		if map.setting=="indoor":
			check("road" not in map.terrain.values() and map.crane==L.NONE and map.exit_kind in ["loading door","lift"],"enclosed mission")
		else:
			check("road" in map.terrain.values() and s.units.slice(0,4).all(func(u):return u.pos not in s.board.rooms),"open-air start")
			check(L.exits(map).all(func(p):return p not in s.board.rooms) and map.exit_kind in ["ferry","van"],"exterior departure")
		check(s.crew_ids.size()==map.crews.size() and s.extent==rules.size,"matching battle")
		check(not s.units.slice(4).any(func(g):return s.units.slice(0,4).any(func(u):return s._spots(g,u.pos))),"concealed deployment")
		check(s.units.slice(4).all(func(u):return u.name==u.role),"anonymous guards")
		var snapshot := s.dump()
		var copy := Exchange.new()
		check(copy.restore(snapshot) and copy.dump()==snapshot,"standalone restore %d"%i)
		if i==5:
			start = Time.get_ticks_msec()
			s.end_turn()
			for step in 100:
				if s.team==0: break
				s.ai_step()
			check(s.team==0,"AI ended its turn")
			print("192 tile AI turn ",Time.get_ticks_msec()-start," ms")
	print("Generated 18 maps • peak ",peak," ms • retries ",retries)
	var a := L.blank(48,95)
	var crew := L.add(a,"crews",{"label":"Test","radio":-1,"rivals":[]})
	L.add(a,"actors",L.actor("Lookout",Vector2i(20,20),crew))
	L.add(a,"actors",L.actor("Civilian",Vector2i(8,16)))
	a.mission = "relay"
	s.install(a,4)
	s.units[0].pos = a.targets[0]+Vector2i.DOWN
	s._refresh(true)
	s.act(0,"interact",a.targets[0])
	check(s.offline==[true,false] and s.units[0].ap==1 and s.concealed,"quiet first relay")
	check(s.restore(s.dump()) and s.destination()==a.targets[1],"saved second relay")
	s.units[1].pos = a.targets[1]+Vector2i.LEFT
	s.act(1,"interact",a.targets[1])
	check(s.outcome=="victory" and s.exits.is_empty() and not s.boarding().ready,"sabotage win")
	a.mission = "clear"
	s.install(a,4)
	s.round_no = 3
	check(s.search_hint()!=s.INVALID and s.search_hint()!=s.units[4].pos,"search sector")
	s.units[4].hp = 1
	s.units[0].pos = Vector2i(20,24)
	s._refresh(true)
	var events := s.act(0,"grenade",Vector2i(20,20))
	check(s.outcome=="victory" and not events.any(func(e):return e.type=="contact"),"clear after last blast with civilians alive")
	L.add(a,"objects",L.item("car",Vector2i(21,20)))
	for wipe in [false,true]:
		s.install(a,10)
		s.units[4].hp = 1
		s.props[Vector2i(21,20)].hp = 1
		s.props[Vector2i(22,20)].hp = 1
		s.burning[Vector2i(21,20)] = {"owner":0,"due":1}
		if wipe:
			for i in 4: s.units[i].hp = int(i==0)
			s.units[0].pos = Vector2i(23,20)
		check(s.restore(s.dump()),"save before timed fire")
		s.end_turn()
		check(s.outcome==("defeat" if wipe else "victory") and s.team==0,"finish all fires before turn change")
	a.mission = "case"
	s.install(a,5)
	for i in 4:
		s.units[i].ap = 0
		s.units[i].pos = s.exits[i]
	s.carrier = 1
	check(s.boarding().ready and not s.take_ferry().is_empty() and s.outcome=="victory","free party departure")
	# A reaction on the enemy turn must not advance the round after the final impact.
	a.mission = "clear"
	var reaction := false
	for seed_value in 12:
		s.install(a,seed_value)
		s.units[0].pos = Vector2i(15,20)
		s.units[4].hp = 1
		s._refresh(true)
		s.act(0,"overwatch",s.units[0].pos)
		s.end_turn()
		events = s.act(4,"move",Vector2i(19,20))
		if not events.any(func(e):return e.get("reaction",false) and e.hit): continue
		reaction = true
		check(s.outcome=="victory" and s.team==1 and s.end_turn().is_empty(),"reaction wins on enemy turn")
		break
	check(reaction,"reaction fixture")
	# A moving rival hits a drum. Count both deaths from the chain even
	# when neither guard was visible and the shooter was also caught.
	L.add(a,"objects",L.item("drum",Vector2i(20,19)))
	var rival := L.add(a,"crews",{"label":"Other","radio":-1,"rivals":[crew]})
	a.crews[crew].rivals.append(rival)
	L.add(a,"actors",L.actor("Gunman",Vector2i(19,19),rival))
	s.install(a,2)
	s.units[4].hp = 2
	s.units[5].hp = 2
	s.end_turn()
	events = s.act(5,"attack",Vector2i(20,19))
	check(s.outcome=="victory" and s.living_guards().is_empty() and s.people[0].hp>0 and not events.any(func(e):return e.type=="contact"),"rival blast clears both crews")
	var old := Exchange.new()
	var roads := L.STREETS
	for p in L.district_lamps(old):
		check(not roads[0].any(func(z):return absi(z-p.y)<=2) and not roads[1].any(func(x):return absi(x-p.x)<=2) and not old._solid(p),"classic lamp off the road")
	print("Layouts • ",checks," checks • ",failures," failures")
	quit(int(failures>0))

func check_floors():
	var map := L.blank(48,4)
	var hall := L.item("room",Vector2i(10,12),"x",Vector2i(10,10))
	hall.storeys = 2
	L.add(map,"objects",hall)
	var base := Vector2i(18,20)
	var top := base+L.UP
	map.actors[0].p = base+Vector2i.LEFT
	var s := Exchange.new()
	check(L.validate(map)=="","stairs reachable from both floors")
	s.install(map,42)
	check(s.interaction_cell(0)==base and top not in s.visible and top not in s.moves(0),"stairs require a deliberate order")
	s.carrier = 0
	s.taken = true
	s.case_cell = s.units[0].pos
	var events := s.act(0,"interact",base)
	check(events.any(func(e):return e.type=="stairs") and s.case_cell==top and s.units[0].ap==1,"carry case upstairs for one AP")
	check(s.moves(0).has(top+Vector2i.UP) and s.moves(0).keys().all(func(p):return p in s.upper),"upper routes stay inside room")
	check(s.restore(s.dump()) and s.units[0].pos==top and s.case_cell==top,"save with case upstairs")
	s.act(0,"interact",top)
	check(s.units[0].pos==base and s.case_cell==base and s.units[0].ap==0 and s.act(0,"interact",base).is_empty(),"descend without extra AP")
	s.install(map,42)
	for i in 3: s.units[i+1].pos = [top,top+Vector2i.UP,top+Vector2i.LEFT][i]
	s._refresh(true)
	check(not s.preview(0,"interact",base).ok and s.act(0,"interact",base).is_empty() and s.units[0].ap==2,"blocked landing")
	s.units[3].pos = map.actors[3].p
	s._refresh(true)
	s.act(0,"interact",base)
	check(s.units[0].pos==top+Vector2i.LEFT and s.unit_at(top)==1,"arrive beside occupied landing")
	var crew := L.add(map,"crews",{"label":"Patrol","radio":-1,"rivals":[]})
	var post := top+Vector2i(0,-4)
	var guard := L.add(map,"actors",L.actor("Gunman",post,crew))
	s.install(map,42)
	s.units[4].reactions = 1
	check(post not in s.visible and s._attack_from(s.units[0].pos,post).chance==0 and not s._spots(s.units[4],base),"ceiling blocks both directions")
	events = s.act(0,"interact",base)
	check(events.any(func(e):return e.get("reaction",false)) and s.units[4].reactions==0,"upstairs overwatch sees the arrival")
	map.actors[0].p = Vector2i(5,40)
	map.actors[guard].p = top
	map.actors[guard].route = [Vector2i(15,24)]
	s.install(map,42)
	s.end_turn()
	events = s._advance(s.units[4],map.actors[guard].route[0],false)
	check(s.units[4].pos==base and events.any(func(e):return e.type=="stairs") and s.units[4].ap==1,"patrol descends for one AP")
	s._advance(s.units[4],post,false)
	check(s.units[4].pos==top and s.units[4].ap==0,"guard chooses nearest stairs back up")
