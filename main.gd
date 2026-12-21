extends Node3D
## The controller translates clicks into tile commands. Only the simulation
## decides the outcome. Playback can be accelerated without changing the rules.
const Sim = preload("res://sim.gd")
const Harbor = preload("res://harbor.gd")
const Pieces = preload("res://pieces.gd")
const HUD = preload("res://hud.gd")
const Sound = preload("res://sound.gd")
const Ground = preload("res://ground.gd")
const Benchmark = preload("res://benchmark.gd")
const Weather = preload("res://weather.gd")
const Mist = preload("res://fog.gd")
var version: String = ProjectSettings.get_setting("application/config/version")
const Exchange = preload("res://exchange.gd")
var legacy_path := "user://ferry.dat"
var save_path := "user://exchange.dat"
var current_path := ""
const Generator = preload("res://generator.gd")
const Layout = preload("res://layout.gd")
var upper_view := false
var rules := Generator.DEFAULTS.duplicate()
var recent := []
# A title choice lasts for the session. Never overwrite a saved F2 preset.
var deployment_setting := ""
var last_settings := []
var fixed_map := false
var editor
const Editor = preload("res://editor.gd")

var legacy_available := false
var bystanders := []
var cabinets := {}
var table:Node3D
var settings_path := "user://settings.cfg"
const INVALID = Vector2i(-1,-1)
const CLOSE_ZOOM = 5.5
const INITIAL_HEADING = [-.36,.17,.71,-.72]
const SPECIAL = {"Scout":"Sprint", "Rifleman":"Overwatch", "Medic":"Heal", "Engineer":"Dismantle"}

var sim = Exchange.new()
var kit = Pieces.new()
var port = Harbor.new()
var hud = HUD.new()
var radio = preload("res://radio.gd").new()
var sound = Sound.new()
var ground = Ground.new()
var bench = Benchmark.new()
var weather = Weather.new()
var fog = Mist.new()
var battle_env := Environment.new()
var camera := Camera3D.new()
var sun := DirectionalLight3D.new()
var crew: Array[Node3D] = []
var shown_hp := {}
var shown_concealed := true
var shown_groups := []
var fallen := {}
var props := {}
var prop_hp := {}
var fading_walls := {}
var obscuring_walls := {}
var luggage: Node3D
var controls: Node3D
var freight: Node3D
var gantry: Node3D
var focus := Vector3(15,0,12)
var goal := focus
var angle := PI * 0.25
var turn_goal := angle
var zoom := 24.0
var zoom_goal := zoom
var distant := false
var clock := 0.0
var screen := "title"
var previous := "title"
var mode := "move"
var selected := 0
var hover := INVALID
var button := ""
var chosen := ""
var prediction := {}
var forecast := {}
var confirm_cell := INVALID
var floor_hover := INVALID
var reachable := {}
var route := []
var direct_route := false
var log_lines := []
var messages := []
var waves := []
var queue := []
var current := {}
var contact_view := {}
var duration := 0.0
var elapsed := 0.0
var ai_delay := 0.0
var dragging := false
var performance := 0
var fullscreen := false
var maximized := false
var windowed_size := Vector2i.ZERO
var muted := false
var volume_drag := ""
var quick := false
var show_fps := false
var can_load := false
var toast := ""
var toast_time := 0.0
var cutaway := false
var roof_override := false
var last_hover := INVALID
var last_button := ""
var qa := ""
var qa_frame := 0
var auto_quit := false
var save_version := 1
const PROP_HEIGHTS = {"wall":1.62, "window":1.62, "crate":.72, "car":.89, "fence":.82, "stall":1.30,"drum":.79}

func _ready():
	DisplayServer.window_set_min_size(Vector2i(960,540))
	rules = Editor.Session.new().read_rules()
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	fullscreen = cfg.get_value("view","fullscreen",get_window().mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN])
	maximized = cfg.get_value("view","maximized",get_window().mode==Window.MODE_MAXIMIZED)
	var saved_size = cfg.get_value("view","window_size",Vector2i.ZERO)
	if saved_size is Vector2i: windowed_size = saved_size
	performance = clampi(int(cfg.get_value("view","preset",0)),0,2)
	radio.mode = clampi(int(cfg.get_value("audio","radio",0)),0,2)
	muted = cfg.get_value("audio","mute",false)
	if not cfg.get_value("audio","music",true): sound.levels.music = 0
	for group in sound.levels:
		sound.set_level(group,int(cfg.get_value("mix",group,sound.levels[group])))
	quick = cfg.get_value("play","quick",false)
	show_fps = cfg.get_value("view","fps",false)
	if get_tree().current_scene==self and DisplayServer.get_name()!="headless":
		restore_window()
		get_window().close_requested.connect(save_settings)
	can_load = FileAccess.file_exists(save_path)
	init_view()
	if sim.exchange: current_path = save_path
	_setup_mission()
	add_child(ground)
	add_child(sound)
	sound.set_mute(muted)
	var fog_layer := CanvasLayer.new()
	add_child(fog_layer)
	fog_layer.add_child(fog)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	layer.add_child(hud)
	hud.game = self
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(apply_settings.bind(false))
	apply_settings(false)
	title()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			qa = arg.trim_prefix("--capture=")
		if arg.begins_with("--benchmark"):
			auto_quit = true
			start_benchmark(float(arg.get_slice("=",1)) if "=" in arg else 600.0)
		if arg=="--mission":
			begin()
	if "--fallback" in OS.get_cmdline_user_args():
		notify("Local update unavailable. Running the last working build (v%s)." % version)
	print("Breakwater v",version," | ", RenderingServer.get_video_adapter_name()," | ",DisplayServer.window_get_size(), " | preset ",performance)

func _setup_mission():
	add_child(port)
	port.build(sim.exchange,sim)
	sound.hall = Rect2i(43,40,11,10) if sim.exchange else Rect2i(6,7,7,6)
	sound.interiors = {}
	weather.visible = true
	if sim.exchange and not sim.layout.is_empty():
		weather.visible = sim.layout.setting!="indoor"
		sound.hall = Rect2i(0,0,sim.extent,sim.extent) if sim.layout.setting=="indoor" else Rect2i()
		sound.interiors = sim.board.covered
	for u in sim.units:
		var role:String = u.role
		if sim.exchange and sim.layout.is_empty() and u.id in [7,8,9]: role = "Broker" if u.id==7 else "Buyer"
		var actor:Node3D = kit.soldier(role,u.team)
		crew.append(actor)
		add_child(actor)
	luggage = piece("case",sim.case_cell)
	controls = piece("crane",sim.crane_cell)
	freight = piece("container",sim.container_cells[0] if not sim.container_cells.is_empty() else INVALID)
	gantry = piece("gantry",Vector2i(sim.bay_a+3,sim.bay_z))
	gantry.visible = sim.crane_cell!=INVALID
	gantry.position += Vector3(.5,0,.5)
	if sim.exchange:
		table = piece("table",sim.targets[0])
		for p in sim.aid: cabinets[p] = piece("aid",p,"z")
		for i in sim.people.size():
			var person:Node3D = kit.soldier("Porter" if i%2 else "Shopper",1)
			add_child(person)
			bystanders.append(person)

func _switch_mission(battle,path:String):
	clear_cutaways()
	for node in crew+bystanders+props.values()+cabinets.values()+[table,port,luggage,controls,freight,gantry]:
		if is_instance_valid(node):
			node.hide()
			node.queue_free()
	crew.clear()
	bystanders.clear()
	cabinets.clear()
	table = null
	props.clear()
	prop_hp.clear()
	shown_hp.clear()
	sim = battle
	save_path = path
	port = Harbor.new()
	_setup_mission()
	port.set_quality(performance)
	can_load = FileAccess.file_exists(path)

func init_view():
	var env := battle_env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("142537")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("658cd2")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	add_child(weather)
	weather.configure(env)
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = .1
	camera.far = 160
	add_child(camera)
	camera.current = true
	add_child(sun)
	weather.key = sun
	weather.illuminate()
	sun.directional_shadow_max_distance = 98.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	camera_pose()

