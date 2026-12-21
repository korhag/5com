extends Node3D
## Mist at the horizon and a few slowly drifting plumes on the outskirts.
## All tactical information is drawn above the weather.
var plumes: Array[MeshInstance3D] = []
var rng := RandomNumberGenerator.new()
var next_storm := 0.
var thunder_at := INF
var light_at := -10.
var flash := 0.
var gust := 0.
var drift := 0.
var sky:Environment
const NIGHT := .175
const MOON := .225
const MOON_RAY := Vector3(.59,-1.,.59)
var strike := Vector3(-1.,-.82,.33)
var key:DirectionalLight3D

func illuminate():
	# One shadow caster in every phase. A low, raking strike silhouettes
	# rooflines and throws the shadows across the moonlit side of the street.
	if not key: return
	key.light_color = Color("8dbcfa").lerp(Color("d6eaff"),flash)
	key.light_energy = (MOON+1.46*flash)/(PI if key.shadow_enabled else 1.)
	key.look_at(strike if flash>.025 else MOON_RAY)

var sources := [Vector3(9.75,1.25,-2.86),Vector3(34,1.3,15.71),Vector3(-7,2.1,22),Vector3(22.73,2.4,-4.21)]
func configure(main:Environment):
	sky = main
	rng.randomize()
	next_storm = rng.randf_range(11.,21.)
	sky.ambient_light_energy = NIGHT
	main.adjustment_enabled = true
	main.adjustment_saturation = .94
	main.adjustment_contrast = 1.025
	main.adjustment_brightness = 1.0
	var cover := FastNoiseLite.new()
	cover.frequency = .035
	cover.fractal_octaves = 4
	var smoke := StandardMaterial3D.new()
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke.billboard_keep_scale = true
	smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var im := Image.create(64,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var n := cover.get_noise_2d(x*4,y*4)
			var fade := 1-smoothstep(.06,.53,Vector2(x-32,y-32).length()/64.0+n*.14)
			im.set_pixel(x,y,Color(.125,.153,.17,fade*(.34+n*.25)))
	im.generate_mipmaps()
	smoke.albedo_texture = ImageTexture.create_from_image(im)
	var card := QuadMesh.new()
	card.material = smoke
	for i in sources.size()*6:
		var q := MeshInstance3D.new()
		q.mesh = card
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		plumes.append(q)

func tick(t:float,dt:float,menu:bool,sound):
	# These clocks are independent of orders, playback speed and simulation rolls.
	if not visible:
		# Sealed interiors have no storm lighting, smoke or thunder.
		if flash>0.:
			flash = 0.
			sky.ambient_light_energy = NIGHT
			illuminate()
		thunder_at = INF
		light_at = -10.
		next_storm = maxf(next_storm,t+11.)
		return
	gust = .5+.32*sin(t*.56)+.18*sin(t*1.77)
	drift += dt*(.105+.18*gust)
	if t>=next_storm:
		light_at = t
		strike = Vector3(-1.12,-.86,.38).rotated(Vector3.UP,rng.randf_range(-.58,1.24))
		thunder_at = t+rng.randf_range(1.7,3.9)
		next_storm = t+rng.randf_range(38.,82.)
	if t>=thunder_at:
		sound.cue("thunder")
		thunder_at = INF
	var elapsed := t-light_at
	# A hard leading edge, a much softer return pulse and a long blue tail.
	var old := flash
	var stroke := smoothstep(.012,.065,elapsed)*(1.-smoothstep(.13,.279,elapsed))
	var echo := smoothstep(.24,.39,elapsed)*(1.-smoothstep(.39,.74,elapsed))
	var tail := smoothstep(.04,.16,elapsed)*(1.-smoothstep(.19,1.23,elapsed))
	flash = minf(1.,.89*stroke+.19*echo+.14*tail)
	if old!=flash:
		sky.ambient_light_energy = NIGHT+.34*flash
		illuminate()
	if menu: return
	for i in plumes.size():
		var k := floori(i/6.)
		var age := fmod(float(i)*.166667+t*.094+k*.27,1.)
		var offset := Vector3(age*age*6+.3*sin(age*9+k),age*7,age*.6)
		var s := (1.0+5*age)*(1.0-smoothstep(.72,1.,age))
		plumes[i].position = sources[k]+offset
		plumes[i].scale = Vector3.ONE*maxf(.01,s)
