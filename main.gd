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
const ReleaseCheck = preload("res://release_check.gd")
var version: String = ProjectSettings.get_setting("application/config/version")
var update_tag := ""
var save_path := "user://ferry.dat"
var settings_path := "user://settings.cfg"
const INVALID = Vector2i(-1,-1)
const CLOSE_ZOOM = 5.5
const INITIAL_HEADING = [-.36,.17,.71,-.72]
const SPECIAL = {"Scout":"Sprint", "Rifleman":"Reserve", "Medic":"Heal", "Engineer":"Dismantle"}

var sim = Sim.new()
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
var log_lines := []
var messages := []
var queue := []
var current := {}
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
const PROP_HEIGHTS = {"wall":1.62, "window":1.62, "crate":.72, "car":.89, "fence":.82, "stall":1.30}

func _ready():
	DisplayServer.window_set_min_size(Vector2i(960,540))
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
	add_child(port)
	port.build()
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
	for u in sim.units:
		var actor: Node3D = kit.soldier(u.role,u.team)
		crew.append(actor)
		add_child(actor)
	luggage = piece("case",Vector2i(9,9))
	controls = piece("crane",sim.crane_cell)
	freight = piece("container",Vector2i(21,9))
	gantry = piece("gantry",Vector2i(24,9))
	gantry.position += Vector3(.5,0,.5)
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
	if screen=="title" and qa=="" and DisplayServer.get_name()!="headless" and get_tree().current_scene==self:
		var releases := ReleaseCheck.new()
		add_child(releases)
		releases.update_available.connect(func(tag:String): update_tag = tag)
		releases.check(version)
	print("Breakwater v",version," | ", RenderingServer.get_video_adapter_name()," | ",DisplayServer.window_get_size(), " | preset ",performance)