func apply_settings(save := true):
	var vp := get_viewport()
	var pixels := maxf(1.0,DisplayServer.window_get_size().y)
	vp.scaling_3d_scale = minf(1.0,[720.0,900.0,1080.0][performance]/pixels)
	vp.msaa_3d = Viewport.MSAA_2X if performance==2 else Viewport.MSAA_DISABLED
	port.set_quality(performance)
	sun.shadow_enabled = performance>0
	weather.illuminate()
	RenderingServer.directional_shadow_atlas_set_size([1024,1024,2048][performance],true)
	sound.set_mute(muted)
	if save: save_settings()

func remember_window():
	if DisplayServer.get_name()=="headless": return
	var win := get_window()
	# Never replace the windowed dimensions with the screen size or a minimized window.
	if win.mode==Window.MODE_WINDOWED:
		windowed_size = win.size
		maximized = false
	elif win.mode==Window.MODE_MAXIMIZED:
		maximized = true

func restore_window():
	if DisplayServer.get_name()=="headless": return
	var win := get_window()
	if win.mode==Window.MODE_WINDOWED and windowed_size.x>0 and windowed_size.y>0:
		var available := DisplayServer.screen_get_usable_rect(win.current_screen).size
		if available.x>0 and available.y>0:
			win.size = windowed_size.min(available)
			win.move_to_center()
	if fullscreen:
		win.mode = Window.MODE_FULLSCREEN
	elif maximized:
		win.mode = Window.MODE_MAXIMIZED
	else:
		win.mode = Window.MODE_WINDOWED

func save_settings():
	remember_window()
	var cfg := ConfigFile.new()
	cfg.set_value("view","preset",performance)
	cfg.set_value("view","fps",show_fps)
	cfg.set_value("view","fullscreen",fullscreen)
	cfg.set_value("view","maximized",maximized)
	cfg.set_value("view","window_size",windowed_size)
	cfg.set_value("play","quick",quick)
	cfg.set_value("audio","mute",muted)
	cfg.set_value("audio","radio",radio.mode)
	for group in sound.levels: cfg.set_value("mix",group,sound.levels[group])
	if cfg.save(settings_path)!=OK:
		push_warning("Could not save settings to "+settings_path)
		notify("Couldn't save settings.")

func adjust_volume(x:float):
	var track:Rect2 = hud.volume_track(volume_drag)
	sound.set_level(volume_drag,roundi((x-track.position.x)*100./track.size.x))
	hud.queue_redraw()

func on_floor(c:Vector2i) -> bool:
	return Layout.upstairs(c)==upper_view

func point(c: Vector2i) -> Vector3:
	if Layout.upstairs(c): return Vector3(c.x-Layout.UP.x,Layout.RISE,c.y)
	return Vector3(c.x,0,c.y)

func change_view(up:bool):
	upper_view = up
	focus.y = Layout.RISE if up else 0.
	goal.y = focus.y
	hover = INVALID
	floor_hover = INVALID
	ground.clear_fx()
	clear_cutaways()
	camera_pose()

func project(v: Vector3) -> Vector2:
	return camera.unproject_position(v)

func piece(kind: String, c: Vector2i, axis := "x", hp := 1, max_hp := 1) -> Node3D:
	var prop: Node3D = kit.prop(kind,axis,hp,max_hp,c)
	add_child(prop)
	prop.position = point(c)
	return prop

func sync_props():
	var show_all:bool = screen=="benchmark"
	for c in sim.props:
		var p: Dictionary = sim.props[c]
		if p.get("trailing",false): continue
		var health:int = p.hp if show_all else sim.observed_hp.get(c,-1)
		if health<0 or not on_floor(c):
			if c in props: props[c].hide()
			continue
		show_prop(c,health)

func show_prop(c:Vector2i,health:int):
	if prop_hp.get(c,-1)!=health:
		var p:Dictionary = sim.props[c]
		if c in props: props[c].queue_free()
		props[c] = piece(p.kind,c,p.axis,health,p.max_hp)
		prop_hp[c] = health
	props[c].show()

func cover_stance(u:Dictionary,body:Node3D,snap:bool):
	if sim.exchange and u.team==1:
		if sim.groups[sim.patrol(u.id)].level!=sim.ALERT:
			kit.set_cover(body,0,point(u.facing),1.,snap)
			return
	var nearest := INF
	var threat := Vector2.ZERO
	for other in sim.units:
		if not on_floor(other.pos) or not sim.hostile(u,other) or other.hp<=0 or other.pos not in sim.visible: continue
		var distance:float = u.pos.distance_squared_to(other.pos)
		if distance<nearest:
			threat = Vector2(other.pos-u.pos).normalized()
			nearest = distance
	var normal := Vector2i.ZERO
	var level := 0
	var best := 0.
	for i in 4:
		var dir:Vector2i = sim.DIRECTIONS[i]
		var cell:Vector2i = u.pos+dir
		if cell not in sim.visible and screen!="benchmark": continue
		var shield:int = sim._protection(cell)
		var score := shield+Vector2(dir).dot(threat)*.45
		if shield>0 and score>best:
			normal = dir
			level = shield
			best = score
	var tangent := Vector2i(normal.y,-normal.x)
	var side := 1. if Vector2(tangent).dot(threat)>=0. else -1.
	if level==2:
		var edge:Vector2i = u.pos+normal+tangent*int(side)
		if edge in sim.visible and sim._protection(edge)==2: side *= -1.
	var contact := Vector3.ZERO
	if level==2:
		var cell:Vector2i = u.pos+normal
		if cell in sim.structures:
			kit.set_cover(body,level,point(normal),side,snap,point(normal)*.5)
			return
		var face := freight
		if cell in sim.props:
			var obstacle:Dictionary = sim.props[cell]
			face = props[obstacle.other if obstacle.get("trailing",false) else cell]
		var mesh := face.get_child(0) as MeshInstance3D
		var bounds := mesh.global_transform*mesh.get_aabb()
		var n := point(normal)
		# Use the near face, including the short edge of a double-length car.
		var gap := (bounds.get_center()-body.position).dot(n)-bounds.size.dot(n.abs())*.5
		contact = n*clampf(gap,.38,.9)
	if level==0 and sim.exchange and u.team==1: normal = u.facing
	kit.set_cover(body,level,point(normal),side,snap,contact)

func sync_world(snap:=false):
	if selected in range(4) and not on_floor(sim.units[selected].pos):
		change_view(not upper_view)
	sync_props()
	fog.discover(sim,upper_view)
	fallen.clear()
	var show_all:bool = screen=="benchmark"
	if sim.exchange:
		shown_concealed = sim.concealed
		shown_groups = sim.groups.duplicate(true)
	sync_fixtures(show_all)
	for u in sim.units:
		var body := crew[u.id]
		shown_hp[u.id] = u.hp
		if u.hp<=0: fallen[u.id] = true
		body.position = point(u.pos)
		body.visible = on_floor(u.pos) and (u.team==0 or u.pos in sim.visible or show_all)
		if body.visible and u.hp>0: cover_stance(u,body,snap)
	update_roof()
	refresh_commands()

func sync_fixtures(show_all:bool):
	luggage.position = point(sim.case_cell)
	if sim.exchange:
		table.visible = not upper_view and sim.mission=="case" and (show_all or sim.targets[0] in sim.explored) and sim.unit_at(sim.targets[0])<0
		if not sim.taken and table.visible: luggage.position.y += .53
		for p in cabinets:
			cabinets[p].visible = on_floor(p) and (show_all or p in sim.explored)
			cabinets[p].position.y = point(p).y+(-.72 if prop_hp.get(p,2)==0 else 0.)
		for i in bystanders.size():
			var c:Dictionary = sim.people[i]
			var person:Node3D = bystanders[i]
			person.position = point(c.pos)
			person.visible = on_floor(c.pos) and (show_all or c.pos in sim.visible) and sim.unit_at(c.pos)<0
			if not person.visible: continue
			kit.set_cover(person,1 if c.hiding else 0,Vector3.ZERO,1.,true)
			kit.pose(person,"down" if c.hp<=0 else "idle",1. if c.hp<=0 else clock+i)
	luggage.visible = on_floor(sim.case_cell) and (not sim.exchange or sim.mission=="case") and sim.carrier==-1 and (show_all or sim.case_cell in sim.explored)
	controls.visible = not upper_view and sim.crane_cell!=INVALID and (show_all or sim.crane_cell in sim.explored)
	freight.visible = not upper_view and not sim.container_cells.is_empty() and (show_all or sim.container_cells.any(func(c):return c in sim.explored))
	if freight.visible:
		freight.position = point(sim.container_cells[0])+Vector3(1.5,0,.5)
		kit.lift(freight)

