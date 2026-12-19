extends SceneTree
## Real controller, input dispatch and HUD hit areas. --pictures records the
## same test states in a rendered run, using an isolated checkpoint file.
var game
var s
var counts := 0
var failures := 0
var pictures := false
var done := false

func _initialize():
	run.call_deferred()

func check(value:bool, label:String):
	counts += 1
	if not value:
		failures += 1
		printerr("FAIL: ", label)

func key(code:int, reverse:=false):
	var event := InputEventKey.new()
	event.keycode = code
	event.shift_pressed = reverse
	event.pressed = true
	game._input(event)

func click(where:Vector2,right:=false):
	var event := InputEventMouseButton.new()
	event.position = where
	event.pressed = true
	event.button_index = MOUSE_BUTTON_RIGHT if right else MOUSE_BUTTON_LEFT
	game._input(event)

func view(at:Vector3, size:float, angle:=PI/4):
	game.goal = at
	game.focus = at
	game.zoom = size
	game.zoom_goal = size
	game.turn_goal = angle
	game.angle = angle
	game.move_view(.1)
	game.update_mouse(Vector2(-100,-100))
	game.animate_cutaways(.25)

func sync():
	s._refresh(true)
	game.sync_world()
	game.toast_time = 0
	game.hud.queue_redraw()
	await process_frame
	await process_frame

func picture(label:String):
	if not pictures: return
	game.hud.queue_redraw()
	await game.capture(label)

func reset():
	game.begin()
	s.reset(42)
	game.toast_time = 0.
	game.sync_world()
	view(Vector3(10.9,0,23.7),14.)

func finish_batch():
	for i in 100:
		if game.queue.is_empty() and game.current.is_empty(): return
		game.playback(.1)
	check(false,"event queue stalled")

func run():
	pictures = "--pictures" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	game = preload("res://main.tscn").instantiate()
	game.save_path = "user://orders_%d.dat" % Time.get_ticks_usec()
	root.add_child(game)
	game.set_process(false)
	game.qa = "res://screens"
	s = game.sim
	await process_frame
	game.handle("settings")
	await picture("settings")
	game.handle("back")
	await awareness()
	await projections()
	await rotation()
	await free_actions()
	await indoor()
	await area()
	await doorway()
	game.handle("title")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	print("Order checks: %d, failures: %d" % [counts,failures])
	done = true
	quit(1 if failures else 0)

