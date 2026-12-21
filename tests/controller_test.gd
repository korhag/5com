extends "res://tests/mission_test.gd"
## Exercise the actual rendering controller, animations, disk save, and AI.
## No real player checkpoint or settings are used.
var game
var done := false
var captures := false

func _initialize():
	_run.call_deferred()

func _run():
	captures = "--pictures" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	game = preload("res://main.tscn").instantiate()
	game.sim = game.Sim.new() # The Last Ferry regression fixtures
	game.save_path = "user://test_ferry_%d.dat" % Time.get_ticks_usec()
	root.add_child(game)
	game.set_process(false)
	game.qa = "res://screens"
	game.handle("start")
	game.sim.reset(42)
	game.sync_world()
	await process_frame
	game.handle("help")
	if game.screen!="help": return fail("guide")
	game.handle("back")
	game.handle("pause")
	if game.screen!="pause": return fail("pause")
	game.handle("resume")
	s = game.sim
	var ticks := 0
	var port_shown := false
	var market_shown := false
	while game.screen=="mission" and ticks<1800:
		ticks+=1
		if game.ready_for_orders():
			if s.carrier>=0 and not resumed:
				if captures: await photograph("customs",Vector3(10,0,10),19)
				var saved := var_to_bytes(s.dump())
				game.handle("checkpoint")
				game.handle("checkpoint")
				if not game.can_load: return fail("no checkpoint")
				game.handle("start")
				game.handle("load")
				if saved!=var_to_bytes(s.dump()): return fail("save mismatch")
				resumed = true
			if s.round_no==3 and captures and not market_shown:
				await photograph("market",Vector3(10,0,18),20)
				market_shown = true
			if s.carrier>=0 and s.units[s.carrier].pos.y<6 and captures and not port_shown:
				await photograph("extraction",Vector3(20,0,6),24)
				port_shown = true
			var cmd := _choose()
			if cmd.is_empty():
				game.handle("end")
			else:
				game.handle("unit"+str(cmd[0]))
				if cmd[2] not in s.explored: return fail("unexplored order "+str(cmd))
				if cmd[1]!="move" and cmd[2] not in s.visible: return fail("out of view "+str(cmd))
				game.command(cmd[1],cmd[2])
				if game.queue.is_empty(): return fail("no animation for "+str(cmd))
				orders+=1
		game.playback(.11)
		game.age_messages(.11)
		if ticks%25==0:
			game.move_view(.06)
			await process_frame
	if game.screen!="victory" or not resumed: return fail("no extraction")
	if captures: await photograph("victory",Vector3(21,0,6),22)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.handle("title")
	if game.screen!="title": return fail("title screen")
	print("Controller completed %d orders, including animation and checkpoint overwrite." % orders)
	done = true
	quit(0)

func photograph(filename:String,where:Vector3,span:float):
	game.goal = where
	game.focus = where
	game.zoom = span
	game.zoom_goal = span
	game.move_view(.1)
	game.hud.queue_redraw()
	await game.capture(filename)

func _process(_dt):
	if not done and Engine.get_process_frames()>220: fail("timed out")
	return false

func fail(message:String):
	printerr(message)
	quit(1)