func update_roof():
	if not port.roofs.is_empty():
		var open := {}
		for p in sim.visible:
			if upper_view:
				if p in sim.upper: open[sim.upper[p]] = true
			elif p in sim.board.rooms and p not in sim.board.claimed:
				open[sim.board.rooms[p]] = true
		for id in port.roofs:
			port.roofs[id].visible = not roof_override and id not in open and sim.board.rooms.get(floor_hover)!=id
		for id in port.upper_decks:
			port.upper_decks[id].visible = upper_view and id in open
		return
	var want := roof_override
	if screen in ["mission","pause","victory","defeat","help"] or previous=="pause" and screen=="settings":
		want = want or Rect2i(5,6,9,8).has_point(floor_hover) or Rect2i(5,6,9,8).has_point(hover)
		for u in sim.units:
			if u.hp>0 and Rect2i(4,5,11,10).has_point(u.pos) and (u.team==0 or u.pos in sim.visible):
				want = true
	if want!=cutaway:
		cutaway = want
		port.set_roof(not want)

func title():
	upper_view = false
	Engine.max_fps = 60
	screen = "title"
	previous = "title"
	if not current_path.is_empty() and (not sim.exchange or not sim.layout.is_empty()): _switch_mission(Exchange.new(),current_path)
	legacy_available = sim.exchange and FileAccess.file_exists(legacy_path)
	can_load = FileAccess.file_exists(save_path)
	sim.reset()
	reset_playback()
	focus = Vector3(14,0,12)
	zoom = 24
	angle = PI*.25
	turn_goal = angle
	zoom_goal = zoom
	goal = focus
	roof_override = false
	hover = INVALID
	# The full-screen painting replaces the hidden 3D tableau.
	hide()
	fog.hide()

func frame_deployment():
	var center := Vector3.ZERO
	var count := 0
	for u in sim.units:
		if u.team!=0 or u.hp<=0: continue
		center += point(u.pos)
		count += 1
	center /= maxi(1,count)
	# Camera +Z points down the screen. Look a few tiles ahead of the
	# squad so the opening route has space above the soldiers.
	var forward := point(objective())-center
	angle = atan2(-forward.x,-forward.z) if not forward.is_zero_approx() else PI*.25
	focus = center+forward.normalized()*minf(3.,forward.length()*.5)

func deployment_rules() -> Dictionary:
	var next := rules.duplicate()
	if deployment_setting!="": next.setting = deployment_setting
	if next.setting=="any":
		# Start on a street. Keep indoor operations in rotation without
		# repeatedly deploying inside or going a whole run without one.
		if last_settings.is_empty() or last_settings[0]=="indoor":
			next.setting = "outdoor"
		elif last_settings.size()>=2 and not last_settings.has("indoor"):
			next.setting = "indoor"
	return next

func begin(loading := false,legacy := false,design:Dictionary={}):
	if loading:
		var f := FileAccess.open(legacy_path if legacy else save_path,FileAccess.READ)
		var data = f.get_var(false) if f else null
		if not valid_checkpoint(data):
			notify("The checkpoint could not be opened.")
			return
		var battle = Sim.new() if legacy else (sim if fixed_map or not sim.exchange and current_path.is_empty() else Exchange.new())
		if not battle.restore(data.battle):
			notify("This checkpoint is incompatible.")
			return
		if battle!=sim: _switch_mission(battle,legacy_path if legacy else current_path)
		radio.start(sim,data.get("radio"),true)
		selected = data.selected
		angle = data.angle
		zoom = data.zoom
		focus = data.focus
	else:
		if not current_path.is_empty() and not fixed_map:
			if design.is_empty():
				design = Generator.new().generate(randi(),deployment_rules(),recent)
				last_settings.push_front(design.setting)
				last_settings.resize(mini(last_settings.size(),2))
				recent.push_front(Generator.signature(design))
				recent.resize(mini(recent.size(),4))
			elif Exchange.Layout.validate(design)!="":
				notify("Check the layout before deploying.")
				return
			var next := Exchange.new()
			next.install(design,randi())
			_switch_mission(next,current_path)
		else: sim.reset(randi())
		radio.start(sim)
		selected = 0
		zoom = 14.0
		frame_deployment()
	goal = focus
	turn_goal = angle
	zoom_goal = zoom
	roof_override = false
	reset_playback(0. if loading else angle)
	show()
	screen = "mission"
	previous = "pause"
	sync_world(true)
	camera_pose()
	if loading: settle_orders()
	sound.cue("start")
	if not loading: notify(sim.briefing() if sim.exchange else "Recover the case at Customs. Click the objective to locate it.")

func valid_checkpoint(data) -> bool:
	return data is Dictionary and data.get("version")==save_version and data.get("battle") is Dictionary and data.get("angle") is float and data.get("focus") is Vector3 and data.get("zoom") is float and data.get("selected") in [0,1,2,3]

func checkpoint():
	if not ready_for_orders():
		notify("Wait for your next order before saving.")
		return
	var snapshot := {"version":save_version, "battle":sim.dump(), "radio":radio.history,
		"selected":selected,"angle":turn_goal,"zoom":zoom_goal,"focus":goal}
	if valid_checkpoint(snapshot) and sim._valid_snapshot(snapshot.battle) and Editor.Session.replace(save_path,snapshot):
		can_load = true
		notify("Checkpoint saved")
		return
	notify("Couldn't write checkpoint")

func reset_playback(squad_heading:=0.):
	contact_view.clear()
	hover = INVALID
	floor_hover = INVALID
	confirm_cell = INVALID
	forecast.clear()
	clear_cutaways()
	for u in sim.units:
		crew[u.id].rotation.y = squad_heading+INITIAL_HEADING[u.id] if u.team==0 else PI+.32
	queue.clear()
	current.clear()
	messages.clear()
	waves.clear()
	log_lines.clear()
	mode = "move"
	ai_delay = 0
	toast_time = 0.0
	dragging = false
	ground.clear_fx()

func ready_for_orders() -> bool:
	return sim.outcome=="" and sim.team==0 and current.is_empty() and queue.is_empty()

func notify(s: String):
	toast = s
	toast_time = 3.5

func refresh_commands():
	last_hover = Vector2i(-88,-88)
	confirm_cell = INVALID
	forecast = {}
	route = []
	prediction = {}
	reachable = {}
	if ready_for_orders() and screen=="mission" and sim.units[selected].hp>0:
		if mode=="move" or (mode=="special" and sim.units[selected].role=="Scout"):
			reachable = sim.sprint_moves(selected) if mode=="special" else sim.moves(selected)
			reachable = reachable.duplicate()
			for c in reachable.keys():
				if c not in sim.explored: reachable.erase(c)
	ground.refresh(self)

func idle_view() -> bool:
	return screen=="title" or screen=="settings" and previous=="title"

func camera_pose():
	if idle_view(): return
	camera.environment = battle_env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	goal.y = Layout.RISE if upper_view else 0.
	focus.y = goal.y
	# Follow the climber continuously while the cutaway swaps at halfway.
	if current.get("type")=="stairs" and current.id<4:
		focus.y = lerpf(point(current.path[0]).y,point(current.cell).y,smoothstep(0.,duration,elapsed))
	var dir := Vector3(sin(angle),.94,cos(angle)).normalized()
	camera.position = focus + dir*65.0
	camera.look_at(focus)
	camera.size = zoom
	if distant!=(zoom>=21.0):
		distant = zoom>=21.0
		for actor in crew+bystanders: kit.set_distance(actor,zoom)

func pan(v: Vector2):
	var right := Vector3(cos(angle),0,-sin(angle))
	var down := Vector3(sin(angle),0,cos(angle))
	goal += (right*v.x+down*v.y*1.46)*zoom
	goal.x = clampf(goal.x,0,sim.extent-1)
	goal.z = clampf(goal.z,0,sim.extent-1)

