extends RefCounted
## Shared pose library for the Breakwater skeleton. All coordinates below
## are in centimeters, in the same local space as modeling/cast.py.
const U := 1.0/143.0
const HEIGHT := {"scout":.978,"rifleman":1.041,"medic":.968,"engineer":1.016}
const TURN := {"scout":.17,"rifleman":-.24,"medic":-.1,"engineer":.28}
const SHAPE := {"scout":.88,"rifleman":1.12,"medic":.95,"engineer":1.09}

class Actor:
	var rig:Node3D
	var wall := Vector3.ZERO
	var destination := Vector3.ZERO
	var bones: Skeleton3D
	var indices: Dictionary
	var body: MeshInstance3D
	var meshes: Array
	var shadow: Node3D
	var height: float
	var turn: float
	var size: float
	var far := false
	var civilian := false
	var satchel := false
	var pack_depth := 28.6
	# X is the weight on bent knees, Y the weight against a high obstacle.
	var stance := Vector2.ZERO
	var resting := Vector2.ZERO
	var heading := 0.
	var shoulder := 1.

var scenes := {}
var cloth := ShaderMaterial.new()

func prepare(key:String):
	if scenes.has(key): return
	var scene:PackedScene = load("res://actors/"+key+".glb")
	var lite:PackedScene = load("res://actors/"+key+"_far.glb")
	var template := lite.instantiate()
	var simple:Mesh = template.get_node("Skeleton3D/uniform").mesh
	scenes[key] = [scene,simple]
	template.free()

func attach(root:Node3D,role:String,team:int,shadow:Node3D):
	var kind := role.to_lower()
	var key := ("blue_" if team==0 else "red_")+kind
	var dock := kind in ["gunman","lookout","buyer","broker","porter","shopper"]
	if dock:
		key = "dock_"+kind
		kind = "engineer" if kind in ["lookout","broker","porter"] else "medic"
	prepare(key)
	var obj:Node3D = scenes[key][0].instantiate()
	var a := Actor.new()
	a.rig = obj
	a.civilian = role in ["Porter","Shopper"]
	a.satchel = role=="Shopper"
	if dock: a.pack_depth = 13.
	a.bones = obj.get_node("Skeleton3D")
	a.body = obj.get_node("Skeleton3D/uniform")
	a.meshes = [a.body.mesh,scenes[key][1]]
	if cloth.shader==null:
		cloth.shader = preload("res://actors/linen.gdshader")
		cloth.set_shader_parameter("lamps",preload("res://harbor/lamps.gd").irradiance())
		cloth.set_shader_parameter("weave",a.body.mesh.surface_get_material(0).albedo_texture)
		var grain := FastNoiseLite.new()
		grain.seed = 3716
		grain.frequency = .047
		grain.fractal_octaves = 4
		var pattern := grain.get_seamless_image(256,256)
		pattern.generate_mipmaps()
		cloth.set_shader_parameter("wear",ImageTexture.create_from_image(pattern))
	a.body.material_override = cloth
	a.shadow = shadow
	a.height = HEIGHT[kind]
	a.turn = TURN[kind] if team==0 else -.13
	if a.civilian: a.turn = .14 if a.satchel else -.18
	a.size = SHAPE[kind]
	# A slightly larger AABB covers the extrema of the stride and down pose.
	a.body.custom_aabb = AABB(Vector3(-.65,-.08,-.87),Vector3(1.3,1.51,1.74))
	a.indices = {}
	for i in a.bones.get_bone_count():
		a.indices[a.bones.get_bone_name(i)] = i
	obj.scale = Vector3.ONE*a.height
	root.add_child(obj)
	root.set_meta(&"character",a)
	pose(root,"idle",.0)

func set_distance(root:Node3D,zoom:float):
	var a:Actor = root.get_meta(&"character")
	var far := zoom>=21.0
	if far!=a.far:
		a.far = far
		a.body.mesh = a.meshes[int(far)]

