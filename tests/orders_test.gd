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
	game.sim = game.Sim.new() # The Last Ferry regression fixtures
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
	await watch_orders()
	await indoor()
	await foreground()
	await area()
	await doorway()
	await stances()
	await reactions()
	storm()
	game.handle("title")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	print("Order checks: %d, failures: %d" % [counts,failures])
	done = true
	if game.sound.ambience:
		game.sound.set_mute(true)
		await create_timer(.12).timeout
	quit(1 if failures else 0)

func awareness():
	reset()
	await sync()
	var r = game.radio
	r.mode = 0
	r.start(s)
	r.tick(.05,game.sound)
	check(r.active.get("kind")=="group" and r.history.has_all([4,5]) and not r.history.has(9),"only visible patrol members speak")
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
	s.units[3].reactions = 1
	s.units[3].finished = true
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

func watch_orders():
	reset()
	s.case_cell = s.units[0].pos
	await sync()
	click(game.hud.zones.overwatch.get_center())
	finish_batch()
	check(game.selected==1 and s.units[0].reactions==1 and s.interaction_cell(0)==s.INVALID,"Overwatch button closes even free actions")
	key(KEY_O)
	finish_batch()
	check(s.units[1].reactions==2 and game.selected==2,"O prepares two reactions for Arda")
	key(KEY_ENTER)
	check(s.units[2].reactions==0 and s.units[3].reactions==0,"unused AP do not become reactions")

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

func foreground():
	# A camera ray through a prop's upper face can land a tile beyond it.
	for kind in ["crate","car","stall","fence","cargo"]:
		reset()
		var at := Vector2i(8,29)
		if kind=="cargo":
			at = Vector2i(22,9)
		else:
			s._prop(kind,at.x,at.y)
			if kind=="car": at.x += 1 # The trailing half shares the first mesh.
		var dest := at+Vector2i.UP
		s.units[0].pos = dest+Vector2i.LEFT
		view(game.point(dest),10.,0.)
		await sync()
		var mouse:Vector2 = game.project(game.point(dest))
		var before = s.dump()
		game.update_mouse(mouse)
		game.animate_cutaways(.25)
		check(game.chosen=="move" and game.hover==dest and game.prediction.get("ok",false),kind+" floor wins")
		check(not game.obscuring_walls.is_empty() and s.dump()==before,kind+" fades without changing the board")
		if kind!="cargo":
			game.handle("attack")
			game.update_mouse(mouse)
			check(game.hover==at,kind+" can be targeted explicitly")
		game.handle("move")
		click(mouse)
		check(s.units[0].pos==dest,kind+" click follows the route")
		finish_batch()
		if kind!="cargo":
			var base := Vector2i(8,29)
			game.props[base].queue_free()
			game.props.erase(base)
			game.prop_hp.erase(base)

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
	check(s.units[0].grenades==0 and s.units[0].ap==0 and s.units[0].hp==6 and s.units[0].finished,"confirmed once, orders closed")
	game.playback(.35)
	check(game.current.has("token"),"ability playback starts")
	game.playback(.26)
	check(game.current.has("played") and game.ground.effects.get_child_count()>=15,"impact effects spawned")
	await picture("impact")
	finish_batch()
	check(game.selected==1 and s.can_order(1),"grenade passes control to Arda")
	game.select_unit(0)
	key(KEY_G)
	check(game.mode!="grenade","spent action remains disabled")

func doorway():
	for side in [1,-1]:
		reset()
		s.units[0].pos = Vector2i(9-side,14)
		s.units[4].pos = Vector2i(9,10)
		view(Vector3(9,0,12),10.,-side*PI/4)
		await sync()
		game.sync_world(true)
		game.playback(.2)
		game.update_mouse(game.project(game.point(s.units[4].pos)))
		check(game.chosen=="attack" and game.prediction.get("lean",Vector2i.ZERO)==Vector2i(side,0),"corner action preview")
		if side==1: await picture("corner")
		var before:int = game.shown_hp[4]
		game.command("attack",s.units[4].pos)
		game.playback(.18)
		check(game.current.get("played",false) and game.crew[0].position==game.point(s.units[0].pos),"lean leaves root on tile")
		check(absf(game.current.muzzle.x-9.)<.51,"barrel clears the jamb")
		check(game.shown_hp[4]==before and game.ground.effects.get_child_count()>0,"flash before hit")
		check(game.log_lines.is_empty(),"the log waits for the impact")
		if side==1: await picture("rifle")
		game.playback(.075)
		check(game.current.get("landed",false) and game.shown_hp[4]<before and game.shown_hp[4]==s.units[4].hp,"damage lands once during recoil")
		check(game.log_lines.size()==2,"shot and damage reported on impact")
		if side==1: await picture("strike")
		finish_batch()
		check(game.shown_hp[4]==s.units[4].hp,"impact never charged twice")