func move_view(dt: float):
	if idle_view():
		fog.hide()
		return
	if screen=="mission" and contact_view.is_empty():
		var axes := Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
		if axes.length()>0:
			pan(axes.normalized()*dt*.84)
		var weight := 1-exp(-dt*13)
		zoom = lerpf(zoom,zoom_goal,weight)
		focus = focus.lerp(goal,weight)
		angle = lerpf(angle,turn_goal,1-exp(-dt*10))
	camera_pose()
	gantry.visible = screen=="benchmark" or (controls.visible and zoom>20 and not Rect2i(sim.crane_cell-Vector2i(2,8),Vector2i(13,11)).has_point(hover))
	fog.track(self)

func select_unit(id: int,center := false):
	if id not in range(4) or sim.units[id].hp<=0: return
	selected = id
	mode = "move"
	if not on_floor(sim.units[id].pos):
		sync_world(true)
		center = true
	if center: goal = point(sim.units[id].pos)
	sound.cue("click")
	refresh_commands()

func cycle(direction := 1) -> bool:
	for i in range(1,5):
		var k := posmod(selected+direction*i,4)
		if sim.can_order(k):
			select_unit(k,true)
			return true
	return false

# Run exactly once when an action batch settles (including a restored save).
# Manual selection of a spent soldier must remain possible between batches.
func settle_orders():
	if screen!="mission" or not ready_for_orders() or sim.can_order(selected): return
	if sim.exchange and sim.boarding().ready:
		if sim.units[selected].hp<=0: select_unit(sim.carrier)
		return
	if not cycle(): end_squad_turn()

func end_squad_turn():
	if screen!="mission" or not ready_for_orders(): return
	mode = "move"
	toast_time = 0
	enqueue(sim.end_turn())

func set_mode(next: String):
	mode = next
	refresh_commands()
	if mode=="special" and sim.units[selected].role=="Rifleman":
		command("special",sim.units[selected].pos)

func nearest_action() -> Vector2i:
	return sim.interaction_cell(selected)

func floor_at(mouse:Vector2) -> Vector2i:
	var ray := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	var p := ray-dir*((ray.y-(Layout.RISE if upper_view else 0.))/dir.y)
	var cell := Vector2i(roundi(p.x),roundi(p.z))
	if upper_view: cell += Layout.UP
	return cell if sim._inside(cell) else INVALID

func tile_at(mouse:Vector2, ground_cell:Vector2i=INVALID) -> Vector2i:
	var cell := ground_cell if ground_cell!=INVALID else floor_at(mouse)
	if cell==INVALID or mode=="grenade": return cell
	# A sprint only accepts destinations. Shift also lets the player look
	# through a standing soldier when their silhouette overlaps a walkable tile.
	if cell in reachable and (mode=="special" or Input.is_key_pressed(KEY_SHIFT)):
		return cell
	var ray := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	# A standing model can sit several screen pixels above its own tile.
	if sim.unit_at(cell)==-1 or cell not in sim.visible:
		var closest := 1e8
		for u in sim.units:
			if not crew[u.id].visible or u.hp<=0: continue
			var px := project(point(u.pos)+Vector3.UP*.58)
			var delta := (mouse-px)*Vector2(1,.56)
			var radius := .21 if cell in reachable else .345
			if delta.length()<hud.size.y/zoom*radius and delta.length()<closest:
				closest = delta.length()
				cell = u.pos
		if closest<1e8: return cell
		if mode=="move" and cell in reachable: return cell
		# Test the upper part of nearby solid objects as well as their
		# footprint. The nearest visible face wins at every camera angle.
		if mode in ["move","attack"] or mode=="special" and sim.units[selected].role=="Engineer":
			var best := cell
			for x in range(cell.x-2,cell.x+3):
				for z in range(cell.y-2,cell.y+3):
					var at := Vector2i(x,z)
					if at not in sim.visible or not sim.props.has(at) or sim.props[at].hp<=0: continue
					var def:Dictionary = sim.props[at]
					var width := .26 if def.kind in ["wall","window","fence"] else .82
					var dims := Vector3(.95,PROP_HEIGHTS[def.kind],width)
					if def.axis=="z": dims = Vector3(width,dims.y,.95)
					var bounds := AABB(point(at)-dims*Vector3(.5,0,.5),dims)
					var contact = bounds.intersects_ray(ray,dir)
					if contact!=null and ray.distance_squared_to(contact)<closest:
						closest = ray.distance_squared_to(contact)
						best = at
			cell = best
	return cell

# Use the destination footprint, not the cursor's exact subpixel position.
# An adjoining wall therefore stays dimmed as the mouse crosses its seams.
func find_cutaways():
	obscuring_walls.clear()
	if screen!="mission": return
	if sim.exchange:
		# Follow the actual chest (the floor anchor stays at tile center).
		# Keep a deliberately targeted obstacle solid for the attack preview.
		for u in sim.units:
			var body := crew[u.id]
			if u.hp<=0 or not body.visible or not Rect2(Vector2.ZERO,hud.size).grow(100).has_point(project(body.position)): continue
			var chest:Vector3 = kit.chest(body)
			var eye := camera.global_basis.z
			for mesh in port.buildings:
				if mesh.get_aabb().intersects_ray(chest,eye)!=null: obscuring_walls[mesh] = true
			var here := Vector2i(roundi(body.position.x),roundi(body.position.z))+(Layout.UP if upper_view else Vector2i.ZERO)
			for x in range(here.x-2,here.x+3):
				for z in range(here.y-2,here.y+3):
					var c := Vector2i(x,z)
					if c in sim.container_cells and freight.visible:
						_fade_mesh(freight,chest,eye,.07)
					if c not in sim.props or c not in sim.visible: continue
					var base:Vector2i = sim._base(c)
					if prop_hp.get(base,0)<=0 or not props[base].visible: continue
					if hover in sim.props and sim._base(hover)==base and mode in ["attack","special","move"]: continue
					_fade_mesh(props[base],chest,eye,.075)
	if not ready_for_orders() or hover==INVALID: return
	if hover not in reachable and mode!="grenade": return
	if hover not in sim.explored or floor_hover!=hover: return
	var toward_camera := camera.global_basis.z
	if freight.visible: fade_in_front(freight,toward_camera)
	for mesh in port.buildings:
		if mesh.get_aabb().intersects_ray(point(hover),toward_camera)!=null: obscuring_walls[mesh] = true
	for x in range(hover.x-2,hover.x+3):
		for z in range(hover.y-2,hover.y+3):
			var c := Vector2i(x,z)
			if c==hover or not sim.props.has(c): continue
			var data:Dictionary = sim.props[c]
			var base:Vector2i = data.other if data.get("trailing",false) else c
			if prop_hp.get(base,-1)<=0 or not props[base].visible: continue
			fade_in_front(props[base],toward_camera,.39 if data.kind in ["wall","window"] else .18)

func fade_in_front(prop:Node3D,toward_camera:Vector3,margin:=.18):
	_fade_mesh(prop,point(hover),toward_camera,margin)

func _fade_mesh(prop:Node3D,origin:Vector3,toward_camera:Vector3,margin:float):
	var mesh := prop.get_child(0) as MeshInstance3D
	var bounds := mesh.global_transform * mesh.get_aabb()
	if bounds.grow(margin).intersects_ray(origin,toward_camera)!=null:
		obscuring_walls[mesh] = true

func clear_cutaways():
	obscuring_walls.clear()
	for wall in fading_walls:
		if is_instance_valid(wall): wall.material_override = null
	fading_walls.clear()

func animate_cutaways(dt:float):
	for wall in obscuring_walls:
		if not is_instance_valid(wall) or wall in fading_walls: continue
		var veil := ShaderMaterial.new()
		veil.shader = preload("res://pieces/cutaway.gdshader")
		wall.material_override = veil
		fading_walls[wall] = 0.
	for wall in fading_walls.keys():
		if not is_instance_valid(wall):
			fading_walls.erase(wall)
			continue
		var fade := move_toward(float(fading_walls[wall]),1.0 if wall in obscuring_walls else 0.0,dt*9.)
		if fade==0.:
			wall.material_override = null
			fading_walls.erase(wall)
		elif fade!=fading_walls[wall]:
			wall.material_override.set_shader_parameter("fade",fade)
			fading_walls[wall] = fade

