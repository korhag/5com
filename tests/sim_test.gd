extends SceneTree
## Run from the project root with godot --headless --script tests/sim_test.gd

const Sim = preload("res://sim.gd")
var checks := 0
var failures := 0

func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL: ", label)

func _has(events: Array, kind: String) -> bool:
	for e in events:
		if e.type == kind:
			return true
	return false

func _initialize() -> void:
	_map_and_motion()
	_cover_and_visibility()
	_fog_memory()
	_unseen_movement()
	_specials()
	_finishing_orders()
	_overwatch()
	_crossfire()
	_patrol_alert()
	_officers()
	_crane_and_objectives()
	_roundtrip()
	_defeat()
	_full_mission()
	print("Breakwater simulation: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _map_and_motion() -> void:
	var s := Sim.new()
	_check(s.units.size() == 10 and s.team == 0 and s.round_no == 1, "initial state")
	for u in s.units:
		_check(s.unit_at(u.pos) == u.id and not s._solid(u.pos), "legal spawn: "+u.name)
	_check(s.visible.has(s.units[4].pos) and not s.visible.has(s.units[6].pos), "fog of war")
	_check(s.moves(4).is_empty(), "inactive team")
	_check(not s.moves(0).has(s.units[1].pos), "cannot occupy another soldier")
	_check(not s.moves(0).has(Vector2i(10,24)), "cannot enter crate")
	_check(s.moves(0)[Vector2i(11,25)] == 1 and s.moves(0)[Vector2i(4,26)] == 2,
			"move and dash costs")
	var before := s.dump()
	_check(s.act(0,"move",Vector2i(-2,30)).is_empty() and s.dump()==before,
			"rejected commands have no side effects")
	var target := Vector2i(4,26)
	var trail := s.path(0,target)
	var e := s.act(0,"move",target)
	_check(e.size() == 1 and e[0].path == trail and trail[0] == Vector2i(11,26)
			and trail.back() == target and s.units[0].ap == 0, "dash follows preview")
	_check(not s.preview(0,"attack",s.units[4].pos).ok, "cannot overspend AP")
	s.reset()
	s.units[0].pos = Vector2i(4,5)
	s._refresh()
	_check(s.path(0, Vector2i(6,7)).size() >= 4, "no clipping through corners")

func _cover_and_visibility() -> void:
	var s := Sim.new()
	_check(s.cover(Vector2i(8,23),Vector2i(8,18)) == 1, "partial cover")
	_check(s.cover(Vector2i(8,23),Vector2i(4,23)) == 0, "flanking")
	_check(s.cover(Vector2i(15,23),Vector2i(15,19)) == 2, "full cover")
	var wall := Vector2i(8,13)
	var near := Vector2i(8,14)
	var far := Vector2i(8,12)
	s.units[0].pos = near
	s._refresh()
	_check(not s.visible.has(far) and not s.moves(0).has(wall), "wall obscures route")
	_check(s.visible.has(Vector2i(12,13)) and not s.visible.has(Vector2i(12,12)),
			"near faces of contiguous walls visible without showing interior")
	_check(_has(s.act(0,"attack",wall),"prop") and s.props[wall].hp == 1 and
			not s.visible.has(far), "first damage leaves wall intact")
	_check(not s.can_order(0) and s.act(0,"attack",wall).is_empty(),"fire at cover ends orders")
	s.end_turn()
	s.end_turn()
	s.act(0,"attack",wall)
	_check(s.visible.has(far) and s.props[wall].hp == 0, "broken wall reveals interior")
	s.end_turn()
	s.end_turn()
	_check(s.moves(0).has(wall) and s.path(0,far) == [near,wall,far], "new route available")
	s.units[0].pos = Vector2i(0,31)
	s._refresh()
	_check(not s.visible.has(far) and s.explored.has(far), "exploration remembered")
	s.act(1,"attack",Vector2i(15,22))
	_check(s.props[Vector2i(15,21)].hp == 1 and s.props[Vector2i(15,22)].hp == 1,
			"two-cell car shares state")
	_check(s.observed_hp[Vector2i(15,21)] == 1 and s.observed_hp[Vector2i(15,22)] == 1,
			"both halves of a car have matching remembered damage")

func _fog_memory() -> void:
	var s := Sim.new()
	for id in [1,2,3]:
		s.units[id].hp = 0
	s.units[0].pos = Vector2i(7,30)
	s.units[8].pos = Vector2i(12,20)
	s.explored.clear()
	s.observed_hp.clear()
	s._refresh(true)
	var crate := Vector2i(12,21)
	_check(not s.explored.has(crate) and not s.observed_hp.has(crate), "unknown terrain")
	s.act(0,"move",Vector2i(17,30))
	_check(not s.visible.has(crate) and s.explored.has(crate) and s.observed_hp.get(crate) == 2,
			"terrain seen only in the middle of a dash is remembered")
	var seen := s.explored.duplicate()
	s.end_turn()
	s.act(8,"special",crate)
	s.act(8,"move",Vector2i(14,20))
	s.end_turn()
	_check(seen == s.explored and s.props[crate].hp == 0 and s.observed_hp[crate] == 2,
			"unseen actions cannot scout for the player or update prop memory")
	var resumed := Sim.new()
	_check(resumed.restore(bytes_to_var(var_to_bytes(s.dump()))) and
			resumed.observed_hp == s.observed_hp and resumed.explored == s.explored,
			"last observed state survives checkpoint independently of actual damage")
	resumed.act(0,"move",Vector2i(12,30))
	_check(resumed.visible.has(crate) and resumed.observed_hp.get(crate) == 0,
			"revisiting updates remembered cover")
	var legacy := s.dump()
	legacy.erase("observed_hp")
	_check(resumed.restore(legacy) and not resumed.observed_hp.has(crate),
			"old save does not divulge unseen damage")

func _unseen_movement() -> void:
	var s := Sim.new()
	s.units[0].pos = Vector2i(0,0)
	s._refresh()
	var hidden := Vector2i(8,5)
	var expected_moves := s.moves(0)
	var expected_sprint := s.sprint_moves(0)
	var expected_path := s.path(0,hidden)
	var expected_preview := s.preview(0,"move",hidden)
	s.units[5].pos = hidden
	s._refresh()
	_check(not s.visible.has(hidden) and hidden in expected_sprint and
			s.moves(0) == expected_moves and s.sprint_moves(0) == expected_sprint,
			"hidden soldiers do not punch holes in reachable overlays")
	_check(s.path(0,hidden) == expected_path and s.preview(0,"move",hidden) == expected_preview,
			"route and cost do not disclose enemy positions")
	var events := s.act(0,"special",hidden)
	_check(_has(events,"move") and _has(events,"notice") and s.units[0].pos == expected_path[-2]
			and s.unit_at(hidden) == 5 and hidden in s.visible,
			"unexpected contact stops the actor safely before the occupied square")

func _specials() -> void:
	var s := Sim.new()
	s.act(0,"move",Vector2i(11,25))
	_check(not s.moves(0).has(Vector2i(4,26)), "normal move limited to five")
	_check(s.sprint_moves(0).has(Vector2i(4,26)), "sprint highlights with 1 AP remaining")
	var events := s.act(0,"special",Vector2i(4,26))
	_check(_has(events,"move") and s.units[0].ap == 0, "scout sprint")
	s.units[2].hp = 2
	events = s.act(2,"special",s.units[2].pos)
	_check(s.units[2].hp == 6 and events[0].heal == 4, "medic heal")
	_check(not s.preview(2,"special",s.units[2].pos).ok, "special once per round")
	events = s.act(3,"special",Vector2i(13,24))
	_check(_has(events,"prop") and not s._solid(Vector2i(13,24)), "engineer clears")
	s.act(1,"special",s.units[1].pos)
	_check(s.units[1].reactions==2 and s.units[1].ap == 0, "Arda reserves both AP")
	s.end_turn()
	events = s.act(4,"move",Vector2i(10,21))
	_check(_has(events,"attack") and s.units[1].reactions==1, "reaction on movement")
	_check(_has(s.act(4,"move",Vector2i(10,22)),"attack") and s.units[1].reactions==0, "second order spends the second shot")

func _finishing_orders() -> void:
	for order in ["attack","grenade"]:
		var s := Sim.new()
		s.case_cell = s.units[0].pos
		var target: Vector2i = Vector2i(10,24)
		_check(s.preview(0,"interact",s.case_cell).ok,"case initially available")
		_check(s.preview(0,order,target).get("ends_turn",false),"finishing warning "+order)
		s.act(0,order,target)
		_check(not s.can_order(0) and s.interaction_cell(0)==s.INVALID and s.act(0,"interact",s.case_cell).is_empty(),"finish blocks free pickup "+order)
		var loaded := Sim.new()
		_check(loaded.restore(s.dump()) and not loaded.can_order(0) and loaded.can_order(1),"finish survives save "+order)
		loaded.end_turn()
		loaded.end_turn()
		_check(loaded.preview(0,"interact",loaded.case_cell).ok,"next turn restores free pickup")

func _overwatch() -> void:
	for id in 10:
		var game := Sim.new()
		if id>=4: game.end_turn()
		var u:Dictionary = game.units[id]
		var before := game.dump()
		var order := game.preview(id,"overwatch",u.pos)
		_check(order.ok and order.ends_turn and order.cost==2 and game.dump()==before,"manual preview "+u.name)
		game.act(id,"overwatch",u.pos)
		_check(u.reactions==(2 if id==1 else 1) and u.finished and not game.can_order(id),"arm "+u.name)
		game.end_turn()
		_check(u.reactions>0,"survives opponent turn")
		game.end_turn()
		_check(u.reactions==0 and u.ap==2 and not u.finished,"watch expires")
	var s := Sim.new()
	s.props.clear()
	s.units[1].pos = Vector2i(5,21)
	s.units[5].pos = Vector2i(1,17)
	s._refresh(true)
	s.act(1,"overwatch",s.units[1].pos)
	s.end_turn()
	var turns := s.act(5,"special",Vector2i(9,17))
	var shots := turns.filter(func(e):return e.get("reaction",false))
	_check(shots.size()==1 and s.units[1].reactions==1 and s.units[5].pos==Vector2i(9,17),"one shot on a long Sprint")
	_check(s.units[5].ap==1 and s.can_order(5),"reaction does not close mover's turn")
	# A minimal arena cannot be a valid full-map checkpoint.
	s.reset()
	s.act(1,"overwatch",s.units[1].pos)
	s.end_turn()
	s.act(4,"move",Vector2i(10,21))
	var resumed := Sim.new()
	_check(resumed.restore(s.dump()) and resumed.units[1].reactions==1,"save the remaining reaction")
	_check(s.act(4,"move",Vector2i(10,22))==resumed.act(4,"move",Vector2i(10,22)),"resumed reaction and RNG match")
	s.reset()
	s.act(1,"move",Vector2i(12,26))
	s.act(1,"overwatch",s.units[1].pos)
	_check(s.units[1].reactions==1,"moving costs one of Arda's shots")
	var old := s.dump()
	old.version = 2
	for u in old.units:
		u.reserve = u.reactions>0
		u.erase("reactions")
		u.erase("finished")
	_check(resumed.restore(old) and resumed.units[1].reactions==1 and not resumed.can_order(1),"migrate old reserve")
	s.reset()
	s.end_turn()
	_check(s.units.all(func(u):return u.reactions==0),"ending a turn never arms Overwatch")
	s.act(4,"overwatch",s.units[4].pos)
	s.end_turn()
	var path := [Vector2i(11,26),Vector2i(11,25),Vector2i(11,24)]
	_check(s.first_exposure(path)==path[1],"warn at first crossed tile")
	s.visible.erase(s.units[4].pos)
	_check(s.first_exposure(path)==s.INVALID,"hidden guard stays secret")

func _crossfire() -> void:
	var s := Sim.new()
	for seed_value in [0,2]:
		s.reset(seed_value)
		s.props.clear()
		s.units[0].pos = Vector2i(6,9)
		s.units[0].hp = 4
		s.carrier = 0
		s.case_cell = s.units[0].pos
		s.alarm = true
		for k in 4: s.units[4+k].pos = Vector2i(5+k,3)
		s._refresh(true)
		s.end_turn()
		for k in 4: s.act(4+k,"overwatch",s.units[4+k].pos)
		s.end_turn()
		var events := s.act(0,"move",Vector2i(6,5))
		var shots := events.filter(func(e):return e.type=="attack")
		_check(events[0].type=="move" and events[0].cell==Vector2i(6,8),"interrupt at first exposed step")
		for i in shots.size():
			_check(shots[i].id==4+i and shots[i].cell==Vector2i(6,8),"stable watcher order and tile")
		if seed_value==0:
			_check(shots.size()==4 and s.case_cell==Vector2i(6,5) and s.units[0].hp==4,"survivor finishes route")
			_check(s.units.all(func(u):return u.reactions==0),"misses spend reactions")
		else:
			_check(_has(events,"down") and s.carrier==-1 and s.case_cell==Vector2i(6,8),"carrier drops case on trigger tile")
			_check(shots.size()==3 and s.units[7].reactions==1 and s.alarm,"stop after killing shot")

func _officers() -> void:
	var s := Sim.new()
	s.reset(42)
	for u in s.units: u.grenades = 0
	s.end_turn()
	var events := s.ai_step()
	_check(events[0].type=="order" and events[0].id==4 and s.known_mark(0),"officer identifies a visible priority")
	_check(s.patrol_contacts==[s.units[0].pos,s.INVALID] and s.marks==[0,-1],"distant patrol did not hear the order")
	_check(s.units[4].finished and s.units[4].ap==0,"officer shoots under the same rules")
	var restored := Sim.new()
	_check(restored.restore(s.dump()) and restored.marks==s.marks,"preserve priority on resume")
	restored.visible.erase(restored.units[4].pos)
	_check(not restored.known_mark(0),"conceal unobserved orders")
	restored._hurt(4,99,[])
	_check(restored.marks[0]<0 and not restored._ordered(5,1) and restored.units[5].hp>0,"officer loss cancels the flank")
	restored.units[5].pos = Vector2i(30,29)
	restored.marks[0] = 0
	_check(restored._contact(5)==-1,"a priority alone never grants a firing solution")
	var prior:Vector2i = s.units[5].pos
	events = s.ai_step()
	var origin := Vector2(s.units[4].pos-s.units[0].pos).normalized()
	var before := absf(origin.cross(Vector2(prior-s.units[0].pos).normalized()))
	var after := absf(origin.cross(Vector2(s.units[5].pos-s.units[0].pos).normalized()))
	_check(_has(events,"move") and after>before and s.units[5].ap==1,"flanker spends AP to widen the angle")
	_check(_has(s.ai_step(),"attack") and s.units[5].finished,"flanker has to spend the other action to fire")
	for i in 3:
		if s.team==1: s.ai_step()
	_check(s.units[6].reactions==1 and s.units[6].finished,"third soldier covers the lane")
	var door := s._distances(Vector2i(8,14),5)
	_check(door.get(Vector2i(8,12))==4 and Vector2i(8,13) not in door,"formation follows the door, no diagonal squeezing")
	s.end_turn()
	_check(s.marks==[-1,-1],"old priority expires before issuing a new order")

func _patrol_alert() -> void:
	var s := Sim.new()
	s._report(4,s.units[0].pos)
	_check(s.patrol_contacts==[s.units[0].pos,s.INVALID],"independent contacts")
	s.units[0].pos = Vector2i(9,10)
	s._refresh()
	s.preview(0,"interact",s.case_cell)
	_check(not s.alarm,"case hover does not alert defenders")
	s.act(0,"interact",s.case_cell)
	_check(s.alarm and s.patrol_contacts==[s.CUSTOMS,s.CUSTOMS],"first pickup alerts both teams")
	s.act(0,"move",Vector2i(9,8))
	_check(s.patrol_contacts[0]!=s.case_cell,"hidden carrier does not report steps")
	s._hurt(0,9,[])
	var restored := Sim.new()
	_check(restored.restore(s.dump()) and restored.alarm and restored.carrier==-1,"alarm persists after case drop and restore")
	restored._report(8,Vector2i(18,9))
	_check(restored.patrol_contacts==[Vector2i(18,9),Vector2i(18,9)],"patrol sighting shared after alarm")

func _crane_and_objectives() -> void:
	var s := Sim.new()
	s.units[0].pos = s.crane_cell
	s.units[1].pos = Vector2i(26,9)
	s._refresh()
	_check(not s.preview(0,"interact",s.crane_cell).ok, "occupied crane bay")
	s.units[1].pos = Vector2i(26,11)
	s._refresh()
	var events := s.act(0,"interact",s.crane_cell)
	_check(_has(events,"crane") and s._solid(Vector2i(26,9)) and not s._solid(Vector2i(21,9)),
			"crane swaps occupied cells")
	_check(not s.preview(0,"interact",s.crane_cell).ok, "once per turn")
	s.reset()
	s.units[0].pos = Vector2i(9,10)
	s._refresh()
	s.act(0,"interact",s.case_cell)
	_check(s.carrier == 0 and s.case_cell == s.units[0].pos, "pick up")
	s.act(0,"move",Vector2i(9,8))
	_check(s.case_cell == Vector2i(9,8), "case follows carrier")
	s.units[0].hp = 1
	s.units[6].pos = Vector2i(11,9)
	s._refresh()
	s.end_turn()
	for i in range(10):
		if s.carrier < 0:
			break
		s.act(6,"attack",s.units[0].pos)
		s.end_turn()
		s.end_turn()
	_check(s.units[0].hp == 0 and s.carrier == -1 and s.case_cell == Vector2i(9,8),
			"downed carrier drops recoverable case")
	s.end_turn()
	s.units[1].pos = s.exits[1]
	s._refresh()
	_check(not s.preview(1,"interact",s.exits[1]).ok, "exit requires the case")
	s.case_cell = s.exits[1]
	s.act(1,"interact",s.exits[1])
	s.act(1,"interact",s.exits[1])
	_check(s.outcome == "victory" and s.end_turn().is_empty(), "recover case at ferry and win")

func _roundtrip() -> void:
	var a := Sim.new()
	var b := Sim.new()
	a.reset(71)
	a.act(3,"special",Vector2i(13,24))
	a.act(0,"attack",a.units[4].pos)
	a.act(1,"special",a.units[1].pos)
	a.end_turn()
	var disk: Dictionary = bytes_to_var(var_to_bytes(a.dump()))
	_check(not b.restore({}), "bad save rejected")
	var corrupt := disk.duplicate(true)
	corrupt.units[3].erase("hp")
	var previous := b.dump()
	_check(not b.restore(corrupt) and b.dump() == previous, "partial save rejected atomically")
	_check(b.restore(disk) and a.dump() == b.dump() and a.visible == b.visible,
			"save restores all tactical data")
	var steps := 0
	while a.team == 1 and steps < 15:
		_check(a.ai_step() == b.ai_step(), "same AI events after reload")
		steps += 1
	_check(a.dump() == b.dump() and a.team == 0 and a.round_no == 2,
			"AI turn terminates and random outcomes match")
	_check(disk.round_no == 1 and disk.units[4].ap == 2, "save snapshot has no shared state")

func _defeat() -> void:
	var s := Sim.new()
	for turn in range(30):
		s.end_turn()
		for j in range(13):
			if s.team == 0 or s.outcome != "":
				break
			s.ai_step()
		if s.outcome != "":
			break
	_check(s.outcome == "defeat" and s.ai_step().is_empty(), "enemy can defeat idle squad")

func _full_mission() -> void:
	# Validate paths through the unmodified terrain without relying on dice.
	var s := Sim.new()
	for u in s.units:
		if u.team == 1:
			u.hp = 0
	for goal in [Vector2i(9,23), Vector2i(9,17), Vector2i(9,13), Vector2i(9,9),
			Vector2i(13,10), Vector2i(17,8), Vector2i(21,4), Vector2i(24,0)]:
		s.end_turn()
		s.ai_step()
		var ok := _has(s.act(0,"move",goal), "move")
		_check(ok, "reachable objective route through %s" % goal)
		if goal == Vector2i(9,9):
			s.act(0,"interact",goal)
	s.end_turn()
	s.ai_step()
	s.act(0,"interact",s.units[0].pos)
	_check(s.outcome == "victory", "mission plays to completion")