func awareness():
	reset()
	await sync()
	var r = game.radio
	r.mode = 0
	r.start(s)
	r.tick(.05,game.sound)
	check(r.active.get("kind")=="contact" and not r.history.has(9),"only visible contacts speak")
	var g = game.ground
	g.show_range(game)
	check(g.circle.visible and g.circle.scale.x==8 and g.circle.mesh==g.solid_ring,"selected range")
	await picture("radio")
	game.update_mouse(game.hud.zones.grenade.get_center())
	g.show_range(game)
	check(g.circle.scale.x==5 and game.mode=="move","grenade hover range")
	await picture("throw_range")
	game.update_mouse(game.project(game.point(Vector2i(9,25))))
	g.show_range(game)
	check(g.circle.mesh==g.dashed_ring and g.circle.position.x==9,"move preview follows destination")
	r.tick(3.7,game.sound)
	r.offer("more",0)
	check(r.active.is_empty() and r.pending.is_empty(),"contact cooldown")
	r.tick(4.4,game.sound)
	r.offer("more",0)
	r.offer("case",2,1)
	r.tick(.1,game.sound)
	check(r.active.kind=="case","objective priority")
	r.start(s,r.history,true)
	r.observe(s)
	check(r.pending.is_empty(),"checkpoint radio history")
	r.start(s,null,true)
	check(r.pending.is_empty() and r.history.has(4),"legacy radio history")
	r.mode=2
	r.offer("drop",4)
	check(r.pending.is_empty(),"off suppresses chatter")
	r.mode=1
	r.offer("more",0)
	r.tick(.1,game.sound)
	check(not r.active.is_empty(),"text mode")
	r.mode=0
	r.clear()
	var phrases := {}
	for rows in r.LINES.values():
		for line in rows: phrases[line]=true
	check(phrases.size()>=40,"distinct radio dialogue")
	s.explored[s.case_cell]=true
	s.explored[s.crane_cell]=true
	s._last_contact=s.units[0].pos
	r.observe(s)
	check(r.history.has_all(["case","customs","crane","detected"]),"confirmed objective and detection triggers")
	s.carrier=0
	s.visible[s.exits[0]]=true
	r.observe(s)
	check(r.history.has("ferry") and r.pending.front().kind=="recover","carrier reaches ferry sight")
	s.units[0].hp=0
	s.carrier=-1
	r.observe(s)
	check(r.pending.front().kind=="drop" and r.pending.any(func(p):return p.kind=="down"),"case drop and casualty reports")
	reset()
	r.clear()
	g.circle.hide()
	s.units[0].pos = Vector2i(9,10)
	s.units[4].pos = Vector2i(8,14)
	view(Vector3(9,0,12),11.,PI/4)
	await sync()
	game.set_mode("attack")
	game.update_mouse(game.project(game.point(s.units[4].pos)))
	check(game.prediction.get("target_lean")==Vector2i.RIGHT,"reverse doorway direct target")
	g.show_range(game)
	await picture("return_fire")
	game.command("attack",s.units[4].pos)
	game.playback(.2)
	check(game.crew[4].position==game.point(s.units[4].pos),"defender stays on tile")
	finish_batch()
	g.circle.hide()

func projections():
	reset()
	# Bring several visible contacts into the market, including one beyond
	# the range from this candidate destination.
	s.units[5].pos = Vector2i(4,25)
	s.units[6].pos = Vector2i(18,25)
	s.units[7].pos = Vector2i(12,20)
	await sync()
	var snapshot = s.dump()
	var tile := Vector2i(9,25)
	game.update_mouse(game.project(game.point(tile)))
	check(game.hover==tile and game.prediction.get("cost")==1,"movement preview")
	check(game.forecast.size()>=3 and game.forecast.has(4),"multiple projected markers")
	check(game.forecast.values().any(func(row):return row.chance>0),"projected percentage")
	check(game.forecast.values().any(func(row):return row.text=="Out of range"),"out of range label")
	game.ground.show_range(game)
	await picture("forecast")
	game.ground.circle.hide()
	check(game.hud.target_results()==game.forecast,"all movement tags follow the forecast")
	var safe := Rect2(10,76,1420,565)
	var used:Array[Rect2] = []
	for i in 6:
		var box:Rect2 = game.hud.place_tag(Vector2(210,185),Vector2(124,38),safe,used)
		check(safe.encloses(box) and not used.any(func(r):return r.intersects(box)),"crowded tags stay separated")
		used.append(box.grow(4))
	var target:Vector2 = game.project(game.point(s.units[4].pos))
	for mode in ["move","attack"]:
		game.set_mode(mode)
		game.update_mouse(target)
		var direct:Dictionary = game.hud.target_results()
		check(direct.has(4) and direct.size()==1 and direct[4].chance==game.prediction.chance,mode+" directly targets a single enemy")
	await picture("target")
	game.set_mode("move")
	for c in game.reachable:
		if game.reachable[c]!=2: continue
		game.update_mouse(game.project(game.point(c)))
		if game.hover==c and game.chosen=="move" and game.route.size()>1: break
	check(game.prediction.get("cost")==2 and game.forecast.size()>=3,"final AP preview retained")
	check(s.dump()==snapshot,"forecast does not change game state")
	key(KEY_R)
	game.update_mouse(game.project(game.point(tile)))
	check(not game.forecast.is_empty() and game.chosen=="special","scout sprint preview")
	key(KEY_TAB)
	check(game.forecast.is_empty() and game.route.is_empty(),"changing soldier invalidates forecast")

