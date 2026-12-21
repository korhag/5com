extends SceneTree
## Exercise projected orders and both sides of the visibility rules
## independently of the camera, mouse and animation controller.
const Sim := preload("res://sim.gd")
var count := 0
var failures := 0

func _initialize():
	quit(1)
	_doorway()
	_edges()
	_full_cover()
	_reaction()
	_projection()
	_flanks()
	_return_fire()
	_memory()
	print("Sight checks: %d, failures: %d" % [count, failures])
	quit(1 if failures else 0)

func check(condition: bool, label: String):
	count += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", label)

func arena(origin: Vector2i, target: Vector2i, clear := true) -> Sim:
	var s := Sim.new()
	if clear:
		s.props.clear()
	for u in s.units:
		if u.id not in [0,4]:
			u.hp = 0
	s.units[0].pos = origin
	s.units[4].pos = target
	s.explored.clear()
	s.observed_hp.clear()
	return s

func _doorway():
	var start := Vector2i(8,14)
	var target := Vector2i(9,10)
	var s := arena(start, target, false)
	s._refresh(true)
	check(not s._clear(start,target) and target in s.visible, "customs doorway reveals the opponent")
	var offer := s.preview(0, "attack", target)
	check(offer.ok and offer.get("lean")==Vector2i.RIGHT, "customs doorway side offset")
	var before := s.dump()
	var projected := s.forecast(0,start)
	check(s.dump()==before and projected[4].chance==offer.chance, "preview agrees with direct order")
	var events := s.act(0,"attack",target)
	check(events[0].lean==Vector2i.RIGHT and events[0].chance==offer.chance, "animated offset and committed odds")
	check(s.units[0].pos==start and not s.can_order(0), "lean preserves occupancy and ends the shooter's turn")
	s.props[Vector2i(9,14)] = s.props[Vector2i(8,13)].duplicate()
	s._refresh(true)
	check(target not in s.visible, "blocked side closes the opening")

func _edges():
	var origin := Vector2i(11,11)
	for front in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
		var side := Vector2i(-front.y,front.x)
		var target: Vector2i = origin + front*4 + side
		var s := arena(origin, target)
		for k in [-1,0,1]:
			var p: Vector2i = origin+front+side*k
			s._prop("wall",p.x,p.y)
		s._refresh(true)
		check(target not in s.visible and not s.preview(0,"attack",target).ok, "three continuous tiles block vision")
		var gap: Vector2i = origin+front+side
		s.act(0,"attack",gap)
		check(target not in s.visible, "damaged segment still blocks vision")
		s.end_turn()
		s.end_turn()
		s.act(0,"attack",gap)
		check(target in s.visible and s._viewpoint(origin,target)==origin+side, "clearing an edge opens vision")
		s._prop("window",origin.x+front.x,origin.y+front.y)
		s._refresh(true)
		check(s._viewpoint(origin,target)==origin, "windows retain direct vision")
		s._prop("crate",origin.x+front.x,origin.y+front.y)
		s._refresh(true)
		check(s._viewpoint(origin,target)==origin, "low cover retains direct vision")

func _full_cover():
	var s := arena(Vector2i(11,11),Vector2i(10,7))
	s._prop("car",11,10)
	s._refresh(true)
	check(s.preview(0,"attack",s.units[4].pos).get("lean")==Vector2i.LEFT,"full cover offers an opening on the left")
	s.units[0].pos = Vector2i(22,11)
	s.units[4].pos = Vector2i(22,7)
	s.units[1].hp = 9
	s.units[1].pos = s.crane_cell
	s._refresh(true)
	check(s.units[4].pos not in s.visible, "solid cargo blocks contact")
	s.act(1,"interact",s.crane_cell)
	check(s.preview(0,"attack",s.units[4].pos).get("lean")==Vector2i.ZERO, "moving cargo clears the sight cache")

func _reaction():
	var origin := Vector2i(11,11)
	var target := Vector2i(12,7)
	var s := arena(origin, target)
	s._prop("wall",11,10)
	s._prop("wall",10,10)
	s._refresh(true)
	s.units[0].reactions = 1
	s.end_turn()
	var events := s.act(4,"move",target+Vector2i.DOWN)
	var reactions := events.filter(func(e):return e.get("reaction",false))
	check(reactions.size()==1 and reactions[0].lean==Vector2i.RIGHT and s.units[0].reactions==0,"reserve through opening")
	s.units[0].pos = target
	s.units[4].pos = origin
	s._refresh()
	check(s._contact(4)==0 and s.preview(4,"attack",target).get("lean")==Vector2i.RIGHT,"AI uses the same opening")

