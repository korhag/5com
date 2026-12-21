extends SceneTree
## Exercise the same UI hit areas used by the mouse.
var game
var failures := 0
var count := 0

func _initialize():
	check_inputs.call_deferred()

func check(condition:bool, label:String):
	count += 1
	if not condition:
		failures += 1
		printerr("FAIL: ",label)

func click(p:Vector2):
	var event := InputEventMouseButton.new()
	event.position = p
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	game._input(event)

func redraw():
	game.hud.queue_redraw()
	await process_frame
	await process_frame

func launch(settings_path:String):
	game = preload("res://main.tscn").instantiate()
	game.sim = game.Sim.new() # The Last Ferry regression fixtures
	game.settings_path = settings_path
	root.add_child(game)
	game.set_process(false)
	await redraw()

func check_inputs():
	var path := "user://input_%d.cfg" % Time.get_ticks_usec()
	await launch(path)
	check(not game.visible and game.hud.is_visible_in_tree(),"painted menu covers the 3D world")
	check(game.version==ProjectSettings.get_setting("application/config/version"),"menu uses the game version")
	check(game.find_children("*","HTTPRequest",true,false).is_empty(),"offline title screen")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	game._input(escape)
	check(game.screen=="title","Escape leaves the title screen open")
	click(game.hud.zones.settings.get_center())
	await redraw()
	check(game.hud.zones.has("mute") and game.hud.zones.has("music"),"separate sound and music controls")
	for group in ["effects","interface","ambient","music"]:
		var track:Rect2 = game.hud.volume_track(group)
		click(track.get_center())
		check(game.sound.levels[group]==50,"set "+group+" volume")
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = game.hud.volume_track("music").position
	game._input(drag)
	click(game.hud.zones.mute.get_center())
	check(game.sound.muted and game.sound.levels.music==0 and game.sound.levels.effects==50,"drag to zero and mute independently")
	var saved := ConfigFile.new()
	check(saved.load(game.settings_path)==OK and saved.get_value("mix","music")==0 and saved.get_value("mix","interface")==50,"saved volume mix")
	for state in [1,2,0]:
		click(game.hud.zones.radio.get_center())
		check(game.radio.mode==state and saved.load(game.settings_path)==OK and saved.get_value("audio","radio")==state,"radio setting persists")
	for option in ["radio","preset","speed","frames","fullscreen"]:
		click(game.hud.zones[option].get_center())
	check(game.fullscreen and saved.load(path)==OK and saved.get_value("view","fullscreen"),"menu saves fullscreen")
	game.free()
	await launch(path)
	check(game.fullscreen and game.performance==1 and game.quick and game.show_fps,"display and speed survive a restart")
	check(game.muted and game.sound.muted and game.radio.mode==1,"mute and radio survive a restart")
	check(game.sound.levels=={"music":0,"ambient":50,"effects":50,"interface":50},"all volume levels survive a restart")
	var f11 := InputEventKey.new()
	f11.keycode = KEY_F11
	f11.pressed = true
	game._input(f11)
	check(not game.fullscreen and saved.load(path)==OK and not saved.get_value("view","fullscreen"),"F11 saves windowed mode")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await redraw()
	click(game.hud.zones.start.get_center())
	check(game.screen=="mission","deploy")
	game.move_view(.1)
	await redraw()
	check(game.ground.board.is_visible_in_tree() and not game.reachable.is_empty(),"movement marks return after the title")
	check(game.ground.board.mesh.get_surface_count()==1,"movement boundaries batched")
	check(game.reachable.keys().all(func(tile):return tile in game.sim.explored),"no routes shown through unknown terrain")
	var initial_zoom:float = game.zoom
	game.zoom = 28
	game.camera_pose()
	for member in game.crew:
		var model = member.get_meta(&"character")
		check(model.bones.get_bone_count()==20 and model.body.mesh==model.meshes[1],"lightweight rig at a distance")
		check(model.meshes[1].surface_get_array_index_len(0)<model.meshes[0].surface_get_array_index_len(0),"lower triangle count")
	game.zoom = initial_zoom
	game.camera_pose()
	check(game.crew.all(func(member):return not member.get_meta(&"character").far),"full cast detail at mission zoom")
	check(game.fog.visible and game.fog.data.get_pixel(9,9).r==0,"customs is hidden")
	check(not game.crew[6].visible and not game.controls.visible,"no hidden markers")
	check(game.fog.data.get_pixel(11,26).r==1,"squad visible")
	var initial = game.sim.dump()
	click(game.hud.zones.waypoint.get_center())
	check(game.goal==game.point(game.sim.case_cell) and initial==game.sim.dump(),"waypoint doesn't spend actions")
	click(game.hud.zones.badge1.get_center())
	check(game.selected==1,"ally health bar")
	game.update_mouse(game.hud.zones.badge4.get_center())
	check(game.chosen=="attack" and game.hover==game.sim.units[4].pos,"enemy health bar")
	game.handle("unit0")
	game.set_mode("attack")
	var corner := Vector2i(10,24)
	game.update_mouse(game.project(game.point(corner)+Vector3.UP*.49))
	check(game.hover==corner and game.chosen=="attack","pick top of object")
	var tile := Vector2i(11,25)
	for i in 4:
		game.angle = PI/4+i*PI/2
		game.camera_pose()
		check(game.tile_at(game.project(game.point(tile)))==tile,"ground picking at angle "+str(i))
	game.angle = PI/4
	game.camera_pose()
	game.handle("unit0")
	# Refresh the clickable badges after changing the camera by hand.
	await redraw()
	click(game.project(game.point(tile)))
	check(game.sim.units[0].pos==tile,"click-to-move")
	print("Input checks: %d, failures: %d" % [count,failures])
	quit(1 if failures else 0)

func _process(_dt):
	if Engine.get_process_frames()>90: quit(1)
	return false