func stances():
	reset()
	s.units[0].pos = Vector2i(5,26)
	s.units[1].pos = Vector2i(6,23)
	view(Vector3(5,0,25),8.)
	await sync()
	game.sync_world(true)
	game.playback(.1)
	var scout:Node3D = game.crew[0]
	var rifle:Node3D = game.crew[1]
	check(scout.basis.z.dot(Vector3.FORWARD)>.9,"back toward car")
	var rig = scout.get_meta("character")
	check(rig.wall.length()>.42 and rig.wall.length()<.62,"cover uses car surface")
	check(game.kit.chest(rifle).y<game.kit.chest(scout).y-.1,"low crate crouch")
	await picture("cover")
	s.props[Vector2i(6,24)].hp = 0
	await sync()
	var start:float = game.kit.chest(rifle).y
	game.playback(.1)
	var mid:float = game.kit.chest(rifle).y
	game.playback(.25)
	check(start<mid and mid<game.kit.chest(rifle).y and rifle.position==game.point(s.units[1].pos),"stand smoothly after cover breaks")

func reactions():
	reset()
	s.units[0].pos = Vector2i(8,14)
	await sync()
	game.sync_world(true)
	game.playback(.2)
	var actor = game.crew[0].get_meta("character")
	var pack:Vector3 = actor.bones.global_transform*actor.bones.get_bone_global_pose(actor.indices.chest)*(Vector3(0,1,28.6)/143.)
	check(absf(pack.z-13.15)<.05,"scout pack sits against thin plaster")
	reset()
	s.end_turn()
	s.act(4,"overwatch",s.units[4].pos)
	s.end_turn()
	await sync()
	s.visible.erase(s.units[4].pos)
	game.crew[4].hide()
	game.command("move",Vector2i(11,25))
	game.playback(.16)
	game.playback(.1*2.2)
	check(game.current.type=="attack" and game.current.get("landed",false),"quick playback crosses both shot cues")
	check(not game.crew[4].visible and not game.current.has("muzzle"),"final vision cannot reveal a hidden shooter early")
	check(game.shown_hp[0]==s.units[0].hp,"incoming damage survives a concealed muzzle")
	finish_batch()

class WeatherAudio:
	var heard := []
	func cue(key): heard.append(key)

func storm():
	reset()
	var saved = s.dump()
	var sounds := WeatherAudio.new()
	var w = game.weather
	var start:float = w.next_storm
	w.tick(start,.016,false,sounds)
	var delay:float = w.thunder_at-start
	check(delay>1.6 and delay<4. and w.next_storm-start>=38.,"distant thunder and widely spaced storms")
	w.tick(start+.12,.016,true,sounds)
	check(w.flash>.95 and sounds.heard.is_empty(),"light reaches the menu first")
	check(game.sun.light_energy>game.Weather.MOON*2. and game.sun.global_basis.z.x>0.,"lightning from a new angle")
	w.tick(start+.25,.016,false,sounds)
	var dim:float = w.flash
	w.tick(start+.39,.016,false,sounds)
	check(dim<w.flash and w.flash<.4,"weak second stroke")
	w.tick(start+delay+.01,.016,false,sounds)
	w.tick(start+delay+.02,.016,false,sounds)
	check(w.flash==0. and sounds.heard==["thunder"],"single delayed thunder cue")
	check(is_equal_approx(w.sky.ambient_light_energy,w.NIGHT),"night restores after the afterglow")
	check(saved==s.dump(),"weather never advances combat rolls, sight or orders")
	var sound = game.sound
	for key in sound.LAYERS:
		check(sound.variant(key).get_length()>.3 and key in sound.LEVEL_DB,key+" sample and gain")
	if sound.channels.is_empty(): return
	sound.set_mute(false)
	sound.set_level("ambient",80)
	var index:int = sound.index
	sound.cue("thunder")
	check(sound.channels[index].get_meta("group")=="ambient","thunder follows Ambience")
	sound.set_level("ambient",0)
	check(not sound.channels[index].playing,"silence the thunder mid-roll")
	index = sound.index
	sound.cue("thunder")
	check(sound.index==index,"ambient slider blocks new thunder")
	sound.set_level("ambient",80)
	sound.set_mute(true)
	sound.cue("thunder")
	sound.cue("attack")
	check(sound.index==index,"mute blocks storm and gunfire")

func _process(_delta):
	if not done and Engine.get_process_frames()>280: quit(1)
	return false
