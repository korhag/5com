extends RefCounted
## One-use area action. The exact set of visible cells in the preview
## also drives the AI and the committed action.

const REACH := 5
const DAMAGE := 2
const COVER_DAMAGE := 1


static func distribute(sim, seed_value: int) -> void:
	# Loadouts must not advance the RNG used for combat or the game's effects.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value ^ 0x52ACA53
	var pool: Array[int] = []
	for u in sim.units:
		u.grenades = 1 if u.team == 0 else 0
		if u.team == 1:
			pool.append(u.id)
	for i in mini(pool.size(), rng.randi_range(1, 2)):
		var pick: int = pool.pop_at(rng.randi_range(0, pool.size()-1))
		sim.units[pick].grenades = 1


static func _footprint(sim, cell: Vector2i, origin: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(cell.y-1, cell.y+2):
		for x in range(cell.x-1, cell.x+2):
			var p := Vector2i(x,y)
			if not sim._inside(p) or not sim._clear(cell,p):
				continue
			# An opaque center can itself take damage but cannot relay the
			# effect to an unseen tile on the other side of the object.
			if sim._opaque(cell) and p != cell and not sim._clear(origin,p):
				continue
			cells.append(p)
	return cells


static func preview(sim, id: int, cell: Vector2i) -> Dictionary:
	var u: Dictionary = sim.units[id]
	if u.grenades <= 0:
		return sim._no("No grenades left")
	if u.ap <= 0:
		return sim._no("No actions available")
	if not sim._inside(cell) or (u.team == 0 and not sim.visible.has(cell)):
		return sim._no("Choose a visible tile")
	if u.pos.distance_squared_to(cell) > sim.throw_range*sim.throw_range:
		return sim._no("Out of range • %d tiles" % sim.throw_range)
	if not sim._sees(u.pos,cell):
		return sim._no("View obstructed")
	var info: Dictionary = sim._final_order(u,"Grenade",0,DAMAGE)
	var area: Array[Vector2i] = []
	var victims: Array[int] = []
	var objects: Array[Vector2i] = []
	var friendly := false
	for p in _footprint(sim,cell,u.pos):
		var seen: bool = sim.visible.has(p) if u.team == 0 else sim._sees(u.pos,p)
		if not seen:
			continue
		var index: int = sim.unit_at(p)
		if index >= 0 and sim.units[index].team == u.team:
			friendly = true
		area.append(p)
		if index >= 0:
			victims.append(index)
		if sim._has_prop(p):
			objects.append(p)
	info.merge({"area":area, "victims":victims, "objects":objects, "friendly":friendly})
	return info


static func resolve(sim, id: int, cell: Vector2i, info: Dictionary, events: Array) -> void:
	var u: Dictionary = sim.units[id]
	u.grenades -= 1
	events.append(sim._event("grenade",id,cell,"%s • Grenade" % sim.label_for(u)))
	# Apply the original footprint once, before fog or cover can change it.
	var damaged := {}
	for p in info.area:
		var index: int = sim.unit_at(p)
		if index >= 0:
			sim._hurt(index,info.damage,events)
		if not sim._has_prop(p):
			continue
		var prop: Dictionary = sim.props[p]
		var base: Vector2i = prop.other if prop.get("trailing",false) else p
		if not damaged.has(base):
			damaged[base] = true
			sim._damage_prop(id,base,COVER_DAMAGE,events)


static func choose(sim, id: int) -> Vector2i:
	var u: Dictionary = sim.units[id]
	if u.grenades <= 0 or u.ap <= 0:
		return sim.INVALID
	# Bound the search to tiles around personally visible contacts. Skip
	# low-value casts, and never choose an area that includes any ally.
	var tested := {}
	var best: Vector2i = sim.INVALID
	var best_score := 1
	for contact in sim.units:
		if contact.team == u.team or contact.hp <= 0:
			continue
		if u.pos.distance_squared_to(contact.pos) > sim.VIEW*sim.VIEW or not sim._sees(u.pos,contact.pos):
			continue
		for offset in [Vector2i.ZERO] + sim.DIRECTIONS:
			var center: Vector2i = contact.pos + offset
			if tested.has(center):
				continue
			tested[center] = true
			var offer := preview(sim,id,center)
			if not offer.ok or offer.friendly:
				continue
			var score := 0
			for victim in offer.victims:
				score += 2 if sim.units[victim].hp <= DAMAGE else 1
			if score > best_score:
				best_score = score
				best = center
	return best