func update_mouse(mouse := Vector2.INF):
	if mouse==Vector2.INF: mouse = get_viewport().get_mouse_position()
	button = hud.hit(mouse)
	hover = INVALID
	var previous_floor := floor_hover
	floor_hover = INVALID
	if screen=="mission":
		var ground_only := mode=="grenade" or (not reachable.is_empty() and (mode=="special" or Input.is_key_pressed(KEY_SHIFT)))
		if ground_only and (button.begins_with("badge") or button in ["waypoint","crane","relay2"]):
			button = ""
		if button.begins_with("badge"):
			var id := int(button.trim_prefix("badge"))
			if crew[id].visible: hover = sim.units[id].pos
			button = ""
		elif button=="":
			floor_hover = floor_at(mouse)
			hover = tile_at(mouse,floor_hover)
			if hover not in sim.explored: hover = INVALID
	if floor_hover!=previous_floor: update_roof()
	find_cutaways()
	var direct:bool = sim.exchange and sim.concealed and Input.is_key_pressed(KEY_CTRL)
	if hover==last_hover and button==last_button and direct==direct_route: return
	direct_route = direct
	if hover!=confirm_cell: confirm_cell = INVALID
	last_hover = hover
	last_button = button
	update_roof()
	chosen = mode
	route = []
	prediction = {}
	forecast = {}
	if hover==INVALID or not ready_for_orders(): return
	if hover not in sim.visible:
		if hover in reachable:
			prediction = sim.preview(selected,mode,hover)
			preview_route()
		else:
			chosen = ""
		return
	var uid: int = sim.unit_at(hover)
	if mode=="move":
		if uid>=0 and sim.units[uid].team==0:
			chosen = "select"
			return
		if uid>=0 and hover in sim.visible or (hover in sim.props and sim.props[hover].hp>0):
			chosen = "attack"
		if sim.preview(selected,"interact",hover).ok:
			chosen = "interact"
	prediction = sim.preview(selected,chosen,hover)
	if prediction.ok and hover in reachable and chosen in ["move","special"]:
		preview_route()

func preview_route():
	route = sim.path(selected,hover,chosen,direct_route)
	if sim.exchange and sim.concealed and not direct_route and route!=sim.path(selected,hover,chosen,true):
		prediction.quiet = true
	forecast = sim.forecast(selected,hover)
	var risk:Vector2i = sim.first_exposure(route)
	if risk!=INVALID: prediction.exposure = risk
	if sim.exchange:
		var sight:Vector2i = sim.detection_tile(route)
		if sight!=INVALID: prediction.spotted = sight

func command(action: String,cell: Vector2i):
	if not ready_for_orders(): return
	var check: Dictionary = sim.preview(selected,action,cell)
	if not check.ok:
		confirm_cell = INVALID
		notify(check.text)
		sound.cue("deny")
		return
	if check.get("friendly",false) and confirm_cell!=cell:
		confirm_cell = cell
		sound.cue("deny")
		hud.queue_redraw()
		return
	toast_time = 0
	mode = "move"
	enqueue(sim.act(selected,action,cell,direct_route))

func enqueue(events: Array):
	# Start visible wavefronts at the frame the sound plays, even when a
	# chain of debris, injury and witness events follows the same shot.
	var sources := {}
	for e in events:
		if sim.exchange:
			if e.get("simultaneous",false): continue
			if e.type=="contact":
				contact_view = {"focus":focus,"zoom":zoom,"angle":angle,
					"goal":goal,"turn":turn_goal,"target_zoom":zoom_goal}
				dragging = false
			if e.type=="attack":
				sources[Vector3i(e.id,0,sim.gun_radius(e.id))] = e
			elif e.type in ["grenade","blast"]:
				sources[Vector3i(e.cell.x,e.cell.y,16 if e.type=="grenade" else 20)] = e
			elif e.type=="wave":
				var key := Vector3i(e.cell.x,e.cell.y,e.radius)
				if e.has("gun"): key = Vector3i(e.gun,0,e.radius)
				if key in sources:
					sources[key].wave = e
					sources.erase(key)
					continue
		queue.append(e)
	refresh_commands()
	if queue.is_empty():
		sync_world()
		if screen=="mission":
			radio.observe(sim)
			if sim.outcome!="":
				screen = sim.outcome
				sound.cue("start" if screen=="victory" else "deny")

func world_click():
	if not ready_for_orders(): return
	if hover==INVALID or chosen=="":
		notify("Out of sight. Move closer to reveal the area.")
		return
	if chosen=="select":
		select_unit(sim.unit_at(hover))
	else:
		command(chosen,hover)

func objective() -> Vector2i:
	if sim.exchange: return sim.destination()
	return sim.case_cell if sim.carrier<0 else sim.exits[1]

func finish_game():
	set_process(false)
	set_process_input(false)
	if sound.ambience:
		# Let the mixer release looping WAV playbacks before the scene goes away.
		sound.set_mute(true)
		await get_tree().create_timer(.12).timeout
	get_tree().quit()

func handle(key: String):
	if key=="": return
	confirm_cell = INVALID
	if not key.begins_with("unit"): sound.cue("click")
	match key:
		"start": begin()
		"restart":
			if sim.exchange and not sim.layout.is_empty(): begin(false,false,sim.layout)
			else: begin()
		"deploy_any","deploy_outdoor","deploy_indoor":
			deployment_setting = key.trim_prefix("deploy_")
		"exit":
			save_settings()
			finish_game()
		"resume": screen = "mission"
		"title": title()
		"pause": screen = "pause"
		"checkpoint": checkpoint()
		"load": begin(true)
		"legacy": begin(true,true)
		"settings", "help":
			previous = screen
			screen = key
		"back": screen = previous
		"preset":
			performance = (performance+1)%3
			apply_settings()
		"radio":
			radio.mode = (radio.mode+1)%3
			if radio.mode==2: radio.clear()
			save_settings()
		"mute":
			muted = not muted
			apply_settings()
		"speed":
			quick = not quick
			apply_settings()
		"frames":
			show_fps = not show_fps
			apply_settings()
		"fullscreen":
			remember_window()
			fullscreen = not fullscreen
			restore_window()
			save_settings()
		"bench": start_benchmark(600.0)
		"objective": goal = point(objective())
		"crane","waypoint","relay2":
			var cell: Vector2i = sim.crane_cell if key=="crane" else (sim.targets[1] if key=="relay2" else objective())
			if ready_for_orders() and sim.preview(selected,"interact",cell).ok:
				command("interact",cell)
			else:
				goal = point(cell)
		"roof":
			roof_override = not roof_override
			update_roof()
		"left": turn_goal -= PI/2
		"right": turn_goal += PI/2
		_:
			if not ready_for_orders(): return
			if key.begins_with("unit"):
				select_unit(int(key[-1]),true)
			elif key=="end":
				end_squad_turn()
			elif key=="ferry" and sim.exchange and sim.boarding().ready:
				enqueue(sim.take_ferry())
			elif key=="interact":
				if sim.exchange and sim.boarding().ready: return
				var cell := nearest_action()
				if cell!=INVALID: command("interact",cell)
				elif sim.exchange and sim.carrier>=0: notify("Waiting at the "+sim.exit_kind+" for "+", ".join(sim.boarding().missing))
				else: notify(sim.briefing() if sim.exchange else "Move next to the case or crane, or board from a ferry tile.")
			elif sim.units[selected].ap<=0 and key in ["attack","special","grenade","overwatch"]:
				notify("No AP remaining. Use Tab to change soldiers." if not sim.can_order(selected) else "Use Space for your free interaction.")
			elif key=="overwatch":
				command("overwatch",sim.units[selected].pos)
			elif key=="grenade" and sim.units[selected].grenades<=0:
				notify("No grenades remaining.")
			elif key=="special" and sim.units[selected].special_round==sim.round_no:
				notify("Ability already used this round.")
				set_mode("move")
			elif key in ["move","attack","special","grenade"]:
				set_mode(key if mode!=key else "move")
	hud.queue_redraw()

func open_editor():
	if screen!="title" and (screen!="mission" or not ready_for_orders()):
		notify("Open the workshop between squad orders")
		return
	if screen=="mission" and not sim.exchange:
		notify("This legacy checkpoint uses a fixed map. Open F2 from the title.")
		return
	editor = Editor.new()
	hud.get_parent().add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.open(self)