func init_view():
	var env := battle_env
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("48545c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("9abddb")
	env.ambient_light_energy = .56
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
	sun.light_color = Color("ffd7ae")
	sun.look_at(Vector3(.59,-1,.59))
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
	sun.light_energy = .64/PI if performance>0 else .64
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

func point(c: Vector2i) -> Vector3:
	return Vector3(c.x,0,c.y)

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
		if health<0:
			if c in props: props[c].hide()
			continue
		if prop_hp.get(c,-1)!=health:
			if c in props: props[c].queue_free()
			props[c] = piece(p.kind,c,p.axis,health,p.max_hp)
			prop_hp[c] = health
		props[c].show()

func sync_world():
	sync_props()
	fog.discover(sim)
	fallen.clear()
	var show_all:bool = screen=="benchmark"
	luggage.position = point(sim.case_cell)
	luggage.visible = sim.carrier==-1 and (show_all or sim.case_cell in sim.explored)
	controls.visible = show_all or sim.crane_cell in sim.explored
	freight.visible = show_all or sim.container_cells.any(func(c):return c in sim.explored)
	freight.position = point(sim.container_cells[0])+Vector3(1.5,0,.5)
	kit.lift(freight)
	for u in sim.units:
		var body := crew[u.id]
		shown_hp[u.id] = u.hp
		if u.hp<=0: fallen[u.id] = true
		body.position = point(u.pos)
		body.visible = u.team==0 or u.pos in sim.visible or show_all
	update_roof()
	refresh_commands()

func update_roof():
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
	Engine.max_fps = 60
	screen = "title"
	previous = "title"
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

func begin(loading := false):
	if loading:
		var f := FileAccess.open(save_path,FileAccess.READ)
		var data = f.get_var(false) if f else null
		if not valid_checkpoint(data):
			notify("The checkpoint could not be opened.")
			return
		if not sim.restore(data.battle):
			notify("This checkpoint is incompatible.")
			return
		radio.start(sim,data.get("radio"),true)
		selected = data.selected
		angle = data.angle
		zoom = data.zoom
		focus = data.focus
	else:
		sim.reset(randi())
		radio.start(sim)
		selected = 0
		zoom = 14.0
		angle = PI*.25
		focus = Vector3(10.9,0,23.7)
	goal = focus
	turn_goal = angle
	zoom_goal = zoom
	roof_override = false
	reset_playback()
	show()
	screen = "mission"
	previous = "pause"
	sync_world()
	camera_pose()
	if loading: settle_orders()
	sound.cue("start")
	if not loading: notify("Recover the case at Customs. Click the objective to locate it.")

func valid_checkpoint(data) -> bool:
	return data is Dictionary and data.get("version")==save_version and data.get("battle") is Dictionary and data.get("angle") is float and data.get("focus") is Vector3 and data.get("zoom") is float and data.get("selected") in [0,1,2,3]

func checkpoint():
	if not ready_for_orders():
		notify("Wait for your next order before saving.")
		return
	var f := FileAccess.open(save_path+".tmp",FileAccess.WRITE)
	if f:
		f.store_var({"version":save_version, "battle":sim.dump(), "radio":radio.history, "selected":selected,
			"angle":turn_goal, "zoom":zoom_goal, "focus":goal})
		f.flush()
		var ok := f.get_error()==OK
		f.close()
		if ok and DirAccess.rename_absolute(ProjectSettings.globalize_path(save_path+".tmp"), ProjectSettings.globalize_path(save_path))==OK:
			can_load = true
			notify("Checkpoint saved")
			return
	notify("Couldn't write checkpoint")

func reset_playback():
	hover = INVALID
	floor_hover = INVALID
	confirm_cell = INVALID
	forecast.clear()
	clear_cutaways()
	for u in sim.units:
		crew[u.id].rotation.y = INITIAL_HEADING[u.id] if u.team==0 else PI+.32
	queue.clear()
	current.clear()
	messages.clear()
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
	var dir := Vector3(sin(angle),.94,cos(angle)).normalized()
	camera.position = focus + dir*65.0
	camera.look_at(focus)
	camera.size = zoom
	if distant!=(zoom>=21.0):
		distant = zoom>=21.0
		for actor in crew: kit.set_distance(actor,zoom)

func pan(v: Vector2):
	var right := Vector3(cos(angle),0,-sin(angle))
	var down := Vector3(sin(angle),0,cos(angle))
	goal += (right*v.x+down*v.y*1.46)*zoom
	goal.x = clampf(goal.x,0,31)
	goal.z = clampf(goal.z,0,31)

func move_view(dt: float):
	if idle_view():
		fog.hide()
		return
	if screen=="mission":
		var axes := Vector2(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
		if axes.length()>0:
			pan(axes.normalized()*dt*.84)
		var weight := 1-exp(-dt*13)
		zoom = lerpf(zoom,zoom_goal,weight)
		focus = focus.lerp(goal,weight)
		angle = lerpf(angle,turn_goal,1-exp(-dt*10))
	camera_pose()
	gantry.visible = screen=="benchmark" or (controls.visible and zoom>20 and not Rect2i(18,5,13,11).has_point(hover))
	fog.track(self)

func select_unit(id: int,center := false):
	if id not in range(4) or sim.units[id].hp<=0: return
	selected = id
	mode = "move"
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
	var p := ray-dir*(ray.y/dir.y)
	var cell := Vector2i(roundi(p.x),roundi(p.z))
	return cell if sim._inside(cell) else INVALID

func tile_at(mouse:Vector2, ground_cell:Vector2i=INVALID) -> Vector2i:
	var cell := ground_cell if ground_cell!=INVALID else floor_at(mouse)
	if cell==INVALID or mode=="grenade": return cell
	var ray := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	# A standing model can sit several screen pixels above its own tile.
	if sim.unit_at(cell)==-1 or cell not in sim.visible:
		var closest := 1e8
		for u in sim.units:
			if not crew[u.id].visible or u.hp<=0: continue
			var px := project(point(u.pos)+Vector3.UP*.58)
			var delta := (mouse-px)*Vector2(1,.56)
			if delta.length()<hud.size.y/zoom*.345 and delta.length()<closest:
				closest = delta.length()
				cell = u.pos
		if closest<1e8: return cell
		# Test the upper part of nearby solid objects as well as their
		# footprint. The nearest visible face wins at every camera angle.
		if mode in ["move","attack"] or mode=="special" and sim.units[selected].role=="Engineer":
			var best := cell
			for x in range(cell.x-2,cell.x+3):
				for z in range(cell.y-2,cell.y+3):
					var at := Vector2i(x,z)
					if at not in sim.visible or not sim.props.has(at) or sim.props[at].hp<=0: continue
					var def:Dictionary = sim.props[at]
					# A visible wall in front of a legal move never steals
					# its click. Explicit targeting still hits the wall.
					if mode=="move" and cell in reachable and def.kind in ["wall","window"]: continue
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
	if not ready_for_orders() or screen!="mission" or hover==INVALID: return
	if hover not in reachable and mode!="grenade": return
	if hover not in sim.explored or floor_hover!=hover: return
	var toward_camera := camera.global_basis.z
	for x in range(hover.x-2,hover.x+3):
		for z in range(hover.y-2,hover.y+3):
			var c := Vector2i(x,z)
			if c==hover or prop_hp.get(c,-1)<=0 or not props[c].visible: continue
			var data:Dictionary = sim.props[c]
			if data.kind not in ["wall","window"]: continue
			var span := Vector3(1.86,1.64,1.08) if data.axis=="x" else Vector3(1.08,1.64,1.86)
			var bounds := AABB(point(c)-span*Vector3(.5,0,.5),span)
			if bounds.intersects_ray(point(hover),toward_camera)!=null:
				obscuring_walls[props[c].get_child(0)] = true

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
		if mode=="grenade" and (button.begins_with("badge") or button in ["waypoint","crane"]):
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
	if hover==last_hover and button==last_button: return
	if hover!=confirm_cell or mode!="grenade": confirm_cell = INVALID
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
			route = sim.path(selected,hover)
			forecast = sim.forecast(selected,hover)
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
		route = sim.path(selected,hover)
		forecast = sim.forecast(selected,hover)

func command(action: String,cell: Vector2i):
	if not ready_for_orders(): return
	var check: Dictionary = sim.preview(selected,action,cell)
	if not check.ok:
		confirm_cell = INVALID
		notify(check.text)
		sound.cue("deny")
		return
	if action=="grenade" and check.friendly and confirm_cell!=cell:
		confirm_cell = cell
		sound.cue("deny")
		hud.queue_redraw()
		return
	toast_time = 0
	mode = "move"
	enqueue(sim.act(selected,action,cell))

func enqueue(events: Array):
	queue.append_array(events)
	refresh_commands()
	if queue.is_empty():
		sync_world()
		if screen=="mission": radio.observe(sim)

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
	return sim.case_cell if sim.carrier<0 else Vector2i(24,0)

func handle(key: String):
	if key=="": return
	confirm_cell = INVALID
	if not key.begins_with("unit"): sound.cue("click")
	match key:
		"start": begin()
		"exit":
			save_settings()
			get_tree().quit()
		"view_update":
			if screen=="title" and update_tag!="":
				if OS.shell_open(ReleaseCheck.RELEASE_PAGE+update_tag)==OK:
					update_tag = ""
				else:
					notify("Couldn't open GitHub. Please try again.")
		"later": update_tag = ""
		"resume": screen = "mission"
		"title": title()
		"pause": screen = "pause"
		"checkpoint": checkpoint()
		"load": begin(true)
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
		"crane","waypoint":
			var cell: Vector2i = sim.crane_cell if key=="crane" else objective()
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
			elif key=="interact":
				var cell := nearest_action()
				if cell!=INVALID: command("interact",cell)
				else: notify("Move next to the case or crane, or board from a ferry tile.")
			elif sim.units[selected].ap<=0 and key in ["attack","special","grenade"]:
				notify("No AP remaining. Use Tab to change soldiers." if not sim.can_order(selected) else "Use Space for your free interaction.")
			elif key=="grenade" and sim.units[selected].grenades<=0:
				notify("No grenades remaining.")
			elif key=="special" and sim.units[selected].special_round==sim.round_no:
				notify("Ability already used this round.")
				set_mode("move")
			elif key in ["move","attack","special","grenade"]:
				set_mode(key if mode!=key else "move")
	hud.queue_redraw()

func _input(event: InputEvent):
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
				"title":
					if update_tag!="": handle("later")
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
				KEY_R: handle("special")
				KEY_SPACE: handle("interact")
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
	messages.append({"at":point(cell)+Vector3.UP*1.55,"text":label,"color":col,"age":0.0})

func animate_grenade(e:Dictionary,t:float):
	if e.has("played") or not e.get("visible_effect",false): return
	if t>=.74:
		e["played"] = true
		if e.has("token"): e.token.queue_free()
		ground.blast(point(e.cell))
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

func begin_event() -> void:
	current = queue.pop_front()
	var e := current
	var id: int = e.id
	var cell: Vector2i = e.cell
	elapsed = 0
	duration = .4
	if id>=0:
		var body := crew[id]
		body.visible = sim.units[id].team==0 or sim.units[id].pos in sim.visible or screen=="benchmark"
		if e.type=="move" and sim.units[id].team==1 and screen!="benchmark":
			body.visible = e.path.any(func(k): return k in sim.visible)
		if (not body.visible or e.type=="prop") and cell not in sim.visible and screen!="benchmark":
			duration = .012
			return
		if e.type in ["attack","special","interact","crane","grenade"] and body.position.distance_to(point(cell))>.1:
			body.look_at(point(cell))
		var px := project(point(cell))
		if body.visible and cell in sim.visible and not Rect2(hud.size*.14,hud.size*.72).has_point(px):
			goal = point(cell)
	if e.text!="" and e.type!="move" and (id<0 or crew[id].visible or e.type=="prop"):
		log_lines.push_front([e.text,clock])
		log_lines.resize(mini(log_lines.size(),3))
	match e.type:
		"move":
			duration = .16*(e.path.size()-1)
		"attack":
			duration = .48
		"grenade":
			duration = .79
			current["visible_effect"] = cell in sim.visible or screen=="benchmark"
		"hit":
			shown_hp[id] = maxi(0,shown_hp[id]-e.damage)
			popup(cell,"−"+str(e.damage),Color("ff886e"))
			sound.cue("hit",project(point(cell)),cell)
			duration = .24
		"down":
			duration = .46
		"prop":
			sync_props()
			ground.burst(point(cell))
			duration = .22
			sound.cue(Sound.MATERIAL.get(sim.props[cell].kind,"rubble"),project(point(cell)),cell)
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
		"notice": notify(e.text)
	duration = maxf(duration,.01)

func playback(dt: float):
	for u in sim.units:
		if not crew[u.id].visible or u.id==current.get("id",-1): continue
		var prone := fallen.has(u.id)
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
	if e.id>=0 and (crew[e.id].visible or e.type=="move" and duration>.012):
		var body := crew[e.id]
		match e.type:
			"move":
				var step: float = t*(e.path.size()-1)
				var i := mini(floori(step),e.path.size()-2)
				var start := point(e.path[i])
				var end := point(e.path[i+1])
				body.position = start.lerp(end,step-i)
				body.look_at(body.position+end-start)
				kit.pose(body,"walk",elapsed)
				var foot := floori(step+.001)
				if foot>e.get("foot",0) and (not quick or foot%2==1):
					e.foot = foot
					if e.path[foot] in sim.visible:
						sound.footstep(e.path[foot],project(body.position),foot)
				if sim.units[e.id].team==1 and screen!="benchmark":
					body.visible = e.path[i] in sim.visible or e.path[i+1] in sim.visible
			"attack":
				kit.pose(body,e.type,t,point(e.get("lean",Vector2i.ZERO)))
				if e.get("target_lean",Vector2i.ZERO)!=Vector2i.ZERO and crew[e.target].visible:
					kit.pose(crew[e.target],"peek",t,point(e.target_lean))
				if t>=.27 and not e.has("played"):
					e["played"] = true
					sound.cue("attack",project(body.position),Vector2i(roundi(body.position.x),roundi(body.position.z)))
					if not e.hit: popup(e.cell,"MISS",Color.WHITE)
			"hit","down","grenade": kit.pose(body,e.type,t)
			"interact","special","crane": kit.pose(body,"interact",t)
	if e.type=="grenade": animate_grenade(e,t)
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
	var dt := minf(.1,delta)
	sound.mix_harbor(dt, idle_view())
	clock += dt
	toast_time -= dt
	if screen=="benchmark":
		bench.tick(self,delta)
	elif screen=="mission":
		playback(dt*(2.2 if quick else 1.0))
		age_messages(dt)
		if screen=="mission": radio.tick(dt,sound)
	if not idle_view(): weather.tick(clock)
	move_view(dt)
	update_mouse(Vector2(-2000,-2000) if qa!="" else Vector2.INF)
	ground.show_range(self)
	animate_cutaways(dt)
	hud.queue_redraw()
	if qa!="": run_qa()

func age_messages(dt:float):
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
			goal = Vector3(12.35,0,27.35)
			focus = goal
			zoom = CLOSE_ZOOM
			zoom_goal = zoom
		43: capture("close")
		46:
			angle = PI*.25
			turn_goal = angle
			goal = Vector3(16,0,15)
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
		77: get_tree().quit()

func capture(which:String):
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if im.save_png(qa+"/"+which+".png")==OK: print("Captured ",which)
