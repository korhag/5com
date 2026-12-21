extends SceneTree
## Check game-only loadouts, visibility, action costs and feedback.
const Sim = preload("res://sim.gd")
const Abilities = preload("res://abilities.gd")
const Ground = preload("res://ground.gd")
const Sound = preload("res://sound.gd")
var checks := 0
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL • ",label)

func run():
	loadouts()
	player_action()
	objects()
	ai()
	await effects()
	print("Area ability checks: %d, failures: %d" % [checks,failures])
	quit(1 if failures else 0)

func loadouts():
	var sim := Sim.new()
	var sizes := {}
	var choices := {}
	for seed_value in 24:
		sim.reset(seed_value)
		var expected := RandomNumberGenerator.new()
		expected.seed = seed_value
		check(sim.dump().rng == expected.state, "loadouts do not perturb combat RNG")
		var all_equipped := true
		var selected := []
		for u in sim.units:
			if u.team==0:
				all_equipped = all_equipped and u.grenades==1
			elif u.grenades==1:
				selected.append(u.id)
		check(all_equipped and selected.size() in [1,2],"balanced loadout")
		sizes[selected.size()] = true
		choices[str(selected)] = true
		var snapshot := sim.dump()
		Abilities.distribute(sim,seed_value)
		check(snapshot==sim.dump(),"reproducible loadout")
	check(sizes.size()==2 and choices.size()>3, "mission variation")

func player_action():
	var sim := Sim.new()
	var center := Vector2i(11,24)
	sim.units[1].pos = Vector2i(12,25)
	sim.units[4].pos = Vector2i(11,25)
	sim._refresh()
	var original := sim.dump()
	check(not sim.preview(0,"grenade",Vector2i(9,9)).ok,"unknown tile unavailable")
	check(not sim.preview(0,"grenade",Vector2i(11,20)).ok,"range enforced")
	check(sim.preview(0,"grenade",sim.units[0].pos).friendly,"self counts as friendly")
	var offer := sim.preview(0,"grenade",center)
	check(offer.ok and offer.cost==2 and offer.ends_turn and offer.damage==2 and offer.friendly,"cost and warning")
	check(offer.victims.size()==2 and 1 in offer.victims and 4 in offer.victims,"visible units")
	check(Vector2i(10,24) in offer.objects and offer.area.size()==9,"area and cover")
	check(sim.dump()==original,"hover preserves state")
	var events := sim.act(0,"grenade",center)
	check(events[0].type=="grenade" and events[0].cell==center,"event order")
	check(sim.units[0].finished and sim.units[0].ap==0 and sim.units[0].grenades==0,"one use ends the soldier's turn")
	check(sim.units[1].hp==7 and sim.units[4].hp==4 and sim.units[0].hp==8,"both teams affected once")
	check(sim.props[Vector2i(10,24)].hp==1,"cover weakened")
	var saved := sim.dump()
	check(sim.act(0,"grenade",center).is_empty() and sim.dump()==saved,"spent inventory rejects actions")
	var restored := Sim.new()
	check(restored.restore(bytes_to_var(var_to_bytes(saved))) and restored.dump()==saved,"inventory survives checkpoint")
	var bad := saved.duplicate(true)
	bad.units[1].grenades = 2
	check(not restored.restore(bad) and restored.dump()==saved,"corrupt inventory rejected")
	var legacy := saved.duplicate(true)
	legacy.version = 1
	for u in legacy.units:
		u.erase("grenades")
		u.reserve = false
		u.erase("reactions")
		u.erase("finished")
	check(restored.restore(legacy) and restored.units.all(func(u): return u.grenades==0),"legacy save starts empty")

func objects():
	var sim := Sim.new()
	sim.units[0].pos = Vector2i(16,23)
	sim._refresh()
	var events := sim.act(0,"grenade",Vector2i(16,21))
	check(sim.props[Vector2i(15,21)].hp==1 and sim.props[Vector2i(15,22)].hp==1,"both halves share one hit")
	check(events.filter(func(e):return e.type=="prop").size()==1,"one vehicle effect")
	sim.reset()
	for i in [1,2,3]: sim.units[i].hp = 0
	sim.units[0].pos = Vector2i(0,1)
	sim._refresh()
	check(sim.preview(0,"grenade",Vector2i(0,0)).area.size()==4,"board edge")
	# A solid center cannot relay the effect through a wall.
	sim.units[0].pos = Vector2i(8,14)
	sim.units[4].pos = Vector2i(8,12)
	sim._refresh()
	var offer := sim.preview(0,"grenade",Vector2i(8,13))
	check(offer.ok and 4 not in offer.victims and Vector2i(8,12) not in offer.area,"wall blocks far side")
	sim.act(0,"grenade",Vector2i(8,13))
	check(sim.units[4].hp==6 and sim.props[Vector2i(8,13)].hp==1,"damage agrees with preview")
	sim.reset()
	sim.units[0].pos = Vector2i(0,3)
	sim.units[4].pos = Vector2i(1,1)
	sim._refresh()
	sim.visible.erase(Vector2i(1,1))
	var hidden := sim.preview(0,"grenade",Vector2i(1,2))
	check(4 not in hidden.victims and Vector2i(1,1) not in hidden.area,"no hidden contacts in preview")
	sim.act(0,"grenade",Vector2i(1,2))
	check(sim.units[4].hp==6,"no effect beyond the indicated footprint")

func ai():
	var sim := Sim.new()
	for i in [2,3]: sim.units[i].hp = 0
	sim.units[4].pos = Vector2i(12,22)
	sim.units[4].grenades = 1
	sim.units[5].pos = Vector2i(12,26)
	sim._refresh()
	sim.end_turn()
	check(Abilities.choose(sim,4)==sim.INVALID,"AI avoids friendly effects")
	sim.units[5].pos = Vector2i(6,16)
	sim.visible.clear()
	var choice := Abilities.choose(sim,4)
	check(choice!=sim.INVALID,"AI perception independent of player fog")
	var events := sim.ai_step()
	check(events.any(func(e):return e.type=="grenade") and sim.units[4].grenades==0,"AI can spend ability")
	check(Abilities.choose(sim,4)==sim.INVALID,"AI cannot spend twice")

func effects():
	var ground := Ground.new()
	root.add_child(ground)
	ground.blast(Vector3.ZERO)
	check(ground.effects.get_child_count()==15,"debris, smoke and flash")
	ground.clear_fx()
	await process_frame
	check(ground.effects.get_child_count()==0,"effects can be cleared on restart")
	ground.free()
	var audio := Sound.new()
	var wav := audio.variant("grenade")
	check(wav.get_length()>.8 and wav.data.size()>0,"impact sample")
	for key in Sound.BANK:
		var first := audio.variant(key)
		check(first.get_length()>0 and key in Sound.LEVEL_DB,"sample and gain for "+key)
		if Sound.BANK[key].size()>1:
			check(audio.variant(key)!=first,"no immediate repeat for "+key)
	audio.free()

func _process(_dt):
	if Engine.get_process_frames()>60: quit(1)
	return false