func resume_design(session,next):
	var old = session.old
	var rotations := {}
	for i in crew.size(): rotations[old.actor_ids[i]] = crew[i].rotation.y
	var history:Dictionary = radio.history.duplicate()
	for id in old.actor_ids.size(): history.erase(id)
	for id in next.actor_ids.size():
		if radio.history.has(old.actor_ids.find(next.actor_ids[id])): history[id] = true
	_switch_mission(next,current_path)
	mode = "move"
	hover = INVALID
	floor_hover = INVALID
	last_hover = INVALID
	button = ""
	confirm_cell = INVALID
	prediction.clear()
	forecast.clear()
	route.clear()
	for i in crew.size(): crew[i].rotation.y = rotations.get(sim.actor_ids[i],0.)
	radio.start(sim,history,true)
	sync_world(true)
	camera_pose()
	enqueue(session.settle(sim))
	if queue.is_empty(): settle_orders()

func _input(event: InputEvent):
	if editor:
		editor.handle_input(event)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F2:
		open_editor()
		return
	if screen=="mission" and not contact_view.is_empty():
		if not (event is InputEventKey and event.keycode in [KEY_ESCAPE,KEY_F11]): return
	if volume_drag!="":
		if screen=="settings" and event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			adjust_volume(event.position.x)
			return
		if event is InputEventMouseButton or event is InputEventKey or event is InputEventMouseMotion:
			save_settings()
			volume_drag = ""
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		if event.keycode==KEY_ESCAPE:
			match screen:
				"title": return
				"mission":
					if mode!="move": set_mode("move")
					else: handle("pause")
				"pause": handle("resume")
				"settings","help": handle("back")
				_: handle("title")
			return
		if code==KEY_F11:
			handle("fullscreen")
			return
		if screen=="title" and event.keycode==KEY_ENTER: handle("start")
		elif screen=="mission":
			match code:
				KEY_Q: handle("left")
				KEY_E: handle("right")
				KEY_1,KEY_2,KEY_3,KEY_4: handle("unit"+str(code-KEY_1))
				KEY_TAB:
					get_viewport().set_input_as_handled()
					if ready_for_orders(): cycle(-1 if event.shift_pressed else 1)
				KEY_F: handle("attack")
				KEY_G: handle("grenade")
				KEY_O: handle("overwatch")
				KEY_R: handle("special")
				KEY_SPACE: handle("ferry" if sim.exchange and sim.boarding().ready else "interact")
				KEY_ENTER: handle("end")
				KEY_C: handle("objective")
				KEY_H: handle("help")
				KEY_V: handle("roof")
				KEY_F5: handle("checkpoint")
				KEY_F9:
					if can_load: handle("load")
				KEY_MINUS: zoom_goal = minf(38,zoom_goal+2)
				KEY_EQUAL: zoom_goal = maxf(CLOSE_ZOOM,zoom_goal-2)
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_MIDDLE:
			dragging = event.pressed and screen=="mission"
		if not event.pressed: return
		if event.button_index==MOUSE_BUTTON_LEFT:
			update_mouse(event.position)
			if screen=="settings" and button in sound.levels:
				if event.position.x>=hud.volume_track(button).position.x-12:
					volume_drag = button
					adjust_volume(event.position.x)
					sound.cue("click")
				return
			if button!="": handle(button)
			elif screen=="mission": world_click()
		elif screen=="mission":
			match event.button_index:
				MOUSE_BUTTON_RIGHT: set_mode("move")
				MOUSE_BUTTON_WHEEL_UP: zoom_goal = maxf(CLOSE_ZOOM,zoom_goal-2)
				MOUSE_BUTTON_WHEEL_DOWN: zoom_goal = minf(38,zoom_goal+2)
	if event is InputEventMouseMotion and dragging and screen=="mission":
		pan(-event.relative/hud.size.y)

func popup(cell:Vector2i,label:String,col:Color):
	messages.append({"at":point(cell)+Vector3.UP*1.33,"text":label,"color":col,"age":0.0})

func play_wave(e:Dictionary):
	var wave:Dictionary = e.wave if e.has("wave") else e
	waves.append({"cell":wave.cell,"radius":wave.radius,"age":0.})

func animate_grenade(e:Dictionary,t:float):
	if e.has("played") or not e.get("visible_effect",false): return
	if t>=.74:
		e["played"] = true
		if e.has("token"): e.token.queue_free()
		ground.blast(point(e.cell))
		if e.has("impacts"): blast_impacts(e)
		if e.has("wave"): play_wave(e)
		sound.cue("grenade",project(point(e.cell)),e.cell)
	elif t>=.36 and crew[e.id].visible:
		if not e.has("token"):
			var token := MeshInstance3D.new()
			var ball := SphereMesh.new()
			ball.radius = .063
			ball.height = .126
			ball.radial_segments = 8
			ball.rings = 4
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color("f8cd7a")
			ball.material = mat
			token.mesh = ball
			token.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ground.effects.add_child(token)
			e["token"] = token
		var f := (t-.36)/.38
		var start := crew[e.id].position+Vector3.UP*1.05
		e.token.position = start.lerp(point(e.cell),f)+Vector3.UP*(4.*f*(1.-f))

func blast_impacts(e:Dictionary):
	shown_groups = sim.groups.duplicate(true)
	e.victims = {}
	for impact in e.impacts:
		if impact.type=="hit":
			var id:int = impact.id
			shown_hp[id] = maxi(0,shown_hp[id]-impact.damage)
			popup(impact.cell,"−"+str(impact.damage),Color("ff886e"))
			e.victims[id] = impact
		elif impact.type=="down":
			fallen[impact.id] = true
		elif impact.type=="prop":
			show_prop(impact.cell,impact.health)
			ground.burst(point(impact.cell))
		elif impact.type=="scream":
			sound.cue("scream",project(point(impact.cell)),impact.cell)
		elif impact.has("person"):
			popup(impact.cell,"−"+str(impact.damage),Color("ffe3ab"))
		elif impact.type=="notice": notify(impact.text)
		if impact.type!="prop": log_event(impact)

func animate_impacts(e:Dictionary,t:float):
	for id in e.victims:
		var hit:Dictionary = e.victims[id]
		var kick := point(hit.cell-e.cell).normalized()
		kit.pose(crew[id],"down" if fallen.has(id) else "hit",t,kick)
	for impact in e.impacts:
		if impact.has("person"):
			kit.pose(bystanders[impact.person],"down" if impact.fatal else "hit",t)

func log_event(e:Dictionary):
	if e.text.is_empty(): return
	log_lines.push_front([e.text,clock])
	log_lines.resize(mini(log_lines.size(),3))