func _projection():
	var s := arena(Vector2i(8,8),Vector2i(14,8))
	s.units[5].hp = 5
	s.units[5].pos = Vector2i(2,24)
	s._refresh(true)
	var before := s.dump()
	var seen := s.visible.duplicate()
	var far := s.forecast(0,Vector2i(5,8))
	check(far[4].text=="Out of range" and far[4].chance==0, "range label")
	check(far.size()==1 and not far.has(5), "hidden foe excluded")
	var destination := Vector2i(10,8)
	var projected := s.forecast(0,destination)
	check(projected[4].chance>0 and projected[4].text==str(projected[4].chance)+"%", "known odds")
	check(s.dump()==before and s.visible==seen,"preview never advances RNG, AP, position, or fog")
	s.act(0,"move",destination)
	var events := s.act(0,"attack",s.units[4].pos)
	check(events[0].chance==projected[4].chance,"movement forecast matches subsequent decision")

func _memory():
	# Both endpoints are observed at the edge of two separate sight discs.
	var s := arena(Vector2i(11,19),Vector2i(18,10))
	s.units[1].hp = 9
	s.units[1].pos = Vector2i(18,1)
	var destination := Vector2i(11,10)
	var wall := Vector2i(14,10)
	s._prop("wall",14,10)
	s._refresh(true)
	check(destination in s.visible and wall not in s.explored and s.units[4].pos in s.visible, "test geometry")
	check(s.forecast(0,destination)[4].text=="Unknown","missing terrain cannot be scouted")
	for x in range(11,19):
		s._remember(Vector2i(x,10))
	var observed := s.forecast(0,destination)
	check(observed[4].text=="Blocked","remembered obstruction")
	s.props[wall].hp = 0
	s._refresh(true)
	check(observed==s.forecast(0,destination) and s.observed_hp[wall]==2,"unseen change cannot be scouted")
	s.units[0].pos = destination
	s._refresh()
	check(s.forecast(0,destination)[4].chance>0,"new sight refreshes odds")

func _flanks():
	var start := Vector2i(8,8)
	var target := Vector2i(12,8)
	var s := arena(start,target)
	s._refresh(true)
	var open := s.preview(0,"attack",target)
	check(open.ok and not open.flanked and open.cover==0,"open ground has its own symbol")
	s._prop("crate",12,9)
	s._refresh(true)
	var flank := s.preview(0,"attack",target)
	check(flank.flanked and flank.chance==open.chance,"bypassing cover does not add an odds bonus")
	check(s.forecast(0,start)[4].flanked,"movement matches direct flank indicator")
	s.explored.erase(Vector2i(12,9))
	check(not s.forecast(0,start)[4].flanked,"unknown adjacent cover cannot reveal a flank")
	s._prop("crate",11,8)
	s._refresh(true)
	var half:Dictionary = s.forecast(0,start)[4]
	check(not half.flanked and half.cover==1 and half.chance==open.chance-20,"half shield and odds")
	s._prop("window",11,8)
	s._refresh(true)
	var full:Dictionary = s.forecast(0,start)[4]
	check(not full.flanked and full.cover==2 and full.chance==open.chance-40,"full shield and odds")

func _return_fire():
	for front in [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
		var side := Vector2i(-front.y,front.x)
		var target := Vector2i(12,12)
		var origin :Vector2i = target+front*4+side
		var s := arena(origin,target)
		for i in [-1,0]:
			var tile :Vector2i = target+front+side*i
			s._prop("wall",tile.x,tile.y)
		s._refresh(true)
		var shot := s.preview(0,"attack",target)
		check(target in s.visible and shot.get("target_lean")==side,"reciprocal opening reveals defender")
		check(shot.get("cover")==2 and shot.chance==42 and not shot.flanked,"return fire preserves full cover")
		check(s.forecast(0,origin)[4].chance==shot.chance,"forecast through defender opening")
		check(s.act(0,"attack",target)[0].get("target_lean")==side,"event includes defender pose")
		var gap :Vector2i = target+front+side
		s._prop("wall",gap.x,gap.y)
		s._refresh(true)
		check(target not in s.visible,"closed gap hides defender")
		s.props[gap].hp=0
		s._refresh(true)
		check(target in s.visible,"destroyed segment restores return fire")
		s.units[0].reactions=1
		s.end_turn()
		var events := s.act(4,"move",target-front)
		check(events.any(func(e):return e.get("reaction",false))==false,"moving behind the wall removes the contact")
		s.units[0].reactions=1
		events = s.act(4,"move",target)
		check(events.any(func(e):return e.get("reaction",false) and e.get("target_lean")==side),"reaction on return to opening")
