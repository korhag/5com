extends RefCounted
## Time actual frame intervals with a monotonic clock. The engine's delta is
## smoothed/clamped, which could otherwise hide the very stalls we're testing.

const Sim := preload("res://sim.gd")
const WARMUP := 2.0
const FILE := "user://benchmark.json"
const BREAKABLES := [
	[Vector2i(8,22), Vector2i(11,22), Vector2i(12,21)],
	[Vector2i(7,13), Vector2i(8,13), Vector2i(10,13)],
	[Vector2i(22,13), Vector2i(24,12), Vector2i(27,14)]
]

const EXCHANGE_PROPS := [
	[Vector2i(25,22),Vector2i(30,24),Vector2i(32,28)],
	[Vector2i(43,41),Vector2i(44,39),Vector2i(46,42)],
	[Vector2i(58,32),Vector2i(63,31),Vector2i(68,28)]
]

var elapsed := 0.0
var seconds := 600.0
var fps := 0.0
var result := ""
var warming := true
var hitches := 0
var passed := false
var saved := false
var _intervals := PackedFloat64Array()
var _start_us := 0
var _last_us := 0
var _sample_us := 0
var _fps_frames := 0
var _phase := -1
var _ai_time := 0.0
var _ai_steps := 0
var _bursts := 0
var _ai = Sim.new()

func start(game, duration: float) -> void:
	elapsed = 0.0
	seconds = duration
	fps = 0.0
	result = ""
	warming = true
	hitches = 0
	passed = false
	saved = false
	_intervals.clear()
	_fps_frames = 0
	_phase = -1
	_ai_steps = 0
	_bursts = 0
	_ai_time = 0.0
	_ai = preload("res://exchange.gd").new() if game.sim.exchange else Sim.new()
	for node in game.crew:
		node.visible = true
	_start_us = Time.get_ticks_usec()
	_last_us = _start_us
	_sample_us = _start_us

func tick(game, _delta: float) -> void:
	var now := Time.get_ticks_usec()
	var t := (now - _start_us) * 0.000001
	if warming and t >= WARMUP:
		warming = false
		_start_us = now
		_sample_us = now
		_fps_frames = 0
		_ai_steps = 0
		_bursts = 0
		_phase = -1
		_ai_time = 0.0
		t = 0.0
		_ai.reset()
	elif not warming:
		var ms := (now - _last_us) * 0.001
		elapsed = t
		_intervals.append(ms)
		if ms > 50:
			hitches += 1
		if elapsed >= seconds:
			_finish(game)
			return
	_last_us = now
	_fps_frames += 1
	if now - _sample_us >= 500000:
		fps = 1000000.0 * _fps_frames / (now - _sample_us)
		_sample_us = now
		_fps_frames = 0
	_stage(game, t)

func _stage(game, t: float) -> void:
	# Repeating flyover from the market, over customs to the container yard.
	# The widest framing coincides with active debris and animated soldiers.
	var orbit := t * TAU / 18.0
	game.focus = Vector3(15.0 - 6.0 * sin(orbit), 0, 15.0 + 6.0 * cos(orbit))
	if game.sim.exchange:
		game.focus = Vector3(47.-20.*sin(orbit),0,33.+11.*cos(orbit*2.))
	game.zoom = 27.0 + 11.0 * cos(orbit * 2.0)
	game.angle = PI * 0.25 + orbit
	var shuttle := 0.5 - 0.5 * cos(orbit * 2.0)
	game.freight.position = Vector3(game.sim.bay_a+1.5+4.0*smoothstep(.25,.75,shuttle),
			1.5 * sin(PI * shuttle),game.sim.bay_z+.5)
	game.kit.lift(game.freight)
	for u in game.sim.units:
		var body: Node3D = game.crew[u.id]
		if u.id < 4:
			var k: float = fmod(t * 0.65 + u.id * 0.25, 2.0)
			body.position = game.point(u.pos) + Vector3.RIGHT * (1.0 - absf(1.0 - k))
			body.rotation.y = -PI * 0.5 if k < 1.0 else PI * 0.5
			game.kit.pose(body, "walk", t + u.id)
		else:
			var phase: float = fmod(t + u.id * .24, 3.0)
			game.kit.pose(body, "attack" if phase < 1.0 else "idle", phase)
	var stage := floori(t * 2.0)
	if stage != _phase:
		_phase = stage
		var sets := EXCHANGE_PROPS if game.sim.exchange else BREAKABLES
		var group:Array = sets[floori(t / 2.0) % sets.size()]
		for cell in group:
			var prop: Dictionary = game.sim.props[cell]
			prop.hp = [prop.max_hp, 1, 0, prop.max_hp][stage % 4]
			if stage % 4 == 2:
				game.ground.burst(game.point(cell))
				_bursts += 1
		game.sync_props()
	# Keep a separate seeded encounter running to include genuine decision
	# and pathfinding cost without removing any of the rendered actors.
	if t >= _ai_time:
		_ai_time = t + 0.25
		if _ai.outcome != "":
			_ai.reset()
		if _ai.team == 0:
			_ai.moves(0)
			_ai.end_turn()
		_ai.ai_step()
		_ai_steps += 1

func _percentile(p: float) -> float:
	return _intervals[maxi(0, ceili(_intervals.size() * p) - 1)]

func _finish(game) -> void:
	_intervals.sort()
	fps = _intervals.size() / elapsed
	var p95 := _percentile(.95)
	var p99 := _percentile(.99)
	result = "%.1f FPS    /    P95 %.1f ms    /    P99 %.1f ms" % [fps,p95,p99]
	passed = fps >= 60 and p95 <= 1000.0 / 60 and p99 <= 25.0 and hitches == 0
	var size := DisplayServer.window_get_size()
	var scale: float = game.get_viewport().scaling_3d_scale
	var report := {
		"timestamp_utc":Time.get_datetime_string_from_system(true),
		"duration_s":elapsed, "warmup_s":WARMUP, "frames":_intervals.size(),
		"fps":fps, "median_ms":_percentile(.5), "p95_ms":p95, "p99_ms":p99,
		"max_ms":_intervals[-1], "frames_over_50ms":hitches, "met_frame_budget":passed,
		"cpu":OS.get_processor_name(), "gpu":RenderingServer.get_video_adapter_name(),
		"display":DisplayServer.get_name(), "vsync_mode":DisplayServer.window_get_vsync_mode(),
		"build":"debug" if OS.is_debug_build() else "release",
		"preset":["performance","balanced","high"][game.performance],
		"window_px":[size.x,size.y], "requested_3d_scale":scale,
		"ai_steps":_ai_steps, "destruction_effects":_bursts,
	}
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report, "  "))
		file.flush()
		saved = file.get_error() == OK
		file.close()
	print("Breakwater benchmark: ", JSON.stringify(report))
	if saved:
		print("Report: ", ProjectSettings.globalize_path(FILE))
	else:
		push_warning("Could not write " + FILE)
	game.screen = "results"
	if game.auto_quit:
		game.finish_game()
