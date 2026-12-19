extends Node3D
## Mist at the horizon and a few slowly drifting plumes on the outskirts.
## All tactical information is drawn above the weather.
var plumes: Array[MeshInstance3D] = []
var sources := [Vector3(9.75,1.25,-2.86),Vector3(34,1.3,15.71),Vector3(-7,2.1,22),Vector3(22.73,2.4,-4.21)]
func configure(main:Environment):
	main.adjustment_enabled = true
	main.adjustment_saturation = .85
	main.adjustment_contrast = 1.06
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

func tick(t:float):
	for i in plumes.size():
		var k := floori(i/6.)
		var age := fmod(float(i)*.166667+t*.094+k*.27,1.)
		var offset := Vector3(age*age*6+.3*sin(age*9+k),age*7,age*.6)
		var s := (1.0+5*age)*(1.0-smoothstep(.72,1.,age))
		plumes[i].position = sources[k]+offset
		plumes[i].scale = Vector3.ONE*maxf(.01,s)
