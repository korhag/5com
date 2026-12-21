extends "res://tests/orders_test.gd"
const L = preload("res://layout.gd")
const Workshop = preload("res://workshop.gd")
const Gen = preload("res://generator.gd")

func tap(where:Vector2,pressed:bool):
	var e := InputEventMouseButton.new()
	e.position = where
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	game._input(e)

func run():
	pictures = "--pictures" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless"
	var work := Workshop.new()
	work.folder = "user://workshop_tests/"+str(Time.get_ticks_usec())+"/"
	var classic = game_sim()
	var issue := work.dockside(classic)
	check(issue=="","convert classic Dockside • "+issue)
	if issue=="":
		var copy = work.preview_battle()
		check(copy!=null and copy.units.size()==13 and copy.props.size()==classic.props.size()-1 and copy._solid(Vector2i(24,10)),"rebuild Dockside • "+work.error)
	var a := L.blank(48,112)
	var hall := L.add(a,"objects",L.item("room",Vector2i(19,19),"x",Vector2i(11,10)))
	var car := L.add(a,"objects",L.item("car",Vector2i(17,34)))
	var kit := L.add(a,"objects",L.item("aid",Vector2i(36,7)))
	a.crane = Vector2i(28,36)
	for x in 48: a.terrain[Vector2i(x,11)] = "road"
	work.reset(a)
	work.place("lamp",Vector2i(13,11),Vector2i(13,11))
	check(work.suggestion!=L.NONE and work.pending.is_empty(),"invalid lamp gives nearest free curb")
	work.place("lamp",work.suggestion,work.suggestion)
	work.place("crew",Vector2i(22,23),Vector2i(22,23))
	var first:int = work.group
	var lookout:int = work.selected
	work.place("waypoint",Vector2i(21,22),Vector2i(21,22))
	work.place("crew",Vector2i(36,22),Vector2i(36,22))
	var second:int = work.group
	work.relationship(first,true)
	check(work.a.crews[second].radio==first,"set channel")
	work.relationship(first,false)
	check(first in work.a.crews[second].rivals and work.a.crews[second].radio==-1,"rivals no longer share radio")
	work.relationship(first,true)
	work.place("select",Vector2i(19,19),Vector2i(21,19))
	check(work.a.targets[0]==Vector2i(26,24) and work.a.actors[lookout].route[0]==Vector2i(23,22),"room carries case and waypoints")
	work.undo()
	check(work.a.objects[hall].p==Vector2i(19,19),"undo room")
	work.undo(true)
	check(work.a.objects[hall].p==Vector2i(21,19),"redo room")
	check(L.validate(work.a)=="","layout valid "+L.validate(work.a))
	if failures: quit(1); return
	var old = game_sim()
	old.install(work.a,103)
	old.units[0].pos = Vector2i(10,40)
	old.units[0].ap = 1
	old.units[0].hp = 3
	old.units[1].hp = 0
	old.units[1].ap = 0
	old.units[2].grenades = 0
	old.groups[0].responded = true
	old.carrier = 0
	old.taken = true
	old.case_cell = old.units[0].pos
	old.supplies[work.a.objects[kit].p] = 0
	old.groups[1].call = 2
	old.groups[1].report = Vector2i(7,9)
	old._damage_prop(0,Vector2i(17,34),1,[])
	old.container_cells = old._bay(old.bay_b)
	old._refresh(true)
	var snap:Dictionary = old.dump()
	work.reset(work.a,old)
	work.place("select",Vector2i(17,34),Vector2i(17,31))
	work.place("select",Vector2i(10,40),Vector2i(11,40))
	work.place("crane",Vector2i(27,35),Vector2i(27,35))
	work.starting = true
	work.place("select",Vector2i(5,41),Vector2i(4,43))
	work.place("crate",Vector2i(9,9),Vector2i(9,9))
	work.undo()
	check(work.pending.size()==4,"undo discards uncommitted correction")
	var next = work.preview_battle()
	check(next!=null and old.dump()==snap,"preview isolated "+work.error)
	if not next: quit(1); return
	check(next._rng.state==old._rng.state and next.units[1].hp==0 and next.units[0].hp==3 and next.units[0].ap==1 and next.units[2].grenades==0,"state and rolls")
	check(next.groups[0].responded and next.groups[1].call==2 and next.groups[1].report==Vector2i(7,9),"response and radio")
	check(next.carrier==0 and next.case_cell==Vector2i(11,40) and next.supplies[Vector2i(36,7)]==0,"case and kits")
	check(next.burning[Vector2i(17,31)].due==2 and next.props[Vector2i(18,31)].hp==1,"move burning vehicle")
	check(next.container_cells==next._bay(next.bay_b),"moved crane carries second bay")
	check(next.restore(next.dump()),"live checkpoint validated")
	check(work.save() and work.pending.is_empty(),"save edited map")
	var path:String = work.folder+work.a.id+".map"
	var saved = Workshop.read_file(path)
	check(saved.objects[car].p==Vector2i(17,31) and saved.actors[0].p==Vector2i(4,43),"starts only")
	var replay = game_sim()
	replay.install(saved,103)
	check(replay.burning.is_empty() and replay.units[0].hp==8 and replay.units[1].hp==9 and not replay.groups[0].responded,"fresh replay")
	work.place("exit",Vector2i(39,3),Vector2i(39,3))
	check(work.save() and Workshop.read_file(path).revision==2 and Workshop.read_file(path).exit==Vector2i(39,3),"overwrite selected map only")
	saved = Workshop.read_file(path)
	check(next.restore(next.dump()) and next.layout.exit!=saved.exit,"stored battle independent of newer layout")
	var log_text := FileAccess.get_file_as_string(work.folder+"edits.jsonl")
	check("nearby" in log_text and "crate" not in log_text and "revision" in log_text,"committed history only")
	work.place("road",Vector2i(17,31),Vector2i(18,31))
	check(not work.save() and Workshop.read_file(path)==saved and work.save(true),"draft preserves valid map")
	work.undo()
	work.remove_crew(first)
	check(work.a.crews[second].radio==-1 and work.a.actors.size()==7,"remove members and links")
	work.a.mission = "clear"
	work.remove_crew(second)
	check(not work.preview_battle(),"cannot delete final crew")
	var malformed := snap.duplicate(true)
	malformed.layout.erase("objects")
	check(not old.restore(malformed) and old.dump()==snap,"invalid snapshot atomic")
	game = preload("res://main.tscn").instantiate()
	game.save_path = work.folder+"play.dat"
	game.settings_path = work.folder+"settings.cfg"
	root.add_child(game)
	game.set_process(false)
	game.qa = "res://screens"
	await process_frame
	key(KEY_F2)
	await process_frame
	var ed = game.editor
	ed.session.folder = work.folder
	await floor_tools(ed)
	ed.switch_map(Gen.new().generate(201,Gen.DEFAULTS.merged({"size":48,"setting":"mixed"},true)))
	ed.zoom_at(ed.viewport.get_center(),1.45)
	await process_frame
	await picture("workshop")
	ed.action("tab/Rules")
	var stored:Dictionary = ed.rule_set.duplicate()
	ed.action("store")
	ed.action("rule/size")
	ed.action("recall")
	check(ed.rule_set==stored and stored==ed.session.a.settings,"save and restore preset")
	var held:Dictionary = ed.session.a.duplicate(true)
	ed.action("preview")
	check(ed.session.a==held,"seed preview exactly reproduces the map")
	check(game.screen=="editor" and game.sim.layout.is_empty(),"preview stays separate")
	await process_frame
	await picture("workshop_rules")
	ed.action("close")
	game.begin(false,false,saved)
	s = game.sim
	s.units[0].hp = 6
	var focus:Vector3 = game.focus
	key(KEY_F2)
	ed = game.editor
	ed.session.folder = work.folder
	await process_frame
	var btn:Vector2 = ed.zones["tool/crate"].get_center()
	tap(btn,true)
	tap(btn,false)
	var at:Vector2 = ed.loc(Vector2i(9,39))
	tap(at,true)
	tap(at,false)
	check(ed.session.board.props.has(Vector2i(9,39)) and not s.props.has(Vector2i(9,39)),"map click updates preview only")
	await process_frame
	await picture("workshop_live")
	key(KEY_F2)
	check(game.screen=="mission" and game.sim.units[0].hp==6 and game.focus==focus and Vector2i(9,39) in game.sim.props,"F2 resume keeps health and camera")
	key(KEY_F2)
	ed = game.editor
	ed.session.folder = work.folder
	ed.session.place("select",Vector2i(4,43),Vector2i(35,22))
	ed.action("play")
	check(game.screen=="editor" and ed.confirm!="","new sightline warning")
	ed.action("proceed")
	check(game.screen=="mission" and not game.sim.concealed and game.sim.groups[1].responded,"one actual contact on resume")
	game.sound.set_mute(true)
	await process_frame
	await process_frame
	done = true
	print("Workshop • ",counts," checks • ",failures," failures")
	quit(int(failures>0))

