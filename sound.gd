extends Node
## Players are reused. Sample choice and pitch never consume a simulation roll.
const BANK = preload("res://audio/bank.gd").GROUPS
const LAYERS = {"thunder":[preload("res://audio/roll_a.wav"),preload("res://audio/roll_b.wav")],
	"report":[preload("res://audio/report.wav")],"strike":[preload("res://audio/strike.wav")],
	"whizz":[preload("res://audio/whizz.wav")]}
const UI = ["open_radio","end_radio","click","turn","start","deny","restore"]
const ROOM = "Port interior"
var interiors := {}
var hall := Rect2i(6,7,7,6)
const LEVEL_DB = {"open_radio":-15,"end_radio":-18,"attack":-5,"grenade":-5,"stone":-16,"board":-15,"steel":-17,
	"gear":-26,"hit":-9,"wood":-8,"metal":-8,"glass":-9,"rubble":-9,
	"report":-9,"strike":-10,"whizz":-10,"scream":-11,
	"crane":-9,"click":-18,"turn":-16,"start":-14,"deny":-16,"restore":-15,"thunder":-8}
const MATERIAL = {"car":"metal","window":"glass","fence":"metal","wall":"rubble","stall":"wood","crate":"wood"}
var levels := {"music":80,"ambient":80,"effects":80,"interface":80}
var channels: Array[AudioStreamPlayer2D] = []
var index := 0
var muted := false
var ambience: AudioStreamPlayer
var rain: AudioStreamPlayer
var music: AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var last := {}
var owns_bus := false

var squelch := {}

func radio_noise(frames:int) -> AudioStreamWAV:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(frames*2)
	var low := 0.
	var high := 0.
	for i in frames:
		var noise := rng.randf_range(-1.,1.)
		low += (noise-low)*.15
		high += (noise-high)*.51
		var t := float(i)/frames
		var gate := minf(1.,t*90.)*(1.-smoothstep(.64,1.,t))
		data.encode_s16(i*2,int((high-low+.09*sin(i*.21)*exp(-12*t))*gate*23500))
	sample.data = data
	return sample

# Short voiced cry with a sliding pitch, vibrato, breath and two vowel peaks.
func distress() -> AudioStreamWAV:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(30870)
	var phase := 0.
	for i in 15435:
		var t := i/22050.
		var hz := 335.+253.*smoothstep(0.,.14,t)-192.*smoothstep(.22,.67,t)+12.*sin(44.*t)
		phase += TAU*hz/22050.
		var envelope := smoothstep(0.,.07,t)*(1.-smoothstep(.28,.69,t))
		var voice := .29*sin(phase)+.37*sin(2*phase)+.17*sin(3*phase)+.11*sin(5*phase)
		data.encode_s16(i*2,int((voice+rng.randf_range(-.06,.06))*envelope*22600))
	sample.data = data
	return sample

func _ready():
	if DisplayServer.get_name()=="headless": return
	if AudioServer.get_bus_index(ROOM)<0:
		var bus := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(bus,ROOM)
		var room := AudioEffectReverb.new()
		room.room_size = .44
		room.damping = .64
		room.wet = .15
		AudioServer.add_bus_effect(bus,room)
		owns_bus = true
	squelch = {"open_radio":radio_noise(4500),"end_radio":radio_noise(2100),"scream":distress()}
	ambience = loop_track(preload("res://audio/quayside.wav"))
	rain = loop_track(preload("res://audio/rain.wav"))
	music = loop_track(preload("res://audio/last_light.wav"))
	for i in 16:
		var p := AudioStreamPlayer2D.new()
		add_child(p)
		p.panning_strength = .72
		channels.append(p)

func _exit_tree():
	var bus := AudioServer.get_bus_index(ROOM)
	if owns_bus and bus>0: AudioServer.remove_bus(bus)

func loop_track(track:AudioStreamWAV) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	track.loop_mode = AudioStreamWAV.LOOP_FORWARD
	track.loop_end = roundi(track.get_length()*track.mix_rate)
	player.stream = track
	player.volume_db = -65.0
	add_child(player)
	return player

func mix_harbor(dt:float,menu:bool,sheltered:=false):
	if not ambience or muted: return
	mix_loop(ambience,"ambient",-20 if menu else -34 if sheltered else -15,dt)
	mix_loop(rain,"ambient",-16 if menu else -32 if sheltered else -12,dt)
	mix_loop(music,"music",-12 if menu else -20,dt)

func mix_loop(player:AudioStreamPlayer,group:String,base:float,dt:float):
	if levels[group]==0:
		player.volume_db = -80
	else:
		player.volume_db = move_toward(player.volume_db,base+linear_to_db(levels[group]/80.),40*dt)

func variant(key:String) -> AudioStreamWAV:
	var clips:Array = LAYERS[key] if key in LAYERS else BANK[key]
	var count:int = clips.size()
	var next := rng.randi_range(0,count-1)
	if count>1 and last.get(key)==next: next = (next+1)%count
	last[key] = next
	return clips[next]

func cue(key:String, screen_point:=Vector2.INF, cell:=Vector2i(-1,-1)):
	if muted or channels.is_empty(): return
	var group := "interface" if key in UI else "effects"
	if key=="thunder": group = "ambient"
	if levels[group]==0: return
	var player := channels[index]
	index = (index+1)%channels.size()
	var center := get_viewport().get_visible_rect().size*.5
	player.position = center if screen_point==Vector2.INF else screen_point.clamp(-center,3*center)
	player.max_distance = center.x*3.
	player.bus = ROOM if hall.has_point(cell) or cell in interiors else "Master"
	player.stream = squelch[key] if key in squelch else variant(key)
	player.volume_db = LEVEL_DB[key]+linear_to_db(levels[group]/100.)
	player.pitch_scale = rng.randf_range(.97,1.03) if key in UI or key in ["attack","grenade"] else rng.randf_range(.86,1.04)
	player.set_meta("group",group)
	player.play()

func footstep(cell:Vector2i, at:Vector2, step:int):
	var surface := "stone"
	if Rect2i(6,7,7,6).has_point(cell) or Rect2i(23,0,4,1).has_point(cell): surface = "board"
	elif Rect2i(20,12,2,3).has_point(cell): surface = "steel"
	cue(surface,at,cell)
	if step%2==1: cue("gear",at,cell)

func set_level(group:String, value:int):
	var before:int = levels[group]
	levels[group] = clampi(value,0,100)
	for player in channels:
		if not player.playing or player.get_meta("group","")!=group: continue
		if levels[group]==0: player.stop()
		elif before>0: player.volume_db += linear_to_db(float(levels[group])/before)

func set_mute(value:bool):
	muted = value
	if ambience:
		# Start only after settings load. Release the playbacks while muted.
		for player in [ambience,music,rain]:
			if muted and player.playing:
				player.set_meta(&"resume_time",player.get_playback_position())
				player.stop()
			elif not muted and not player.playing:
				player.play(player.get_meta(&"resume_time",0.0))
	if muted:
		for player in channels: player.stop()
