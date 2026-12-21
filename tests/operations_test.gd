extends "res://tests/orders_test.gd"

const L = preload("res://layout.gd")
const Generator = preload("res://generator.gd")

func run():
	pictures = "--pictures" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	game = preload("res://main.tscn").instantiate()
	game.save_path = "user://deployment_%d.dat"%Time.get_ticks_usec()
	game.settings_path = game.save_path+".cfg"
	root.add_child(game)
	game.set_process(false)
	game.qa = "res://screens"
	await process_frame
	var gen := Generator.new()
	for i in 3:
		var rules := Generator.DEFAULTS.duplicate()
		rules.size = [48,96,192][i]
		rules.setting = ["indoor","mixed","outdoor"][i]
		rules.mission = ["relay","clear","case"][i]
		var design := gen.generate(200+i,rules)
		var started := Time.get_ticks_msec()
		game.begin(false,false,design)
		s = game.sim
		check(s.layout==design and game.fog.data.get_width()==rules.size,"load the exact layout")
		game.move_view(.1)
		game.update_mouse(Vector2.ZERO)
		var middle := Vector2.ZERO
		for id in 4: middle += game.project(game.point(s.units[id].pos))*.25
		var target:Vector2 = game.project(game.point(game.objective()))
		check(absf(target.x-middle.x)<1. and target.y<middle.y,"opening objective faces up")
		await sync()
		print(rules.setting," deployment ",Time.get_ticks_msec()-started," ms")
		await picture("mission_"+rules.setting)
		if i==0:
			game.checkpoint()
			var before:Dictionary = s.dump()
			game.title()
			game.begin(true)
			s = game.sim
			check(s.dump()==before,"restore generated layout after title")
			view(game.point(s.units[4].pos),12.)
			s.units[0].pos = s.units[4].pos+Vector2i(0,2)
			await sync()
			game.hover = s.units[4].pos
			await picture("mission_guard")
		if i==2 and pictures:
			game.qa = ""
			started = Time.get_ticks_msec()
			for j in 60:
				game.goal.x += .04
				game._process(.016)
				await process_frame
			print("Large board pan • ",(Time.get_ticks_msec()-started)/60.," ms/frame")
	await check_cutaway()
	game.title()
	game.rules = Generator.DEFAULTS.merged({"size":48},true)
	game.handle("start")
	var fresh:Dictionary = game.sim.layout
	check(fresh.setting=="outdoor" and game.weather.visible,"automatic rotation starts outside")
	game.handle("pause")
	game.handle("restart")
	check(game.sim.layout==fresh and game.last_settings.size()==1,"restart keeps original city and rotation")
	game.handle("start")
	check(fresh.id!=game.sim.layout.id and Generator.signature(fresh)!=Generator.signature(game.sim.layout),"fresh deploy and play again")
	if game.sim.layout.setting!="indoor": check(game.deployment_rules().setting=="indoor","indoor after two cities")
	game.handle("deploy_indoor")
	game.handle("start")
	check(game.sim.layout.setting=="indoor" and not game.weather.visible,"indoor only with no weather")
	game.handle("deploy_any")
	check(game.deployment_rules().setting=="outdoor","return to street after indoor mission")
	game.handle("deploy_outdoor")
	game.handle("start")
	check(game.sim.layout.setting=="outdoor" and game.weather.visible,"city only with weather restored")
	game.sim.outcome = "victory"
	game.enqueue([])
	check(game.screen=="victory","empty final batch opens debrief")
	game.sound.set_mute(true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	await process_frame
	await process_frame
	done = true
	print("Operations • ",counts," checks • ",failures," failures")
	quit(int(failures>0))

func check_cutaway():
	var a := L.blank(48,4)
	a.setting = "outdoor"
	var room := L.item("room",Vector2i(10,12),"x",Vector2i(10,10))
	room.storeys = 2
	var hall := L.add(a,"objects",room)
	var base := Vector2i(18,20)
	var top := base+L.UP
	a.actors[0].p = base+Vector2i.LEFT
	game.begin(false,false,a)
	s = game.sim
	await sync()
	view(game.point(base),12.)
	check(game.nearest_action()==base and not game.upper_view,"context action beside stairs")
	game.handle("interact")
	game.playback(.16)
	game.move_view(.016)
	var lower:float = game.focus.y
	game.playback(.2)
	game.move_view(.016)
	check(0.<lower and lower<game.focus.y and game.focus.y<L.RISE,"continuous stair camera")
	finish_batch()
	view(game.point(top),12.)
	check(game.upper_view and game.port.upper_decks[hall].visible and not game.port.roofs[hall].visible,"expose upper floor")
	check(game.crew[0].visible and not game.crew[1].visible and game.fog.data.get_pixelv(base).r>.9,"separate team and fog by floor")
	check(game.floor_at(game.project(game.point(top)))==top and game.floor_at(game.project(game.point(s.units[1].pos)))==L.NONE,"pick only upper deck")
	game.select_unit(1,true)
	check(not game.upper_view and game.crew[1].visible and not game.crew[0].visible,"switch to ground unit")
	game.select_unit(0,true)
	game.checkpoint()
	game.title()
	game.handle("load")
	s = game.sim
	check(game.upper_view and s.units[0].pos==top and game.nearest_action()==top,"restore upstairs selection")
	game.handle("interact")
	finish_batch()
	check(s.units[0].pos==base and not game.upper_view and not game.port.upper_decks[hall].visible,"descend and restore ground view")