func begin_event() -> void:
	current = queue.pop_front()
	var e := current
	var id: int = e.id
	var cell: Vector2i = e.cell
	elapsed = 0
	duration = .4
	if e.type=="stairs":
		var origin:Vector2i = e.path[0]
		e.seen = id<4 or (on_floor(origin) and origin in sim.visible) or (on_floor(cell) and cell in sim.visible)
		duration = .54 if e.seen else .01
		if e.seen:
			if id<4: goal = point(cell)
			if e.has("spotted"):
				shown_concealed = false
				notify(e.spotted.text)
			sound.footstep(origin,project(point(origin)),1)
		return
	if cell!=INVALID and not on_floor(cell) and e.type not in ["turn","notice","depart","contact"]:
		# A split squad can be fighting on both floors. Keep off-floor
		# motion out of the cutaway, but report attacks on teammates.
		e.off_floor = true
		if e.type=="hit" and id in range(4):
			notify("%s hit • %s" % [sim.units[id].name,"Upper floor" if Layout.upstairs(cell) else "Ground floor"])
		duration = .01
		return
	if e.type=="blast" and cell not in sim.visible:
		blast_impacts(e)
		duration = .01 if e.impacts.is_empty() else .46
		return
	if id>=0:
		var body := crew[id]
		body.visible = e.get("shooter_seen",e.get("seen",sim.units[id].team==0 or sim.units[id].pos in sim.visible)) or screen=="benchmark"
		if e.type=="attack" and "target" in e:
			crew[e.target].visible = e.target_seen or screen=="benchmark"
		if e.type=="move" and sim.units[id].team==1 and screen!="benchmark":
			body.visible = e.path.any(func(k): return k in sim.visible)
		if (not body.visible or e.type=="prop") and cell not in sim.visible and not e.get("target_seen",false) and screen!="benchmark":
			duration = .012
			return
		if e.type in ["attack","special","interact","crane","grenade"] and body.position.distance_to(point(cell))>.1:
			var aim := point(cell)-body.position-point(e.get("lean",Vector2i.ZERO))*.48
			e.facing = atan2(-aim.x,-aim.z)
			e.start_facing = body.rotation.y
		var px := project(point(cell))
		if contact_view.is_empty() and body.visible and cell in sim.visible and not Rect2(hud.size*.14,hud.size*.72).has_point(px):
			goal = point(cell)
	if e.type not in ["move","attack","notice"] and (id<0 or crew[id].visible or e.type=="prop"):
		log_event(e)
	match e.type:
		"contact":
			shown_groups = sim.groups.duplicate(true)
			begin_contact(e)
		"move":
			duration = prepare_walk(e)
		"attack":
			duration = .6
			if e.hit and not queue.is_empty() and queue.front().type in ["hit","prop"]:
				e.impact = queue.pop_front()
		"overwatch":
			duration = .22
			if crew[id].visible: sound.cue("click")
		"order":
			duration = .55
			popup(sim.units[e.target].pos,"MARKED",Color("ffaf77"))
			sound.cue("open_radio")
		"grenade":
			duration = 1.05 if e.has("impacts") else .79
			current["visible_effect"] = cell in sim.visible or screen=="benchmark"
		"hit":
			show_impact(e)
			duration = .24
		"down":
			duration = .46
		"prop":
			show_impact(e)
			duration = .22
		"special","interact":
			if "heal" in e: popup(cell,"+"+str(e.heal),Color("87ffce"))
			sound.cue("restore")
		"crane":
			duration = 1.65
			current["from"] = freight.position
			sound.cue("crane",project(point(cell)),cell)
		"turn":
			duration = .42
			sound.cue("turn")
		"depart":
			sound.cue("restore")
		"wave":
			play_wave(e)
			duration = .01
		"heard":
			if e.text.begins_with("Blast"): sound.cue("grenade")
			duration = .01
		"walk": duration = .105*(e.path.size()-1)
		"scream":
			sound.cue("scream",project(point(cell)),cell)
			duration = .055
		"blast":
			ground.blast(point(cell))
			blast_impacts(e)
			if e.has("wave"): play_wave(e)
			sound.cue("grenade",project(point(cell)),cell)
			duration = .46
		"notice":
			if e.get("exposed",false): shown_concealed = false
			elif id<0 or crew[id].visible: log_event(e)
			notify(e.text)
			if "Radio" in e.text: sound.cue("open_radio")
	duration = maxf(duration,.01)

func show_impact(e:Dictionary):
	var cell:Vector2i = e.cell
	var at := project(point(cell))
	if e.type=="hit":
		shown_hp[e.id] = maxi(0,shown_hp[e.id]-e.damage)
		popup(cell,"−"+str(e.damage),Color("ff886e"))
		sound.cue("hit",at,cell)
		sound.cue("strike",at,cell)
	else:
		sync_props()
		ground.burst(point(cell))
		sound.cue(Sound.MATERIAL.get(sim.props[cell].kind,"rubble"),at,cell)

func animate_shot(e:Dictionary,t:float):
	var body := crew[e.id]
	var target:int = e.get("target",-1)
	var seen:bool = target<0 or crew[target].visible
	if body.visible:
		kit.pose(body,"attack",t,point(e.get("lean",Vector2i.ZERO)))
	if target>=0 and seen and e.target_lean!=Vector2i.ZERO and t<.36:
		kit.pose(crew[target],"peek",t,point(e.target_lean))
	if t>=.28 and not e.has("played"):
		e.played = true
		# No line, name, panning or flash from an unseen guard.
		if body.visible:
			var cell := Vector2i(roundi(body.position.x),roundi(body.position.z))+(Layout.UP if upper_view else Vector2i.ZERO)
			e.muzzle = kit.muzzle(body)
			sound.cue("attack",project(e.muzzle),cell)
			sound.cue("report",project(e.muzzle),cell)
			ground.muzzle_flash(e.muzzle)
			if e.has("wave"): play_wave(e)
		else:
			sound.cue("attack")
		if seen:
			e.destination = kit.chest(crew[target]) if target>=0 else point(e.cell)+Vector3.UP*.64
			if "stray" in e: e.destination = point(e.stray)+Vector3.UP*.47
			elif not e.hit: e.destination += Vector3.UP*.68+camera.basis.x*.23
	if t>=.36 and seen:
		if not e.has("landed"):
			e.landed = true
			if body.visible: log_event(e)
			if not e.hit:
				popup(e.cell,"MISS",Color.WHITE)
				sound.cue("whizz",project(e.destination),e.cell)
			elif "impact" in e:
				show_impact(e.impact)
				log_event(e.impact)
		if e.hit and target>=0:
			var kick:Vector3 = (point(e.cell)-body.position).normalized() if body.visible else Vector3.ZERO
			kit.pose(crew[target],"hit",(t-.36)/.64,kick)
		elif target>=0 and e.target_lean!=Vector2i.ZERO:
			kit.pose(crew[target],"peek",t,point(e.target_lean))

func begin_contact(e:Dictionary):
	# The triggering order has finished. Refresh the fog here without
	# snapping the guards to the ends of their runs.
	sync_props()
	fog.discover(sim,upper_view)
	var frame := AABB()
	var seen := false
	e.runners = {}
	e.travel = 0.
	for run in e.runs:
		if not on_floor(run.path[0]): continue
		crew[run.id].visible = run.path[0] in sim.visible
		var known := false
		for tile in run.path:
			if tile not in sim.visible: continue
			var at := camera.basis.inverse()*point(tile)
			frame = frame.expand(at) if seen else AABB(at,Vector3.ZERO)
			seen = true
			known = true
		if known and run.path.size()>1:
			run.time = prepare_walk(run)*.8
			e.travel = maxf(e.travel,run.time)
			e.runners[run.id] = run
	if not seen:
		duration = .01
		return
	# Reserve the top and bottom HUD strips and a smaller horizontal
	# margin. Keep focus on the ground plane shared by camera and fog.
	var aspect:float = hud.size.x/maxf(1.,hud.size.y)
	var center := camera.basis*frame.get_center()+Vector3.UP*.6
	e.center = center-camera.basis.z*((center.y-focus.y)/camera.basis.z.y)
	var fit := maxf((frame.size.x+2.5)*1.12/aspect,(frame.size.y+1.8)*1.45)
	e.near = clampf(maxf(fit,zoom*.62),CLOSE_ZOOM,zoom)
	e.approach = .54+clampf(focus.distance_to(e.center)/zoom-1.,0.,2.)*.16
	e.departure = e.approach+.06
	duration = e.approach+e.travel+.22+e.departure

func animate_contact(e:Dictionary,dt:float):
	if not e.has("center"): return
	var f := clampf(minf(elapsed/e.approach,(duration-elapsed)/e.departure),0.,1.)
	var blend := f*f*f*(f*(f*6.-15.)+10.)
	focus = contact_view.focus.lerp(e.center,blend)
	zoom = lerpf(contact_view.zoom,e.near,blend)
	if elapsed<e.approach: return
	for id in e.runners:
		var run:Dictionary = e.runners[id]
		if not run.has("settled"):
			var fraction := clampf((elapsed-e.approach)/run.time,0.,1.)
			animate_walk(run,fraction,dt)
			if fraction<1.: continue
			run.settled = true
			if crew[id].visible: cover_stance(sim.units[id],crew[id],false)
		if crew[id].visible:
			kit.settle(crew[id],dt)
			kit.pose(crew[id],"idle",clock+id)

func prepare_walk(e:Dictionary) -> float:
	e.lengths = [0.]
	for i in range(1,e.path.size()):
		e.lengths.append(e.lengths.back()+e.path[i].distance_to(e.path[i-1]))
	if e.has("spotted"): e.reveal_at = e.lengths[e.path.find(e.spotted.step)]
	return .16*e.lengths.back()