func set_cover(root:Node3D,level:int,normal:Vector3,side:float,snap:bool,contact:=Vector3.ZERO):
	var a:Actor = root.get_meta(&"character")
	a.resting = Vector2(float(level==1),float(level==2))
	a.shoulder = side
	if level==2:
		a.destination = contact
		if a.stance.y==0.: a.wall = contact
	if level>0 or normal!=Vector3.ZERO:
		# Local forward is -Z. Keep the pack toward the wall and scan its edge.
		var face := -normal if level==2 else normal
		a.heading = atan2(-face.x,-face.z)+(.19*side if level==2 else 0.)
	else:
		a.heading = root.rotation.y
	if snap:
		a.wall = contact
		a.stance = a.resting
		root.rotation.y = a.heading

func settle(root:Node3D,dt:float):
	var a:Actor = root.get_meta(&"character")
	a.stance = a.stance.move_toward(a.resting,dt*3.8)
	a.wall = a.wall.move_toward(a.destination,dt*3.)
	root.rotation.y = lerp_angle(root.rotation.y,a.heading,1.-exp(-12.*dt))

func rotation(a:Actor, name:String, rx:float, ry:=0., rz:=0.):
	a.bones.set_bone_pose_rotation(a.indices[name],Quaternion.from_euler(Vector3(rx,ry,rz)))

# Solve the upper and lower bones against an animated local-space end point.
# The pole controls the plane of the elbow or knee. Shorter reaches retain
# exactly the same link lengths, with no sliding or scaling at the joints.
func limb(a:Actor,first:String,second:String,goal:Vector3,pole:Vector3) -> Quaternion:
	var i:int = a.indices[first]
	var j:int = a.indices[second]
	var base := a.bones.get_bone_rest(j).origin
	var tip := a.bones.get_bone_rest(j+1).origin
	var l1 := base.length()
	var l2 := tip.length()
	var dist := clampf(goal.length(),absf(l1-l2)+.0001,l1+l2-.0001)
	var aim := goal.normalized()
	var advance := (l1*l1+dist*dist-l2*l2)*.5/dist
	var orth := (pole-aim*aim.dot(pole)).normalized()
	var elbow := aim*advance+orth*sqrt(maxf(.0,l1*l1-advance*advance))
	var q1 := Quaternion(base.normalized(),elbow.normalized())
	var q2 := Quaternion(tip.normalized(),(q1.inverse()*(aim*dist-elbow)).normalized())
	a.bones.set_bone_pose_rotation(i,q1)
	a.bones.set_bone_pose_rotation(j,q2)
	return (q1*q2).normalized()

