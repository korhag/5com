extends ColorRect
## Only the mission-sized texture changes when the squad moves. Mist scrolls on
## the GPU. Native-resolution markers are composited above this layer.
var fx := ShaderMaterial.new()
var data := Image.create(32,32,false,Image.FORMAT_R8)
var mask := ImageTexture.create_from_image(data)

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.shader = preload("res://fog.gdshader")
	fx.set_shader_parameter("knowledge",mask)
	var n := FastNoiseLite.new()
	n.frequency = .04
	n.fractal_octaves = 4
	fx.set_shader_parameter("vapor",ImageTexture.create_from_image(n.get_seamless_image(128,128)))
	material = fx

func discover(sim,upstairs:=false):
	if data.get_width()!=sim.extent:
		data = Image.create(sim.extent,sim.extent,false,Image.FORMAT_R8)
		mask.set_image(data)
	data.fill(Color.BLACK)
	var layout = preload("res://layout.gd")
	for cell in sim.explored:
		if layout.upstairs(cell)!=upstairs: continue
		data.set_pixelv(layout.footprint(cell),Color(.48,0,0))
	for cell in sim.visible:
		if layout.upstairs(cell)!=upstairs: continue
		data.set_pixelv(layout.footprint(cell),Color.WHITE)
	mask.update(data)

func track(game):
	visible = game.screen in ["mission","defeat","victory","pause","help","benchmark"] or (game.screen=="settings" and game.previous=="pause")
	if not visible: return
	var span_x:Vector2 = Vector2(cos(game.angle),-sin(game.angle))*game.zoom*size.aspect()
	var span_y:Vector2 = Vector2(sin(game.angle),cos(game.angle))*game.zoom*sqrt(.94*.94+1.0)/.94
	# Intersect the camera centre ray with the active floor during a climb.
	var center := Vector2(game.focus.x,game.focus.z)
	var height:float = game.Layout.RISE if game.upper_view else 0.
	center += span_y.normalized()*((height-game.focus.y)/.94)
	fx.set_shader_parameter("corner",center-(span_x+span_y)*.5)
	var ray := Vector2(game.weather.strike.x,game.weather.strike.z).normalized()
	fx.set_shader_parameter("storm",Vector3(ray.dot(span_x.normalized()),ray.dot(span_y.normalized()),game.weather.flash))
	fx.set_shader_parameter("across",span_x)
	fx.set_shader_parameter("down",span_y)