func rotation():
	reset()
	s.units[1].ap = 0
	s.units[2].hp = 0
	await sync()
	key(KEY_TAB)
	check(game.selected==3,"Tab skips spent and fallen soldiers")
	key(KEY_TAB)
	check(game.selected==0,"Tab wraps")
	key(KEY_TAB,true)
	check(game.selected==3,"Shift Tab reverses")
	key(KEY_2)
	check(game.selected==1 and game.reachable.is_empty(),"inspect exhausted ally")
	key(KEY_TAB)
	s.units[0].ap = 0
	s.units[3].ap = 1
	await sync()
	game.command("move",Vector2i(13,27))
	check(not game.queue.is_empty() and s.team==0,"final move queued before auto end")
	game.playback(.04)
	check(s.team==0 and not game.current.is_empty(),"wait for animation")
	game.handle("pause")
	var time = game.elapsed
	game._process(.1)
	check(s.team==0 and time==game.elapsed,"pause holds auto end")
	game.handle("resume")
	game.playback(.4)
	check(s.team==1 and game.queue.size()==1 and game.queue[0].type=="turn","exactly one auto end")
	key(KEY_ENTER)
	check(s.team==1 and game.queue.size()==1,"no double end during playback")
	for i in 180:
		game.playback(.15)
		if game.ready_for_orders(): break
	check(s.round_no==2 and s.team==0 and game.ready_for_orders(),"enemy playback returns control")
	reset()
	key(KEY_ENTER)
	check(s.team==1,"manual end still works with AP")

func free_actions():
	reset()
	for u in s.units: u.ap = 0
	s.units[0].pos = Vector2i(9,11)
	s.units[0].ap = 1
	s.units[1].pos = s.crane_cell
	s.units[3].reserve = true
	await sync()
	check(not s.can_order(1) and not s.preview(1,"interact",s.crane_cell).ok,"crane still costs AP")
	check(not s.can_order(3),"reserved reaction is not a free order")
	game.command("move",Vector2i(9,10))
	finish_batch()
	check(game.ready_for_orders() and s.units[0].ap==0 and s.can_order(0),"free pickup prevents auto end")
	check(s.moves(0).is_empty() and not s.preview(0,"grenade",s.case_cell).ok,"paid actions unavailable at zero")
	game.handle("unit3")
	key(KEY_TAB)
	check(game.selected==0 and game.nearest_action()==s.case_cell,"Tab finds a free order")
	game.checkpoint()
	game.handle("start")
	game.handle("load")
	check(game.ready_for_orders() and s.can_order(0),"reload retains free action")
	game.toast_time = 0
	view(Vector3(9,0,9.6),10.)
	await sync()
	await picture("free")
	key(KEY_SPACE)
	check(s.carrier==0 and s.units[0].ap==0,"free pickup executed")
	finish_batch()
	check(s.team==1 and s.round_no==1,"pickup followed by auto end")
	reset()
	for u in s.units: u.ap = 0
	s.units[0].pos = Vector2i(24,1)
	s.units[0].ap = 1
	s.carrier = 0
	s.case_cell = s.units[0].pos
	await sync()
	game.command("move",Vector2i(24,0))
	finish_batch()
	check(game.ready_for_orders() and s.can_order(0) and s.units[0].ap==0,"last AP move to ferry")
	game.hud.queue_redraw()
	await process_frame
	await process_frame
	click(game.hud.zones.interact.get_center())
	finish_batch()
	check(s.outcome=="victory" and game.screen=="victory" and s.team==0,"board for free before enemy turn")
	reset()
	for u in s.units: u.ap = 0
	s.units[0].pos = Vector2i(9,10)
	await sync()
	key(KEY_ENTER)
	check(s.team==1 and s.carrier<0,"voluntary end forfeits free action")
	reset()
	for u in s.units: u.ap = 0
	game.checkpoint()
	game.handle("load")
	check(s.team==1 and game.queue.size()==1,"no stalled exhausted checkpoint")