func pose(root:Node3D,anim:String,t:float,peek:=Vector3.ZERO,stride:=1.):
	var a:Actor = root.get_meta(&"character")
	var walking := anim=="walk"
	var phase := t*TAU/.32 if walking else 0.
	var gait := sin(phase)*stride
	var idle := anim=="idle" or anim=="hero"
	var breathe := sin(t*2.25+a.turn) if idle else 0.
	var focus := smoothstep(0,.27,t)*(1.-smoothstep(.59,1.,t)) if anim=="attack" else 0.
	# Shift weight into a side opening without sliding the planted foot or
	# changing the unit's logical position, selection ring or vision.
	var side_step := root.basis.inverse()*peek*(sin(PI*t) if anim=="peek" else focus)
	var windup := smoothstep(.0,.21,t)*(1.-smoothstep(.21,.4,t)) if anim=="grenade" else 0.
	var release := smoothstep(.21,.41,t)*(1.-smoothstep(.41,.81,t)) if anim=="grenade" else 0.
	var jolt := smoothstep(.27,.337,t)*(1.-smoothstep(.337,.62,t)) if anim=="attack" else 0.
	var shock := smoothstep(0.,.16,t)*(1.-smoothstep(.16,.98,t)) if anim=="hit" else 0.
	var force := root.basis.inverse()*peek*shock
	var use := smoothstep(0,.33,t)*(1.-smoothstep(.65,1.,t)) if anim=="interact" else 0.
	var fall := smoothstep(.05,.91,t) if anim=="down" else 0.
	var stagger := sin(PI*fall)
	var travel := stride if walking else 0.
	if walking:
		# A reaction shot can interrupt this walk before the next sync.
		a.resting = Vector2.ZERO
		a.stance = a.stance.limit_length(1.-smoothstep(0.,.072,t))
		a.heading = root.rotation.y
	var ready := (1.-focus)*(1.-fall)*(1.-windup-release)*(1.-use)
	var crouch := a.stance.x*ready
	var back := a.stance.y*ready
	var scan := back*a.shoulder
	var lean := a.turn*(1.0 if anim=="hero" else .65)*(1.-focus)
	var breath_turn := sin(t*1.03+a.turn*4)*.069 if idle else 0.
	var turn := lean-.16*gait-.33*focus+.41*windup-.32*release+.33*scan
	var hip_yaw := -.43*turn-.07*gait
	var hip_roll := -.025*gait-.09*stagger-.12*force.x
	var hip := Quaternion.from_euler(Vector3(-1.49*fall,hip_yaw,hip_roll))
	var guard := 1.-travel
	# Civilians shelter their shoulders and bring their feet together.
	# Use the same planted walk, fall and cover solutions for every role.
	var rest := guard*ready*(1.-back)*(1.-crouch)
	var civilian_rest := rest if a.civilian else 0.
	var hips_height := lerpf(86.5+guard*(-3.2-9.*a.turn-5.*focus)-19*use-6*shock+travel*(-3.3-cos(phase*2-2.1)*3.7),13.,fall)
	hips_height += (5.9+7.*a.turn)*civilian_rest
	var hip_offset := Vector3(a.turn*11.+3.8*gait+guard*breathe*.63,hips_height-35.*crouch-9.*back,-use*4+5.*crouch+26.*back)+side_step*55.
	a.bones.set_bone_pose_position(a.indices.hips,(hip_offset+force*11.)*U)
	a.bones.set_bone_pose_rotation(a.indices.hips,hip)
	rotation(a,"spine",-.063-guard*(.11+.21*a.turn)-.152*travel-.29*use+.11*shock+.23*side_step.z-.13*release-.22*crouch+.19*back+.076*civilian_rest,.46*turn,.12*stagger-.48*side_step.x)
	rotation(a,"chest",-.023-.011*breathe+.155*jolt+.28*force.z-.22*use,.54*turn+.22*shock,-.082*turn-.25*force.x)
	rotation(a,"neck",.047+guard*.082+.087*travel-.086*focus-.11*civilian_rest-.18*side_step.z+.16*crouch-.08*back,-turn*.24+.24*scan,.25*side_step.x)
	rotation(a,"head",.016+.023*breathe+.23*shock-.31*use+.068*travel,-turn*.30+breath_turn+.49*scan,-.2*shock+.1*stagger)
	# Fit the pack flap (cast.py) to the surface after solving the spine.
	# Slide the planted rig as a whole. The gameplay anchor never moves.
	a.rig.position = Vector3.ZERO
	if back>0. and a.wall!=Vector3.ZERO:
		var toward := root.basis.inverse()*a.wall.normalized()
		var chest := a.bones.get_bone_global_pose(a.indices.chest)
		var pack := (chest*(Vector3(0,1,a.pack_depth)*U))*a.height
		var contact := a.wall.length()-pack.dot(toward)-.012
		var aligned := smoothstep(.48,.94,toward.z)
		a.rig.position = toward*clampf(contact,0.,.61)*back*aligned
	a.shadow.rotation.y = -root.rotation.y
	a.shadow.scale = Vector3(.9,1.,1.+fall*.8)
	# Hand targets track a shared carry bone, including when the character
	# looks to the side. The free hand reaches out during interactions.
	var offset := Vector3(-3.*focus,focus*13.-4*use+1.4*travel*cos(phase*2)+6.*crouch+4.*back+3.*jolt,-5*focus+9*jolt+1.7*gait)
	# Keep the low ready individual to each soldier. This fades out
	# before aiming so the barrel still follows the original shot line.
	offset.y += (3.-a.turn*6.)*rest
	var carried := Quaternion.from_euler(Vector3(.0,focus*1.57+.23+.24*turn,-.30*a.size-(.07+a.turn*.31)*rest+.52*focus-.24*use-.56*fall+.26*crouch+.55*back))
	a.bones.set_bone_pose_position(a.indices.carry,(Vector3(0,-2,-24)+offset)*U)
	a.bones.set_bone_pose_rotation(a.indices.carry,carried)
	for side in ["L","R"]:
		var s := -1. if side=="L" else 1.
		var shoulder := Quaternion.from_euler(Vector3(-.05*use,.065*gait,s*(.035*breathe+.075*focus)))
		a.bones.set_bone_pose_rotation(a.indices["shoulder_"+side],shoulder)
		var hand := Vector3(0,122,-24)+offset+carried*Vector3(s*10,-2,2)
		if a.civilian:
			hand = Vector3(s*24,89+travel*16,-9+s*gait*24)
			if a.satchel and side=="L":
				hand = hand.lerp(Vector3(-4,131,-17),civilian_rest)
		if side=="L": hand=hand.lerp(Vector3(-13,104,-42),use)
		if side=="R":
			hand = hand.lerp(Vector3(33,169,11),windup).lerp(Vector3(21,158,-48),release)
		var reach := shoulder.inverse()*(hand-Vector3(s*10,143,0))-Vector3(s*10,-1,0)
		var arm := limb(a,"arm_"+side,"fore_"+side,reach*U,Vector3(s*.32,-1,.84))
		var wrist := carried
		if a.civilian and not (a.satchel and side=="L"):
			wrist = Quaternion.from_euler(Vector3(-1.2,.1*s,-s*.12))
		a.bones.set_bone_pose_rotation(a.indices["hand_"+side],arm.inverse()*shoulder.inverse()*wrist)
		if fall>0.:
			rotation(a,"thigh_"+side,.23+stagger*.7,-.15*s,.17*s)
			rotation(a,"calf_"+side,-.31-.96*stagger)
			rotation(a,"foot_"+side,.05+.28*stagger,0,.3*s)
			continue
		var ankle := Vector3(s*(17*a.size+use*3+6.*crouch+3.*back),9,s*(15.+a.turn*24.+12.*crouch)+back*11.)
		ankle = ankle.lerp(Vector3(s*12,9,s*(6.+a.turn*16.)),civilian_rest)
		if s*side_step.x>0.: ankle+=side_step*68.
		var lift := 0.
		if walking:
			var at := fposmod(phase/TAU+(.5 if s<0. else .0),1.)
			var swing := clampf((at-.345)/.655,0.,1.)
			# Translate one tile every 0.16s. The planted foot travels back
			# ~98cm during stance, then recovers through a bent-knee arc.
			lift = sin(swing*PI)
			var z := lerpf(-47.,47.,at/.345) if at<.345 else 47*cos(swing*PI)+7*sin(swing*TAU)
			var foot := Vector3(s*10,9.+lift*(24.+sin(swing*TAU)*8.)+maxf(z-31,0.)*.55,z)
			ankle = ankle.lerp(foot,travel)
			lift *= travel
		var target := hip.inverse()*(ankle-hip_offset)-Vector3(s*9,0,0)
		var bend := limb(a,"thigh_"+side,"calf_"+side,target*U,Vector3(s*(.14+.43*crouch),0,-1))
		var flat := Quaternion.from_euler(Vector3(-.72*lift,-.12*s,.0))
		a.bones.set_bone_pose_rotation(a.indices["foot_"+side],bend.inverse()*hip.inverse()*flat)