func game_sim():
	return preload("res://exchange.gd").new()

func floor_tools(ed):
	var plan := L.blank(48,606)
	var p := Vector2i(10,12)
	var room := L.add(plan,"objects",L.item("room",p,"x",Vector2i(10,10)))
	var group := L.add(plan,"crews",{"label":"Depot","radio":-1,"rivals":[]})
	var guard := L.add(plan,"actors",L.actor("Gunman",p+Vector2i(3,3),group))
	ed.switch_map(plan)
	var work = ed.session
	work.select_at(p)
	ed.action("storeys")
	await process_frame
	check(work.a.objects[room].storeys==2 and work.board.stairs.size()==4,"workshop adds a usable second floor")
	work.select_at(p+Vector2i(3,3))
	ed.action("guard_floor")
	work.place("waypoint",p+Vector2i(3,4),p+Vector2i(3,4))
	check(work.a.actors[guard].p==p+L.UP+Vector2i(3,3) and L.upstairs(work.a.actors[guard].route[0]),"upper guard and patrol")
	work.select_at(p)
	ed.action("storeys")
	check(work.a.objects[room].storeys==2 and ed.warning!="","keep occupied storey")
	work.place("select",p,p+Vector2i.RIGHT)
	var moved := p+Vector2i(4,3)
	check(work.a.actors[guard].p==moved+L.UP and work.select_at(moved) and work.selected==guard,"select upstairs guard after building move")
	var battle = work.preview_battle()
	check(battle!=null,"deploy two-floor design "+work.error)
	if not battle: return
	battle.units[0].pos = moved+Vector2i.DOWN+L.UP
	battle._refresh(true)
	work.reset(work.a,battle)
	work.place("select",p+Vector2i.RIGHT,p+Vector2i(10,0))
	var preview = work.preview_battle()
	check(preview!=null and preview.units[0].pos==moved+Vector2i(9,1)+L.UP and preview.restore(preview.dump()),"live upstairs occupants and saved fog move safely "+work.error)