func indoor():
	reset()
	s.units[0].pos = Vector2i(9,9)
	s.case_cell = Vector2i(12,10)
	for i in 4:
		var theta := PI/4+i*PI/2
		view(Vector3(9,0,10),9.,theta)
		await sync()
		var cell := Vector2i(7 if sin(theta)>0 else 9,12 if cos(theta)>0 else 7)
		var mouse:Vector2 = game.project(game.point(cell))
		var before = s.dump()
		game.update_mouse(mouse)
		game.animate_cutaways(.2)
		check(game.hover==cell and game.chosen=="move" and game.prediction.get("ok",false),"indoor floor "+str(i))
		check(game.cutaway and not game.fading_walls.is_empty(),"obstructing wall fades "+str(i))
		if i==0: await picture("indoor")
		game.handle("attack")
		game.update_mouse(mouse)
		game.animate_cutaways(.2)
		check(game.hover!=cell and s.props.has(game.hover) and game.fading_walls.is_empty(),"explicit prop targeting "+str(i))
		check(s.dump()==before,"cutaway is visual only")
		game.handle("move")
		game.update_mouse(mouse)
		click(mouse)
		check(s.units[0].pos==cell,"indoor click follows hover "+str(i))
		finish_batch()
		s.units[0].pos = Vector2i(9,9)
		s.units[0].ap = 2
		game.select_unit(0)
	view(Vector3(9,0,10),9.)
	await sync()
	s.props[Vector2i(8,13)].hp = 0
	await sync()
	var cleared := Vector2i(8,13)
	game.update_mouse(game.project(game.point(cleared)))
	check(game.hover==cleared and game.chosen=="move" and game.prediction.ok,"cleared wall becomes floor")

func area():
	reset()
	s.units[4].pos = Vector2i(10,25)
	view(Vector3(11,0,25),10.)
	await sync()
	key(KEY_G)
	var cell := Vector2i(11,25)
	var mouse:Vector2 = game.project(game.point(cell))
	var before = s.dump()
	game.update_mouse(mouse)
	check(game.mode=="grenade" and game.prediction.get("friendly",false),"friendly footprint")
	click(mouse)
	check(game.confirm_cell==cell and before==s.dump(),"confirmation has no effect")
	await picture("friendly")
	game.update_mouse(game.project(game.point(Vector2i(12,25))))
	check(game.confirm_cell==game.INVALID,"changing target disarms")
	click(mouse)
	click(mouse,true)
	check(game.mode=="move" and before==s.dump() and game.confirm_cell==game.INVALID,"right click cancels")
	click(game.hud.zones.grenade.get_center())
	click(mouse)
	click(mouse)
	check(s.units[0].grenades==0 and s.units[0].ap==1 and s.units[0].hp==6,"confirmed once")
	game.playback(.35)
	check(game.current.has("token"),"ability playback starts")
	game.playback(.26)
	check(game.current.has("played") and game.ground.effects.get_child_count()>=15,"impact effects spawned")
	await picture("impact")
	finish_batch()
	key(KEY_G)
	check(game.mode!="grenade","spent action remains disabled")

func doorway():
	reset()
	s.units[0].pos = Vector2i(8,14)
	s.units[4].pos = Vector2i(9,10)
	view(Vector3(9,0,12),10.,-PI/4)
	await sync()
	game.update_mouse(game.project(game.point(s.units[4].pos)))
	check(game.chosen=="attack" and game.prediction.get("lean",Vector2i.ZERO)==Vector2i.RIGHT,"corner action preview")
	await picture("corner")
	game.command("attack",s.units[4].pos)
	game.playback(.18)
	check(game.current.get("played",false) and game.crew[0].position==game.point(s.units[0].pos),"lean leaves root on tile")
	finish_batch()

func _process(_delta):
	if not done and Engine.get_process_frames()>280: quit(1)
	return false