func animate_walk(e:Dictionary,t:float,dt:float):
	var body := crew[e.id]
	# Advance the root and feet by distance. Diagonal steps are longer.
	var length:float = e.lengths.back()
	var along := t*length
	var remaining := length-along
	if remaining<.8: along+=remaining*(1.-remaining/.8)**2
	if e.has("reveal_at") and along>=e.reveal_at:
		shown_concealed = false
		shown_groups = sim.groups.duplicate(true)
		notify(e.spotted.text)
		e.erase("reveal_at")
	var i := 0
	while i+2<e.path.size() and e.lengths[i+1]<=along: i+=1
	var start := point(e.path[i])
	var end := point(e.path[i+1])
	var fraction := inverse_lerp(e.lengths[i],e.lengths[i+1],along)
	body.position = start.lerp(end,fraction)
	var dir := end-start
	body.rotation.y = lerp_angle(body.rotation.y,atan2(-dir.x,-dir.z),1.-exp(-25.*dt))
	var stride := smoothstep(0.,.45,along)*smoothstep(0.,.67,remaining)
	kit.pose(body,"walk",along*.16,Vector3.ZERO,stride)
	var foot := floori(along+.001)
	if foot>e.get("foot",0) and (not quick or foot%2==1):
		e.foot = foot
		var cell:Vector2i = e.path[i+1] if fraction>=.5 else e.path[i]
		if cell in sim.visible: sound.footstep(cell,project(body.position),foot)
	if sim.units[e.id].team==1 and screen!="benchmark":
		body.visible = (e.path[i+1] if fraction>=.5 else e.path[i]) in sim.visible

func playback(dt: float):
	for u in sim.units:
		if not crew[u.id].visible or u.id==current.get("id",-1): continue
		if current.has("runners") and u.id in current.runners: continue
		if current.has("victims") and u.id in current.victims: continue
		var prone := fallen.has(u.id)
		if not prone: kit.settle(crew[u.id],dt)
		kit.pose(crew[u.id],"down" if prone else "idle",1.0 if prone else clock+u.id)
	if current.is_empty() and queue.is_empty():
		if sim.team==1 and sim.outcome=="":
			ai_delay -= dt
			if ai_delay<=0:
				enqueue(sim.ai_step())
				ai_delay = .035
		return
	if current.is_empty(): begin_event()
	var e := current
	elapsed += dt
	var t := clampf(elapsed/duration,0,1)
	if e.type=="stairs" and e.seen:
		var actor := crew[e.id]
		var origin:Vector2i = e.path[0]
		if e.id<4 and t>=.5 and not on_floor(e.cell):
			change_view(Layout.upstairs(e.cell))
			sync_props()
			fog.discover(sim,upper_view)
			update_roof()
			for u in sim.units:
				crew[u.id].visible = on_floor(u.pos) and (u.team==0 or u.pos in sim.visible)
			sync_fixtures(false)
		var tile:Vector2i = origin if t<.5 else e.cell
		actor.visible = e.id<4 or (on_floor(tile) and tile in sim.visible)
		actor.position = point(origin).lerp(point(e.cell),smoothstep(0.,1.,t))
		kit.pose(actor,"walk",t*.52,Vector3.ZERO,.7*sin(PI*t))
	if e.get("off_floor",false):
		pass
	elif e.id>=0 and (crew[e.id].visible or e.type in ["move","attack"] and duration>.012):
		var body := crew[e.id]
		if "facing" in e:
			var turn := smoothstep(0.,.27,t)*(1.-smoothstep(.61,1.,t))
			body.rotation.y = lerp_angle(e.start_facing,e.facing,turn)
		match e.type:
			"move":
				if e.has("lengths"): animate_walk(e,t,dt)
			"attack":
				animate_shot(e,t)
			"hit","down": kit.pose(body,e.type,t)
			"grenade": kit.pose(body,e.type,minf(1.,elapsed/.79))
			"interact","special","crane": kit.pose(body,"interact",t)
	if e.type=="walk" and not e.get("off_floor",false):
		var body:Node3D = bystanders[e.person]
		var step:float = t*(e.path.size()-1)
		var i := mini(floori(step),e.path.size()-2)
		var a := point(e.path[i])
		var b := point(e.path[i+1])
		body.visible = e.path[roundi(step)] in sim.visible
		body.position = a.lerp(b,step-i)
		body.rotation.y = atan2(a.x-b.x,a.z-b.z)
		kit.pose(body,"walk",step*.16)
	if e.type=="grenade" and not e.get("off_floor",false): animate_grenade(e,minf(1.,elapsed/.79))
	if e.has("victims"):
		var impact_time := .79*.74 if e.type=="grenade" else 0.
		animate_impacts(e,clampf((elapsed-impact_time)/(duration-impact_time),0.,1.))
	if e.type=="contact": animate_contact(e,dt)
	if e.type=="crane" and e.has("from"):
		var dest := point(sim.container_cells[0])+Vector3(1.5,0,.5)
		freight.position = e.from.lerp(dest,smoothstep(.18,.82,t))+Vector3.UP*sin(PI*t)*1.5
		kit.lift(freight)
	if t<1: return
	if e.type=="down": fallen[e.id] = true
	current = {}
	if queue.is_empty():
		sync_world()
		if screen=="mission": radio.observe(sim)
		if sim.outcome!="":
			screen = sim.outcome
			sound.cue("start" if screen=="victory" else "deny")
		elif sim.team==0:
			settle_orders()
			if e.type=="turn": goal = point(sim.units[selected].pos)
	if e.type=="contact" and not contact_view.is_empty():
		focus = contact_view.focus
		goal = contact_view.goal
		angle = contact_view.angle
		turn_goal = contact_view.turn
		zoom = contact_view.zoom
		zoom_goal = contact_view.target_zoom
		contact_view.clear()

func start_benchmark(seconds:float):
	title()
	Engine.max_fps = 0
	screen = "benchmark"
	show()
	reset_playback()
	sync_world()
	bench.start(self,maxf(3.0,seconds))
	# All scenery and units remain in the benchmark, but the compositing
	# shader runs under the same load as a live game.
	fog.data.fill(Color.WHITE)
	fog.mask.update(fog.data)
	ground.refresh(self)

func _process(delta: float):
	if editor: return
	var dt := minf(.1,delta)
	var sheltered:bool = not weather.visible or upper_view or (selected in range(4) and sim.units[selected].pos in sound.interiors)
	sound.mix_harbor(dt,idle_view(),sheltered)
	clock += dt
	toast_time -= dt
	if screen=="benchmark":
		bench.tick(self,delta)
	elif screen=="mission":
		playback(dt*(2.2 if quick else 1.0))
		age_messages(dt)
		if screen=="mission": radio.tick(dt,sound)
	var last_flash:float = weather.flash
	weather.tick(clock,dt,idle_view(),sound)
	if last_flash!=weather.flash: port.lightning(weather.flash)
	move_view(dt)
	update_mouse(Vector2(-2000,-2000) if qa!="" else Vector2.INF)
	ground.show_range(self)
	animate_cutaways(dt)
	hud.queue_redraw()
	if qa!="": run_qa()

func age_messages(dt:float):
	for wave in waves: wave.age += dt
	while not waves.is_empty() and waves.front().age>1.2: waves.pop_front()
	for m in messages: m.age += dt
	while messages.size()>0 and messages[0].age>1.1: messages.pop_front()

# Reproducible captures from the actual renderer for layout checks.
func run_qa():
	qa_frame+=1
	match qa_frame:
		12: capture("title")
		14: begin()
		31: capture("mission")
		33:
			angle += PI
			turn_goal = angle
			goal = Vector3(19,0,7) if sim.exchange else Vector3(12.35,0,27.35)
			focus = goal
			zoom = CLOSE_ZOOM
			zoom_goal = zoom
		43: capture("close")
		46:
			angle = PI*.25
			turn_goal = angle
			goal = Vector3(23,0,13) if sim.exchange else Vector3(16,0,15)
			focus = goal
			zoom = 36
			zoom_goal = zoom
			roof_override = true
			update_roof()
		54: capture("wide")
		58: handle("help")
		61: capture("help")
		64:
			handle("back")
			performance = 2
			apply_settings(false)
			begin()
		75: capture("high")
		77: finish_game()

func capture(which:String):
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if im.save_png(qa+"/"+which+".png")==OK: print("Captured ",which)
