extends "res://tests/orders_test.gd"
## Real menu, playback and camera. Files use unique names, including the legacy fixture.

func run():
	pictures = "--pictures" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	game = preload("res://main.tscn").instantiate()
	var path := "user://dock_test_%d" % Time.get_ticks_usec()
	game.save_path = path+".dat"
	game.legacy_path = path+"_ferry.dat"
	game.settings_path = path+".cfg"
	var f := FileAccess.open(game.legacy_path,FileAccess.WRITE)
	f.store_var({"version":1,"battle":game.Sim.new().dump(),"selected":1,"angle":.72,"zoom":14.,"focus":Vector3(11,0,26)})
	f.close()
	root.add_child(game)
	game.set_process(false)
	game.fixed_map = true
	game.qa = "res://screens"
	await process_frame
	await picture("legacyOption")
	check(game.legacy_available and not game.can_load,"older checkpoint on title")
	game.handle("start")
	s = game.sim
	check(s.exchange and game.fog.data.get_width()==96 and game.crew.size()==13,"fresh deployment")
	await check_opening("dockside")
	var rotated:float = game.angle+PI/2
	view(Vector3(20,0,10),17.,rotated)
	game.checkpoint()
	game.title()
	await picture("twoSaves")
	game.handle("legacy")
	check(not game.sim.exchange and game.selected==1 and game.fog.data.get_width()==32 and game.crew.size()==10,"load The Last Ferry")
	check(is_equal_approx(game.angle,.72) and game.focus==Vector3(11,0,26),"legacy save keeps its view")
	game.checkpoint()
	game.handle("start")
	await check_opening("customs")
	game.title()
	game.handle("load")
	s = game.sim
	check(s.exchange and game.selected==0 and game.crew.size()==13 and game.save_path==path+".dat","return to exchange")
	check(is_equal_approx(game.angle,rotated) and game.zoom==17. and game.focus==Vector3(20,0,10),"return to the saved pan, rotation and zoom")
	for p in [Vector2i(0,0),Vector2i(0,95),Vector2i(95,0),Vector2i(95,95)]:
		view(game.point(p),12.)
		check(game.floor_at(game.project(game.point(p)))==p,"camera at corner")
	await contacts()
	var reference := {}
	for preset in 3:
		for fast in [false,true]:
			game.performance = preset
			game.quick = fast
			game.muted = fast
			game.apply_settings(false)
			game.begin()
			s.reset()
			s.people[0].pos = Vector2i(17,9)
			await sync()
			view(Vector3(18,0,9),12.)
			key(KEY_G)
			await process_frame
			var px:Vector2 = game.project(Vector3(16,0,9))
			game.update_mouse(px)
			var before:Dictionary = s.dump()
			click(px)
			check(game.confirm_cell==Vector2i(16,9) and s.dump()==before,"bystander warning before blast")
			if preset==0 and not fast: await picture("bystanderWarning")
			click(px)
			for frame in 180:
				if game.ready_for_orders(): break
				game.playback(.125 if fast else .055)
				game.age_messages(.055)
				if pictures and frame%6==0: await process_frame
			check(game.ready_for_orders() and s.rating().lost==1 and not s._has_prop(Vector2i(16,9)),"completed chain")
			if reference.is_empty(): reference = s.dump()
			check(reference==s.dump(),"settings never affect outcome")
	game.begin()
	s.units[0].pos = Vector2i(48,41)
	s.units[1].pos = Vector2i(47,40)
	view(Vector3(48,0,44),12.)
	await sync()
	game.sync_world(true)
	game.playback(.1)
	await picture("meeting")
	game.command("attack",Vector2i(45,44))
	finish_batch()
	await picture("burning")
	game.end_squad_turn()
	for i in 420:
		if game.ready_for_orders(): break
		game.playback(.11)
	check(s.round_no==2 and game.ready_for_orders() and s.groups[0].call>0,"caller visible after busy phase")
	game.checkpoint()
	var pending:Dictionary = s.dump()
	game.handle("load")
	check(s.dump()==pending and s.burning.size()==1,"restore before radio and blast")
	await picture("radioCall")
	await first_contact(false)
	await first_contact(true)
	await interrupted_guard()
	await hidden_movement()
	await impact_frame()
	await ferry_action()
	game.title()
	for suffix in [".dat","_ferry.dat"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
	game.sound.set_mute(true)
	await process_frame
	await process_frame
	done = true
	print("District controller checks: ",counts,", failures: ",failures)
	quit(int(failures>0))

# Validate the imported arrays that the fabric shader actually receives.
# A missing UV2 or a reset alpha channel otherwise silently changes the
# clothes when zooming out or switching between campaigns.
func check_wardrobe():
	var seen := {}
	for node in game.crew+game.bystanders:
		var actor = node.get_meta(&"character")
		var civilian:bool = node in game.bystanders
		check(actor.civilian==civilian,"civilian posture matches the roster")
		for mesh in actor.meshes:
			if seen.has(mesh): continue
			seen[mesh] = true
			var data:Array = mesh.surface_get_arrays(0)
			var name:String = mesh.resource_name
			var present := data[Mesh.ARRAY_TEX_UV2]!=null and data[Mesh.ARRAY_COLOR]!=null
			check(present,name+" has garment masks and rest depth")
			if not present: continue
			var masks:PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
			var colors:PackedColorArray = data[Mesh.ARRAY_COLOR]
			var positions:PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var maximum := Vector2.ZERO
			var error := 0.
			for i in positions.size():
				maximum = maximum.max(masks[i])
				# Vertex alpha is quantized to 8 bits on import.
				error = maxf(error,absf((colors[i].a-.5)*80.-positions[i].z*143.))
			check(error<.33,name+" wear anchored to rest pose within one alpha step")
			check(maximum.x>.5 and masks.has(Vector2.ZERO),name+" weathering excludes bare skin")
			if civilian: check(maximum.y==0.,name+" civilian fabric has no camouflage")
			if node in game.crew.slice(0,4): check(maximum.y>.5,name+" squad fatigues have field dye")

func check_opening(label:String):
	check_wardrobe()
	game.move_view(.1)
	game.hud.queue_redraw()
	await process_frame
	await process_frame
	var center := Vector2.ZERO
	var target:Vector2 = game.project(game.point(game.objective()))
	for id in 4:
		var body:Node3D = game.crew[id]
		var pos:Vector2 = game.project(body.position)
		center += pos/4.
		check(game.project(body.position-body.basis.z).y<pos.y,label+" squad faces upscreen")
	var icon:Rect2 = game.hud.zones.waypoint
	check(absf(target.x-center.x)<1. and target.y<center.y,label+" camera looks down the route")
	check(absf(icon.get_center().x-center.x)<1. and icon.end.y<game.hud.size.y*.25,label+" waypoint at top center")
	check(not game.hud.toast_bounds().intersects(icon),label+" briefing clears the objective")
	for key in game.hud.zones:
		if key.begins_with("badge"):
			check(not game.hud.zones[key].intersects(icon),label+" objective clears "+key)
	check(center.y>game.hud.size.y*.5 and center.y<game.hud.size.y*.75,label+" space ahead of squad")
	await picture(label+"Start")

func first_contact(fast:bool):
	game.begin()
	game.quick = fast
	s.reset()
	s.units[0].pos = Vector2i(7,7)
	s.units[4].pos = Vector2i(10,8)
	s.units[5].pos = Vector2i(13,9)
	s.units[6].pos = Vector2i(7,10)
	for guard in s.units.slice(4,7): guard.facing = Vector2i.DOWN
	if fast:
		s.units[0].ap = 1
		for i in [1,2,3]: s.units[i].ap = 0
	await sync()
	view(Vector3(11,0,7),14. if fast else 22.,PI*.75)
	var dest := Vector2i(12,7)
	game.ground.show_range(game)
	game.hover = dest
	game.chosen = "move"
	game.prediction = s.preview(0,"move",dest)
	game.preview_route()
	check(game.prediction.get("quiet",false) and not game.prediction.has("spotted"),"quiet preview")
	if not fast: await picture("quietPath")
	game.direct_route = true
	game.prediction = s.preview(0,"move",dest)
	game.preview_route()
	check(game.prediction.spotted==Vector2i(9,7),"first risky step")
	if not fast: await picture("directPath")
	var saved := [game.focus,game.goal,game.angle,game.turn_goal,game.zoom,game.zoom_goal]
	game.command("move",dest)
	game.playback(.15)
	check(game.shown_concealed,"exposure is hidden before the risky step")
	game.playback(.18)
	check(not game.shown_concealed and game.current.type=="move","warning appears as the mover reaches the risk")
	var moving := false
	var zoomed := false
	for frame in 150:
		var dt := .077 if fast else .035
		game.playback(dt)
		game.move_view(dt)
		if game.contact_view.is_empty(): break
		if game.current.get("type")!="contact": continue
		if not zoomed and game.zoom<saved[4]-.25:
			zoomed = true
			key(KEY_ESCAPE)
			check(game.screen=="pause" and not game.ready_for_orders(),"pause during response")
			key(KEY_ESCAPE)
		if game.elapsed>game.current.approach+.11 and not moving:
			check(is_zero_approx(game.focus.y),"fog and camera use the same ground focus")
			var runners := 0
			for run in game.current.runs:
				var at:Vector3 = game.crew[run.id].position
				if at!=game.point(run.path[0]) and at!=game.point(run.path.back()): runners += 1
			moving = runners>=2
			if moving and not fast: await picture("coverRun")
	check(zoomed and moving and game.contact_view.is_empty(),"smooth focus and simultaneous runners finish")
	check(saved==[game.focus,game.goal,game.angle,game.turn_goal,game.zoom,game.zoom_goal],"view restored exactly")
	for id in [4,5,6]:
		check(game.crew[id].position==game.point(s.units[id].pos),"guard finished on legal tile")
	if fast:
		check(s.team==1 and s.round_no==1,"normal enemy turn follows final action")
	else:
		check(game.ready_for_orders() and s.units[0].ap==1,"resume with remaining action")
		game.checkpoint()
		var state:Dictionary = s.dump()
		game.handle("load")
		check(s.dump()==state and game.contact_view.is_empty(),"reload after contact")

func interrupted_guard():
	for fast in [false,true]:
		for lethal in [false,true]:
			game.begin()
			s.reset(42)
			s.units[0].pos = Vector2i(3,1)
			s.units[1].pos = Vector2i(5,1)
			s.units[4].pos = Vector2i(14,1)
			s.units[4].facing = Vector2i.UP
			if lethal: s.units[4].hp = 2
			s._refresh()
			s.act(1,"overwatch",s.units[1].pos)
			s.end_turn()
			await sync()
			game.enqueue(s.act(4,"move",Vector2i(10,1)))
			var segments := 0
			var dt := .077 if fast else .035
			for frame in 160:
				if game.current.is_empty():
					if game.queue.is_empty(): break
					if game.queue[0].type=="move": segments += 1
				game.playback(dt)
				if game.current.get("type")=="attack":
					check(game.crew[4].position==game.point(game.current.cell),"no sliding during an interruption")
			check(segments==(1 if lethal else 2) and game.fallen.has(4)==lethal,"only survivors resume the order")
			check(game.crew[4].position==game.point(s.units[4].pos) and s.units[1].reactions==1,"one reserved shot at either speed")

func hidden_movement():
	game.begin()
	s.units[4].pos = Vector2i(12,7)
	await sync()
	var start:Vector2i = s.units[4].pos
	var end := start+Vector2i.ONE
	s.visible.erase(end)
	var run := {"id":4,"path":[start,end]}
	game.prepare_walk(run)
	game.animate_walk(run,.2,.04)
	check(game.crew[4].visible,"visible part of diagonal")
	game.animate_walk(run,.8,.04)
	check(not game.crew[4].visible,"no silhouette outside fog")
	s.visible.erase(start)
	var original:Vector3 = game.focus
	game.enqueue([{"id":-1,"type":"contact","text":"","cell":s.INVALID,"runs":[run]}])
	game.playback(.04)
	check(game.ready_for_orders() and game.focus==original and not game.crew[4].visible,"skip hidden crew camera")

func impact_frame():
	game.begin()
	game.quick = false
	s.reset(0)
	s.units[0].pos = Vector2i(4,1)
	s.units[4].pos = Vector2i(12,1)
	s.units[5].pos = Vector2i(13,1)
	for guard in s.units.slice(4,6): guard.facing = Vector2i.LEFT
	await sync()
	view(Vector3(10,0,1),12.)
	key(KEY_G)
	game.update_mouse(game.project(Vector3(12,0,1)))
	game.ground.show_range(game)
	await picture("fragPreview")
	game.command("grenade",Vector2i(12,1))
	game.playback(.56)
	check(game.shown_hp[4]==5 and game.shown_hp[5]==4 and game.messages.is_empty(),"no damage before impact")
	game.playback(.04)
	check(game.shown_hp[4]==1 and game.shown_hp[5]==2 and game.messages.size()==2,"both hits on the impact frame")
	check(game.queue.size()==1 and game.queue[0].type=="contact" and game.current.victims.size()==2,"one blast animation followed only by the crew response")
	game.ground.show_range(game)
	await picture("fragHits")
	finish_batch()
	check(game.ready_for_orders() and game.messages.size()==2,"no duplicate damage")

func ferry_action():
	game.begin()
	s.units[0].pos = s.exits[0]
	s.units[1].pos = s.exits[1]
	s.units[2].pos = s.exits[2]
	s.units[3].pos = Vector2i(76,7)
	s.carrier = 0
	s.case_cell = s.exits[0]
	s.taken = true
	for i in 3: s.units[i].ap = 0
	game.selected = 3
	await sync()
	view(Vector3(75,0,3),12.)
	await picture("oneMissing")
	check(not game.hud.zones.has("ferry") and s.boarding().missing==["Cem"],"missing teammate blocks command")
	game.command("move",Vector2i(76,1))
	finish_batch()
	check(game.ready_for_orders() and s.boarding().ready and s.units[3].ap==0,"final dash keeps turn open")
	for id in 4:
		game.handle("unit"+str(id))
		check(game.selected==id and s.boarding().ready,"any selected survivor")
	game.checkpoint()
	game.toast_time = 0
	game.hud.queue_redraw()
	await process_frame
	await process_frame
	await picture("takeFerry")
	check(game.hud.zones.has("ferry") and not game.hud.zones.has("interact"),"separate ferry button")
	game.handle("waypoint")
	game.handle("interact")
	check(s.outcome=="" and game.ready_for_orders(),"locating the ramp and individual interaction cannot depart")
	if game.hud.zones.has("ferry"):
		click(game.hud.zones.ferry.get_center())
		finish_batch()
		check(game.screen=="victory","board by button")
	game.handle("load")
	check(game.ready_for_orders() and s.boarding().ready and s.team==0,"load assembled at zero AP")
	key(KEY_SPACE)
	finish_batch()
	check(game.screen=="victory","board by keyboard")


func contacts():
	# Measure the actual skinned back against four different obstacle faces.
	for fixture in [[Vector2i(43,38),Vector2i.DOWN],[Vector2i(52,38),Vector2i.DOWN],
			[Vector2i(17,9),Vector2i.LEFT],[Vector2i(60,26),Vector2i.DOWN]]:
		var p:Vector2i = fixture[0]
		var n:Vector3 = game.point(fixture[1])
		var c:Vector2i = p+fixture[1]
		for id in 4:
			s.reset()
			s.units[id].pos = p
			s.carrier = id
			s.taken = true
			s.case_cell = p
			s._refresh(true)
			game.sync_world(true)
			game.playback(.2)
			var actor = game.crew[id].get_meta("character")
			var pack:Vector3 = actor.bones.global_transform*actor.bones.get_bone_global_pose(actor.indices.chest)*(Vector3(0,1,28.6)/143.)
			var obstacle = game.props.get(c,game.freight)
			var mesh = obstacle.get_child(0)
			var bounds:AABB = mesh.global_transform*mesh.get_aabb()
			var gap := (bounds.get_center()-pack).dot(n)-bounds.size.dot(n.abs())*.5
			check(absf(gap)<.065,"contact %s %d gap %.3f" % [c,id,gap])
			check(game.crew[id].position==game.point(p),"tile anchor stable")
			if id==2 and p.x==43:
				for k in 4:
					view(game.point(p),6.,PI/4+k*PI/2)
					game.update_mouse(Vector2(-2000,-2000))
					game.animate_cutaways(.2)
					if k in [0,3]: check(not game.fading_walls.is_empty(),"wall reveals Nora "+str(k))
					await picture("wall%d" % k)
