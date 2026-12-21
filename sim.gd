extends RefCounted
## Breakwater's simulation. All decisions live in tile space, independent of
## rendering and animation. Inputs either fail without mutation or return the
## ordered events needed to display the completed action.

const Abilities = preload("res://abilities.gd")
const SIZE := 32
const STRIDE := 5
const SPRINT := 9
const RANGE := 8
const VIEW := 9
const PATROLS := [[4,5,6],[7,8,9]]
const CUSTOMS := Vector2i(9,9)
const DIRECTIONS := [
	Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
	Vector2i(1,-1), Vector2i(1,1), Vector2i(-1,1), Vector2i(-1,-1)
]
const INVALID := Vector2i(-1, -1)
const UNSEEN := Vector2i(-2, -2)
const OPAQUE_TYPES := ["wall", "car"]
enum Sight { CLEAR, UNCERTAIN, BLOCKED }

var extent := SIZE
var view_radius := VIEW
var weapon_range := RANGE
var throw_range := Abilities.REACH
var exchange := false
var structures := {}
var bay_a := 21
var bay_b := 25
var bay_z := 9
var units: Array = []
var props: Dictionary = {}
var visible: Dictionary = {}
var explored: Dictionary = {}
# Last seen state, not the state of a prop damaged behind the fog.
var observed_hp: Dictionary = {}
var round_no := 1
var team := 0
var outcome := ""
var case_cell := CUSTOMS
var carrier := -1
var crane_cell := Vector2i(20, 13)
var container_cells: Array = []
var exits: Array = []

var _rng := RandomNumberGenerator.new()
var _frontier: Dictionary = {}
var _rays: Dictionary = {}
var _sight: Dictionary = {}
var _occluders: Dictionary = {}
var _view_offsets: Array[Vector2i] = []
var _last_contact := INVALID
var patrol_contacts := [INVALID,INVALID]
var marks := [-1,-1]
var alarm := false
var _crane_round := 0

func _init() -> void:
	reset()

func reset(seed_value: int = 42) -> void:
	if _view_offsets.is_empty():
		for z in range(-view_radius,view_radius+1):
			for x in range(-view_radius,view_radius+1):
				var p := Vector2i(x,z)
				if p.length_squared() <= view_radius*view_radius:
					_view_offsets.append(p)
	_rng.seed = seed_value
	team = 0
	round_no = 1
	outcome = ""
	_last_contact = INVALID
	patrol_contacts = [INVALID,INVALID]
	marks = [-1,-1]
	alarm = false
	_crane_round = 0
	carrier = -1
	case_cell = CUSTOMS
	exits = []
	for x in range(23, 27):
		exits.append(Vector2i(x, 0))
	container_cells = _bay(bay_a)
	props = {}
	units = []
	visible = {}
	explored = {}
	observed_hp = {}
	_build_port()
	_place_units()
	Abilities.distribute(self, seed_value)
	_refresh(true)

func _place_units() -> void:
	_spawn("Mina", "Scout", 0, 11, 26, 8)
	_spawn("Arda", "Rifleman", 0, 13, 26, 9)
	_spawn("Nora", "Medic", 0, 11, 28, 8)
	_spawn("Cem", "Engineer", 0, 13, 28, 9)
	_spawn("Rook", "Rifleman", 1, 10, 20, 6)
	_spawn("Finch", "Scout", 1, 11, 19, 5)
	_spawn("Ash", "Rifleman", 1, 10, 17, 6)
	_spawn("Pike", "Medic", 1, 18, 7, 5)
	_spawn("Sable", "Engineer", 1, 20, 7, 6)
	_spawn("Gale", "Rifleman", 1, 20, 5, 6)

func _spawn(label: String, role: String, side: int, x: int, z: int, health: int) -> void:
	units.append({
		"id": units.size(), "name": label, "role": role, "team": side,
		"pos": Vector2i(x, z), "max_hp": health, "hp": health,
		"ap": 2 if side == team else 0, "finished": false, "reactions": 0, "special_round": 0,
	})

func _prop(kind: String, x: int, z: int, axis := "x") -> void:
	var cell := Vector2i(x, z)
	var hp := 1 if kind in ["window", "fence"] else 2
	var piece := {"kind":kind, "hp":hp, "max_hp":hp, "axis":axis}
	props[cell] = piece
	if kind == "car":
		var tail := cell + (Vector2i.RIGHT if axis == "x" else Vector2i.DOWN)
		piece["other"] = tail
		var rear := piece.duplicate()
		rear["other"] = cell
		rear["trailing"] = true
		props[tail] = rear

func _build_port() -> void:
	# Customs has a street entrance, a market entrance and a back door.
	for x in range(5, 14):
		if x != 6:
			_prop("window" if x in [9, 11] else "wall", x, 6)
		if x != 9:
			_prop("window" if x in [7, 11] else "wall", x, 13)
	for z in range(7, 13):
		_prop("window" if z in [8, 11] else "wall", 5, z, "z")
		if z != 10:
			_prop("window" if z in [8, 12] else "wall", 13, z, "z")
	for p in [Vector2i(7,8), Vector2i(7,11), Vector2i(10,11), Vector2i(12,7)]:
		_prop("crate", p.x, p.y)
	# Staggered market lanes, leaving a clear approach from the south.
	for p in [Vector2i(3,17), Vector2i(4,17), Vector2i(8,17), Vector2i(12,17),
			Vector2i(6,19), Vector2i(7,19), Vector2i(10,19), Vector2i(13,20),
			Vector2i(3,22), Vector2i(7,22), Vector2i(8,22), Vector2i(11,22),
			Vector2i(13,23), Vector2i(4,24)]:
		_prop("stall", p.x, p.y)
	for p in [Vector2i(4,18), Vector2i(9,18), Vector2i(5,20), Vector2i(9,20),
			Vector2i(14,19), Vector2i(4,22), Vector2i(12,21), Vector2i(6,24),
			Vector2i(10,24), Vector2i(13,24), Vector2i(8,15), Vector2i(13,15),
			Vector2i(4,12), Vector2i(11,4), Vector2i(14,5), Vector2i(14,9),
			Vector2i(5,29), Vector2i(18,29), Vector2i(20,29), Vector2i(26,24)]:
		_prop("crate", p.x, p.y)
	for z in [16,17,18,20,21,22,23,24]:
		_prop("fence", 2, z, "z")
	for x in [3,4,5,6,11,12,13,14]:
		_prop("fence", x, 15)
	_prop("car", 15, 21, "z")
	_prop("car", 18, 15, "z")
	_prop("car", 15, 11, "z")
	_prop("car", 18, 5, "z")
	_prop("car", 5, 25)
	_prop("car", 21, 28)
	# Two empty bays, bounded by stock and fences. The crane changes
	# which side of this yard offers passage to the ferry.
	for z in [8,9,10,12,14,15,17,18,19,20]:
		_prop("fence", 19, z, "z")
	for x in [20,21,22,25,26,27,28,29]:
		_prop("fence", x, 21)
	for p in [Vector2i(20,9), Vector2i(20,10), Vector2i(29,9), Vector2i(29,10),
			Vector2i(21,7), Vector2i(22,7), Vector2i(27,6), Vector2i(28,6),
			Vector2i(22,13), Vector2i(24,12), Vector2i(27,14), Vector2i(28,14),
			Vector2i(28,15), Vector2i(25,17), Vector2i(24,17), Vector2i(21,18),
			Vector2i(21,19), Vector2i(27,19), Vector2i(25,3), Vector2i(21,3),
			Vector2i(28,2), Vector2i(29,2), Vector2i(18,3), Vector2i(19,3)]:
		_prop("crate", p.x, p.y)

func _bay(x0: int) -> Array:
	if crane_cell==INVALID: return []
	var cells := []
	for z in [bay_z, bay_z+1]:
		for x in range(x0, x0+4):
			cells.append(Vector2i(x, z))
	return cells

func _next_bay() -> Array:
	return _bay(bay_b if container_cells[0].x == bay_a else bay_a)

func _inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < extent and cell.y >= 0 and cell.y < extent

func _distance(a: Vector2i, b: Vector2i) -> int:
	var diff := (a - b).abs()
	return maxi(diff.x, diff.y)

func unit_at(cell: Vector2i) -> int:
	for u in units:
		if u.hp > 0 and u.pos == cell:
			return u.id
	return -1

func _has_prop(cell: Vector2i) -> bool:
	return props.has(cell) and props[cell].hp > 0

func _solid(cell: Vector2i) -> bool:
	return cell in structures or _has_prop(cell) or cell in container_cells

func _opaque(cell: Vector2i) -> bool:
	return _occluders.has(cell)

func _known_solid(cell: Vector2i) -> bool:
	# The map layout is fixed. A new hole in an unseen obstacle does not
	# become a shortcut in the movement preview until someone sees it.
	if team == 0 and not visible.has(cell) and props.has(cell):
		return observed_hp.get(cell, props[cell].max_hp) > 0
	return _solid(cell)

func _protection(cell: Vector2i, memory := false) -> int:
	if memory and not explored.has(cell):
		return -1
	if cell in structures or cell in container_cells:
		return 2
	if not (_known_solid(cell) if memory else _has_prop(cell)):
		return 0
	return 2 if props[cell].kind in ["car", "wall", "window"] else 1

func cover(target: Vector2i, origin: Vector2i, memory := false) -> int:
	var diff := origin - target
	var shield := 0
	if diff.x != 0 and absi(diff.x) * 2 >= absi(diff.y):
		shield = _protection(target + Vector2i(signi(diff.x), 0), memory)
	if diff.y != 0 and absi(diff.y) * 2 >= absi(diff.x):
		var other := _protection(target + Vector2i(0, signi(diff.y)), memory)
		if (other < 0 or shield < 0) and maxi(shield,other) < 2:
			return -1
		shield = maxi(shield, other)
	return shield

# Precompute offsets on a center-to-center ray. A diagonal passing exactly
# through a corner is blocked if both touching squares are opaque.
func _ray(delta: Vector2i) -> Array:
	if _rays.has(delta):
		return _rays[delta]
	var sx := Vector2i(signi(delta.x), 0)
	var sy := Vector2i(0, signi(delta.y))
	var p := Vector2i.ZERO
	var offsets := []
	while p != delta:
		var balance := (2*absi(p.x)+1)*absi(delta.y) - (2*absi(p.y)+1)*absi(delta.x)
		if balance == 0:
			offsets.append([p + sx, p + sy])
			p += sx + sy
		elif balance < 0:
			p += sx
		else:
			p += sy
		if p != delta:
			offsets.append(p)
	_rays[delta] = offsets
	return offsets

# The ordered values of Sight let a ray pass either side of a corner (min)
# while every consecutive tile on the ray must be clear (max).
func _sight_at(p: Vector2i, memory: bool) -> int:
	if memory and not visible.has(p):
		if not explored.has(p):
			return Sight.UNCERTAIN
		if props.has(p):
			return Sight.BLOCKED if _known_solid(p) and props[p].kind in OPAQUE_TYPES else Sight.CLEAR
	return Sight.BLOCKED if _opaque(p) else Sight.CLEAR

func _trace(from: Vector2i, to: Vector2i, memory: bool) -> int:
	# Actual sight casts thousands of rays per refresh. It has no unknown
	# state, so check the cached blockers directly, including corner pairs.
	if not memory:
		return Sight.CLEAR if _clear(from,to) else Sight.BLOCKED
	var state := Sight.CLEAR
	for offset in _ray(to - from):
		var step: int
		if offset is Array:
			step = mini(_sight_at(from + offset[0], memory), _sight_at(from + offset[1], memory))
		else:
			step = _sight_at(from + offset, memory)
		if step == Sight.BLOCKED:
			return Sight.BLOCKED
		if step == Sight.UNCERTAIN:
			state = Sight.UNCERTAIN
	return state

func _clear(from: Vector2i, to: Vector2i) -> bool:
	for offset in _ray(to-from):
		if offset is Array:
			if _occluders.has(from+offset[0]) and _occluders.has(from+offset[1]): return false
		elif _occluders.has(from+offset):
			return false
	return true

# Only an immediate solid edge can offer a side opening. Never chain
# offsets, extend the range, change occupancy or inspect hidden units.
func _viewpoint(pos: Vector2i, target: Vector2i, memory := false) -> Vector2i:
	var state := _trace(pos, target, memory)
	if state == Sight.CLEAR:
		return pos
	if state == Sight.UNCERTAIN:
		return UNSEEN
	var delta := target - pos
	if absi(delta.x) == absi(delta.y):
		return INVALID
	var front := Vector2i(signi(delta.x), 0) if absi(delta.x) > absi(delta.y) else Vector2i(0, signi(delta.y))
	var barrier := _sight_at(pos + front, memory)
	if barrier != Sight.BLOCKED:
		return UNSEEN if barrier == Sight.UNCERTAIN else INVALID
	var alternative := INVALID
	for sign_value in [1, -1]:
		var side: Vector2i = pos + Vector2i(-front.y, front.x)*sign_value
		if not _inside(side):
			continue
		var gap := side + front
		if memory:
			if not explored.has(side) or not explored.has(gap):
				alternative = UNSEEN
				continue
			if _known_solid(side) or _known_solid(gap):
				continue
		elif _solid(side) or _solid(gap):
			continue
		var through := _trace(side, target, memory)
		if through == Sight.CLEAR:
			return side
		if through == Sight.UNCERTAIN:
			alternative = UNSEEN
	return alternative

func _sees(pos: Vector2i, p: Vector2i) -> bool:
	if _viewpoint(pos,p) != INVALID:
		return true
	# Looking down the length of a building, the center of a solid wall
	# segment may be hidden by the next segment. Its near face is still
	# visible. Only reveal the wall itself, never anything behind it.
	if not _has_prop(p) or props[p].kind not in ["wall", "window"]:
		return false
	var offset := (pos-p).sign()
	if props[p].axis == "x":
		offset.x = 0
	else:
		offset.y = 0
	if offset == Vector2i.ZERO:
		return false
	var face := p + offset
	return not _opaque(face) and _clear(pos, face)

func _remember(p: Vector2i) -> void:
	explored[p] = true
	if props.has(p):
		var piece: Dictionary = props[p]
		observed_hp[p] = piece.hp
		if piece.has("other"):
			observed_hp[piece.other] = piece.hp

func _observe_passage(pos: Vector2i) -> void:
	# Most cells along a route overlap the previous step's view. Only
	# trace rays for new terrain and previously seen objects that changed.
	for offset in _view_offsets:
		var p := pos + offset
		if explored.has(p) and (not props.has(p) or observed_hp.get(p) == props[p].hp):
			continue
		if _inside(p) and _sees(pos,p):
			_remember(p)

func _refresh(terrain_changed := false) -> void:
	_frontier.clear()
	visible = {}
	if terrain_changed:
		_sight.clear()
		_occluders = structures.duplicate()
		for p in container_cells:
			_occluders[p] = true
		for p in props:
			if props[p].kind in OPAQUE_TYPES and props[p].hp > 0:
				_occluders[p] = true
	for u in units:
		if u.team != 0 or u.hp <= 0:
			continue
		var pos: Vector2i = u.pos
		if not _sight.has(u.id) or _sight[u.id].pos != pos:
			var cells := {}
			for offset in _view_offsets:
				var p := pos + offset
				if _inside(p) and _sees(pos,p):
					cells[p] = true
					_remember(p)
			_sight[u.id] = {"pos":pos, "cells":cells}
		visible.merge(_sight[u.id].cells)
	# A moving defender can expose an edge even when no observer moved.
	# Keep these contacts out of the terrain cache.
	for enemy in units:
		if enemy.team!=1 or enemy.hp<=0 or enemy.pos in visible: continue
		for ally in units:
			if ally.team!=0 or ally.hp<=0: continue
			var contact := _attack_from(ally.pos,enemy.pos,false,view_radius)
			if contact.chance>0:
				visible[enemy.pos] = true
				_remember(enemy.pos)
				break

# All eight directions use a single step. The same BFS parents power the
# path preview and the committed move, including its reaction checkpoints.
func _reach(id: int) -> Dictionary:
	if _frontier.has(id):
		return _frontier[id]
	var u: Dictionary = units[id]
	var start: Vector2i = u.pos
	var limit: int = STRIDE * u.ap
	if u.role == "Scout" and u.special_round != round_no and u.ap > 0:
		limit = maxi(limit, SPRINT)
	var occupied := {}
	for other in units:
		if other.hp > 0 and (team == 1 or other.team == 0 or visible.has(other.pos)):
			occupied[other.pos] = true
	var field := _walk_field(start,limit,occupied,team==0)
	var cost := {}
	for tile in field.steps:
		var n:int = field.steps[tile]
		if n>0 and n<=STRIDE*u.ap: cost[tile] = 1 if n<=STRIDE else 2
	field.cost = cost
	_frontier[id] = field
	return field

func _walk_field(start:Vector2i,limit:int,occupied:Dictionary,memory:bool,visible_only:=false) -> Dictionary:
	var queue := [start]
	var steps := {start:0}
	var parents := {}
	var cursor := 0
	while cursor < queue.size():
		var p: Vector2i = queue[cursor]
		cursor += 1
		var n: int = steps[p] + 1
		if n > limit:
			continue
		for d in DIRECTIONS:
			var q: Vector2i = p + d
			if not _inside(q) or steps.has(q) or occupied.has(q) or (visible_only and q not in visible):
				continue
			if (_known_solid(q) if memory else _solid(q)): continue
			if d.x and d.y:
				var a := Vector2i(p.x,q.y)
				var b := Vector2i(q.x,p.y)
				if memory:
					if _known_solid(a) or _known_solid(b): continue
				elif _solid(a) or _solid(b): continue
			steps[q] = n
			parents[q] = p
			queue.append(q)
	return {"steps":steps,"parents":parents}

func _active(id: int) -> bool:
	return (outcome == "" and id >= 0 and id < units.size() and
			units[id].team == team and units[id].hp > 0 and not units[id].finished)

func _can_act(id: int) -> bool:
	return _active(id) and units[id].ap > 0

# Paid commands still require AP. Only an interaction that is legal here and
# now can keep an exhausted soldier in the order rotation.
func interaction_cell(id: int) -> Vector2i:
	if team != 0 or not _active(id):
		return INVALID
	for cell in [case_cell, units[id].pos, crane_cell]:
		if preview(id, "interact", cell).ok:
			return cell
	return INVALID

func can_order(id: int) -> bool:
	return _can_act(id) or interaction_cell(id) != INVALID

func moves(id: int) -> Dictionary:
	return _reach(id).cost if _can_act(id) else {}

func sprint_moves(id: int) -> Dictionary:
	var result := {}
	if not _can_act(id) or units[id].role != "Scout" or units[id].special_round == round_no:
		return result
	var steps: Dictionary = _reach(id).steps
	for cell in steps:
		if steps[cell] > 0 and steps[cell] <= SPRINT:
			result[cell] = 1
	return result

func path(id: int, cell: Vector2i, _action:="move", _direct:=false) -> Array:
	if not _can_act(id):
		return []
	return _path_to(_reach(id).parents,cell)

func _path_to(parents:Dictionary,cell:Vector2i) -> Array:
	if not parents.has(cell):
		return []
	var result := [cell]
	while parents.has(cell):
		cell = parents[cell]
		result.push_front(cell)
	return result

func _no(reason: String) -> Dictionary:
	return {"ok":false, "cost":0, "chance":0, "damage":0, "text":reason}

func _yes(label: String, cost: int, chance := 0, damage := 0) -> Dictionary:
	return {"ok":true, "cost":cost, "chance":chance, "damage":damage, "text":label}

# Zero AP after moving still permits a free pickup or extraction. A finishing
# order closes even those choices. Preview and commit share this distinction.
func _final_order(u: Dictionary, label: String, chance := 0, damage := 0) -> Dictionary:
	var info := _yes(label,u.ap,chance,damage)
	info.ends_turn = true
	return info

func _in_range(a: Vector2i, b: Vector2i, radius: int) -> bool:
	return a.distance_squared_to(b) <= radius*radius and _clear(a, b)

func _attack_from(origin: Vector2i, target: Vector2i, memory := false, radius := -1, prop := false) -> Dictionary:
	if radius<0: radius = weapon_range
	var result := {"chance":0, "text":"Out of range", "lean":Vector2i.ZERO, "cover":0, "flanked":false, "target_lean":Vector2i.ZERO}
	if origin.distance_squared_to(target) > radius*radius:
		return result
	var eye := _viewpoint(origin, target, memory)
	if eye == INVALID or eye == UNSEEN:
		# A unit can be seen through its own opening. Never combine two
		# offsets, extend range or let a prop lean around a corner.
		var reverse := INVALID if prop else _viewpoint(target,origin,memory)
		if reverse == INVALID or reverse == UNSEEN:
			result.text = "Unknown" if eye==UNSEEN or reverse==UNSEEN else "Blocked"
			return result
		result.target_lean = reverse-target
		eye = origin
	var shield := 0 if prop else cover(target, eye, memory)
	if result.target_lean!=Vector2i.ZERO: shield = 2
	if shield < 0:
		result.text = "Unknown"
		return result
	result.lean = eye - origin
	result.cover = shield
	# A completely open tile isn't a flank. Never infer a hidden piece
	# of cover from the battlefield when showing squad information.
	if not prop and shield==0:
		for i in 4:
			var neighbor:Vector2i = target + DIRECTIONS[i]
			if _inside(neighbor) and _protection(neighbor,memory or team==0)>0:
				result.flanked = true
				break
	result.chance = 100 if prop else clampi(98 - 4*_distance(origin, target) - shield*20, 15, 95)
	result.text = str(result.chance) + "%"
	return result

# No hypothetical movement, visibility refresh, or random rolls. The HUD
# passes the hovered move or sprint destination, including final-AP moves.
func forecast(id: int, destination: Vector2i) -> Dictionary:
	var results := {}
	if team != 0 or not _can_act(id) or not explored.has(destination):
		return results
	for enemy in units:
		if enemy.team == 1 and enemy.pos in visible and enemy.hp > 0:
			results[enemy.id] = _attack_from(destination, enemy.pos, true)
	return results

func _damage(id: int) -> int:
	return 3 if units[id].team == 0 else 2

# Only show danger the squad can actually know about. Inspect each step,
# since the end of a move can be safe even when its path crosses a lane.
func first_exposure(route:Array) -> Vector2i:
	for step in range(1,route.size()):
		var tile:Vector2i = route[step]
		if tile not in visible: continue
		for watcher in units:
			if watcher.team==0 or watcher.reactions==0 or watcher.hp<=0 or watcher.pos not in visible: continue
			if _attack_from(watcher.pos,tile,true).chance>0: return tile
	return INVALID

func hostile(a:Dictionary,b:Dictionary) -> bool:
	return a.team!=b.team

func _step_taken(_u:Dictionary,_previous:Vector2i,_events:Array) -> void:
	pass

func _overwatch(u:Dictionary) -> Dictionary:
	var count := 2 if u.id==1 and u.ap==2 else 1
	var order := _final_order(u,"Double Overwatch" if count==2 else "Overwatch")
	order.reactions = count
	return order

func preview(id: int, action: String, cell: Vector2i) -> Dictionary:
	if not _active(id) or (units[id].ap == 0 and action != "interact"):
		return _no("No actions available")
	if not _inside(cell):
		return _no("Outside the mission area")
	var u: Dictionary = units[id]
	var dist := _distance(u.pos, cell)
	var other := unit_at(cell) if team == 1 or visible.has(cell) else -1
	match action:
		"overwatch":
			if cell!=u.pos: return _no("Choose the soldier's position")
			return _overwatch(u)
		"grenade":
			return Abilities.preview(self,id,cell)
		"move":
			if _known_solid(cell) or other != -1:
				return _no("Tile occupied")
			var cost: int = _reach(id).cost.get(cell, 0)
			if not cost:
				return _no("Too far or unreachable")
			return _yes("Move" if cost == 1 else "Dash", cost)
		"attack":
			if team == 0 and not visible.has(cell):
				return _no("Out of sight")
			if not _has_prop(cell) and (other < 0 or not hostile(u,units[other])):
				return _no("Choose an enemy or destructible cover")
			var result := _attack_from(u.pos, cell, false, weapon_range, other < 0)
			if result.chance == 0:
				return _no(result.text)
			var offer: Dictionary
			if other >= 0:
				var shield: String = "flanked" if result.flanked else ["exposed", "half cover", "full cover"][result.cover]
				offer = _final_order(u,"%s • %s" % [label_for(units[other]), shield],result.chance,_damage(id))
				offer.target_lean = result.target_lean
				offer.cover = result.cover
				offer.flanked = result.flanked
			else:
				var label := "Break" if props[cell].hp == 1 else "Damage"
				offer = _final_order(u,"%s %s" % [label, props[cell].kind],100,1)
			offer.lean = result.lean
			return offer
		"special":
			if u.special_round == round_no:
				return _no("Ability used this turn")
			match u.role:
				"Scout":
					if dist == 0 or _reach(id).steps.get(cell, SPRINT+1) > SPRINT:
						return _no("Sprint • choose a tile within 9 steps")
					return _yes("Sprint", 1)
				"Rifleman":
					if cell != u.pos:
						return _no("Select self to reserve a reaction")
					return _overwatch(u)
				"Medic":
					if other < 0 or units[other].team != team or not _in_range(u.pos, cell, 2):
						return _no("Choose an ally within 2 tiles")
					var amount := mini(4, units[other].max_hp - units[other].hp)
					if amount <= 0:
						return _no("Already at full health")
					return _yes("Heal %s • +%d HP" % [label_for(units[other]), amount], 1)
				"Engineer":
					if not _has_prop(cell) or not _in_range(u.pos, cell, 4):
						return _no("Choose destructible cover within 4 tiles")
					return _yes("Clear %s" % props[cell].kind, 1, 100, props[cell].hp)
		"interact":
			if team != 0:
				return _no("Squad only")
			if cell == case_cell and carrier == -1:
				if dist > 1 or not _clear(u.pos, cell):
					return _no("Move next to the case")
				return _yes("Recover the case", 0)
			if cell in exits:
				if carrier != id:
					return _no("The case carrier must extract")
				if u.pos not in exits:
					return _no("Stand on an exit tile")
				return _yes("Board the ferry", 0)
			if dist > 1 or not _clear(u.pos, cell):
				return _no("Move next to the objective")
			if cell == crane_cell:
				if u.ap < 1:
					return _no("Crane requires 1 AP")
				if _crane_round == round_no:
					return _no("Crane used this turn")
				for p in _next_bay():
					if (visible.has(p) and unit_at(p) >= 0) or (carrier == -1 and p == case_cell):
						return _no("Destination bay occupied")
				return _yes("Shift the container", 1)
			return _no("Select case, crane or exit")
	return _no("Unknown action")

func label_for(unit:Dictionary) -> String:
	return unit.role if unit.team==1 else unit.name

func _event(kind: String, id: int, cell: Vector2i, label: String) -> Dictionary:
	return {"type":kind, "id":id, "cell":cell, "text":label}

func act(id: int, action: String, cell: Vector2i, direct:=false) -> Array:
	var info := preview(id, action, cell)
	if not info.ok:
		return []
	if action == "interact" and cell == crane_cell and (carrier >= 0 or cell != case_cell):
		# A dimmed bay may be occupied. Do not give that information to
		# the targeting preview, charge AP, or move cargo onto a soldier.
		for p in _next_bay():
			if unit_at(p) >= 0:
				return [_event("notice", id, cell, "Crane unavailable • check the destination bay")]
	var u: Dictionary = units[id]
	var events := []
	var moving:bool = action=="move" or (action=="special" and u.role=="Scout")
	var route := path(id,cell,action,direct) if moving else []
	u.ap -= info.cost
	u.finished = info.get("ends_turn",false)
	if action == "special":
		u.special_round = round_no
	if moving:
		_move(id,route.slice(1),events)
	elif action == "grenade":
		Abilities.resolve(self,id,cell,info,events)
	elif action == "attack" and unit_at(cell) >= 0:
		_attack(id, unit_at(cell), events)
	elif action == "interact":
		if cell == case_cell and carrier < 0:
			if not alarm and not exchange:
				alarm = true
				# Report the pickup once. Never follow the unseen carrier.
				patrol_contacts.fill(cell)
				events.append(_event("notice",-1,cell,"Case alarm • Both patrols are moving to intercept."))
			carrier = id
			case_cell = u.pos
			events.append(_event("interact", id, cell, "%s recovered the case" % label_for(u)))
		elif cell in exits:
			outcome = "victory"
			events.append(_event("interact", id, cell, "Case delivered • ferry departing"))
		else:
			_crane_round = round_no
			container_cells = _next_bay()
			events.append(_event("crane", id, cell, "Container shifted • routes changed"))
	elif action == "special" and u.role == "Medic":
		var ally: Dictionary = units[unit_at(cell)]
		var amount := mini(4, ally.max_hp - ally.hp)
		ally.hp += amount
		var heal := _event("special", id, cell, "%s regained %d HP" % [label_for(ally), amount])
		heal["heal"] = amount
		heal["target"] = ally.id
		events.append(heal)
	elif info.has("reactions"):
		u.reactions = info.reactions
		events.append(_event("overwatch",id,cell,"%s • %s" % [label_for(u),info.text]))
	else:
		var attack := _event("special" if action == "special" else "attack", id, cell,
				"%s • %s" % [label_for(u), info.text])
		attack["hit"] = true
		attack["lean"] = info.get("lean", Vector2i.ZERO)
		events.append(attack)
		_damage_prop(id,cell,info.damage,events)
	_refresh(_has_terrain_event(events))
	return events

func _damage_prop(id:int, cell:Vector2i, damage:int, events:Array) -> void:
	var piece:Dictionary = props[cell]
	var amount := mini(damage,piece.hp)
	if amount <= 0: return
	piece.hp -= amount
	if piece.has("other"):
		props[piece.other].hp = piece.hp
	var base:Vector2i = piece.other if piece.get("trailing",false) else cell
	var change := _event("prop",id,base,"%s %s" % [piece.kind.capitalize(),
			"cleared" if piece.hp==0 else "damaged"])
	change["damage"] = amount
	events.append(change)

func _has_terrain_event(events: Array) -> bool:
	for event in events:
		if event.type in ["prop", "crane"]:
			return true
	return false

func _attack(id: int, victim_id: int, events: Array, reaction := false) -> void:
	var u: Dictionary = units[id]
	var victim: Dictionary = units[victim_id]
	var evaluation := _attack_from(u.pos, victim.pos)
	var odds: int = evaluation.chance
	var hit := _rng.randi_range(1, 100) <= odds
	var prefix := "Reaction" if reaction else "Attack"
	var attack := _event("attack", id, victim.pos, "%s • %s %s" % [
		prefix, label_for(u), "hit" if hit else "missed"])
	attack["chance"] = odds
	attack["lean"] = evaluation.lean
	attack["target_lean"] = evaluation.target_lean
	attack["hit"] = hit
	attack["reaction"] = reaction
	attack["target"] = victim_id
	# A later step can reveal a guard or take the mover out of view again.
	# Capture the shot now, before _refresh computes the end of the order.
	attack["shooter_seen"] = u.team==0 or u.pos in visible
	attack["target_seen"] = victim.team==0 or victim.pos in visible or reaction and u.team==0
	events.append(attack)
	if not hit:
		return
	_hurt(victim_id,_damage(id),events)
	if events.back().type=="down": events.back().seen = attack.target_seen

func _hurt(victim_id:int, amount:int, events:Array) -> void:
	var victim:Dictionary = units[victim_id]
	var damage := mini(victim.hp, amount)
	if damage <= 0: return
	victim.hp -= damage
	var impact := _event("hit", victim_id, victim.pos, "%s • −%d HP" % [label_for(victim), damage])
	impact["damage"] = damage
	events.append(impact)
	if victim.hp > 0:
		return
	victim.ap = 0
	victim.reactions = 0
	for group in PATROLS.size():
		if victim_id==PATROLS[group][0] or victim_id==marks[group]:
			marks[group] = -1
	events.append(_event("down", victim_id, victim.pos, "%s is down" % label_for(victim)))
	if carrier == victim_id:
		carrier = -1
		case_cell = victim.pos
		events.append(_event("notice", victim_id, case_cell, "Case dropped • recover it"))
	for survivor in units:
		if survivor.team == 0 and survivor.hp > 0:
			return
	outcome = "defeat"

func _move_segment(id: int, route: Array, events: Array) -> void:
	var move := _event("move", id, route.back(), "%s moved" % label_for(units[id]))
	move["path"] = route
	events.append(move)

func _move(id: int, route: Array, events: Array) -> void:
	var u: Dictionary = units[id]
	var segment := [u.pos]
	# One opportunity per watcher per order, even on a long Sprint. The
	# remaining count persists into a second order by this or another unit.
	var fired := {}
	for cell in route:
		# A route planned into unknown territory may encounter an enemy.
		# Never overlap units or reveal that position before committing.
		if unit_at(cell) >= 0 or _solid(cell):
			if segment.size() > 1:
				_move_segment(id, segment, events)
			events.append(_event("notice", id, u.pos, "Movement stopped • route blocked"))
			return
		u.pos = cell
		if carrier == id:
			case_cell = cell
		_step_taken(u,segment.back(),events)
		segment.append(cell)
		if team == 0 and cell != route.back():
			_observe_passage(cell)
		for watcher in units:
			if watcher.reactions==0 or watcher.hp <= 0 or watcher.id in fired or not hostile(watcher,u):
				continue
			if _attack_from(watcher.pos, cell).chance == 0:
				continue
			if segment.size() > 1:
				_move_segment(id, segment, events)
				segment = [cell]
			fired[watcher.id] = true
			watcher.reactions -= 1
			_attack(watcher.id, id, events, true)
			if u.hp <= 0:
				if team == 0 and cell == route.back():
					_observe_passage(cell)
				return
	if segment.size() > 1:
		_move_segment(id, segment, events)

func end_turn() -> Array:
	if outcome != "":
		return []
	team = 1 - team
	if team == 0:
		round_no += 1
	else:
		marks.fill(-1)
	for u in units:
		u.ap = 0
		if u.team == team and u.hp > 0:
			u.ap = 2
			u.finished = false
			u.reactions = 0
	_frontier.clear()
	var label := "Enemy turn" if team else "Round %d • your turn" % round_no
	return [_event("turn", -1, INVALID, label)]

func patrol(id:int) -> int:
	return 0 if id<7 else 1

func officer(id:int) -> bool:
	return id==PATROLS[patrol(id)][0]

func known_mark(id:int) -> bool:
	for group in PATROLS.size():
		var leader:Dictionary = units[PATROLS[group][0]]
		if marks[group]==id and leader.hp>0 and leader.pos in visible:
			return true
	return false

func _ordered(id:int,slot:int) -> bool:
	var group := patrol(id)
	return marks[group]>=0 and PATROLS[group][slot]==id and units[PATROLS[group][0]].hp>0

func _report(id:int,cell:Vector2i):
	_last_contact = cell # Radio chatter only.
	patrol_contacts[patrol(id)] = cell
	if alarm: patrol_contacts.fill(cell)

# Sightings are shared as positions. A squadmate still needs an individual
# line of fire and must spend their own actions to take a shot.
func _contact(id: int) -> int:
	var best_id := -1
	var best := -1
	var origin: Vector2i = units[id].pos
	for target in units:
		if target.team != 0 or target.hp <= 0:
			continue
		var score: int = _attack_from(origin, target.pos, false, VIEW).chance
		if score == 0:
			continue
		if origin.distance_squared_to(target.pos) <= RANGE*RANGE:
			score += 100
		if target.id == carrier:
			score += 25
		if target.id==marks[patrol(id)]:
			score += 55
		if target.hp <= _damage(id):
			score += 20
		if score > best:
			best = score
			best_id = target.id
	return best_id

func _tend(id: int) -> Array:
	var ally := -1
	var missing := 0
	for other in units:
		if other.team != 1 or patrol(other.id)!=patrol(id) or other.hp <= 0 or other.max_hp - other.hp <= missing:
			continue
		if preview(id, "special", other.pos).ok:
			ally = other.id
			missing = other.max_hp - other.hp
	if ally != -1:
		return act(id, "special", units[ally].pos)
	return []

# Terrain distances around obstacles, ignoring the temporary positions of
# other soldiers. Use the same corner rule as the real movement routes.
func _distances(goal:Vector2i,limit:int) -> Dictionary:
	var distances := {goal:0}
	var queue := [goal]
	var cursor := 0
	while cursor<queue.size():
		var p:Vector2i = queue[cursor]
		cursor += 1
		var next:int = distances[p]+1
		if next>limit: continue
		for d in DIRECTIONS:
			var q:Vector2i = p+d
			if not _inside(q) or distances.has(q) or _solid(q): continue
			if d.x and d.y and (_solid(Vector2i(q.x,p.y)) or _solid(Vector2i(p.x,q.y))): continue
			distances[q] = next
			queue.append(q)
	return distances

func _approach(id: int, goal: Vector2i, contact: bool, flank:=false) -> Array:
	var u: Dictionary = units[id]
	var sprint: bool = u.role == "Scout" and u.special_round != round_no
	var lead:Vector2i = units[PATROLS[patrol(id)][0]].pos
	var approach := Vector2(lead-goal).normalized()
	var budget := SPRINT if sprint else STRIDE
	var choice: Vector2i = u.pos
	var best := -10000
	var steps: Dictionary = _reach(id).steps
	var squad := []
	for member in PATROLS[patrol(id)]:
		if member!=id and units[member].hp>0:
			squad.append(_distances(units[member].pos,9))
	var pursuit := {} if contact else _distances(goal,SIZE*2)
	for p in steps:
		if steps[p] > budget:
			continue
		var dist:int = pursuit.get(p,_distance(p,goal))
		var score := -dist * 6
		if contact:
			var odds: int = _attack_from(p,goal).chance
			if odds > 0:
				score = odds + cover(p, goal)*16 - absi(dist-4)*3
				if flank:
					# Seek a crossing angle relative to the officer, especially
					# a side that leaves the marked target's cover behind.
					score += roundi(absf(approach.cross(Vector2(p-goal).normalized()))*42)
					if cover(goal,p)<cover(goal,lead): score += 24
		else:
			score += cover(p,goal)*2
		for nearby in squad:
			var gap:int = nearby.get(p,10)
			# Prefer separate cover within a few steps. Permit a temporary
			# split at a door, especially when advancing on a distant goal.
			if gap==1: score -= 6
			elif gap>3: score -= (gap-3)*(5 if contact else 2)
		if score > best:
			best = score
			choice = p
	if choice == u.pos:
		return []
	return act(id, "special" if steps[choice] > STRIDE else "move", choice)

func _think(id: int) -> Array:
	var u: Dictionary = units[id]
	var contact := _contact(id)
	if contact != -1:
		_report(id,units[contact].pos)
	var goal:Vector2i = patrol_contacts[patrol(id)]
	var flank := _ordered(id,1)
	var guard := _ordered(id,2)
	if u.role == "Medic" and u.special_round != round_no:
		var healing := _tend(id)
		if not healing.is_empty():
			return healing
	if goal==INVALID:
		return []
	if contact != -1 and u.grenades > 0:
		var chosen:Vector2i = Abilities.choose(self,id)
		if chosen != INVALID:
			return act(id,"grenade",chosen)
	# Hold one lane while the other soldier changes angle. Do not give up
	# a finishing shot or strand the guard far behind its officer.
	if guard and _distance(u.pos,units[PATROLS[patrol(id)][0]].pos)<=4 and _distance(u.pos,goal)<=RANGE:
		if contact<0 or units[contact].hp>_damage(id):
			return act(id,"overwatch",u.pos)
	var chance: int = _attack_from(u.pos, goal).chance if contact != -1 else 0
	if chance > 0:
		if u.ap == 2 and (chance < 65 or flank):
			if not flank and u.role == "Engineer" and u.special_round != round_no:
				for d in DIRECTIONS.slice(0, 4):
					var p: Vector2i = goal + d
					if _has_prop(p) and preview(id, "special", p).ok:
						return act(id, "special", p)
			var reposition := _approach(id, goal, true,flank)
			if not reposition.is_empty():
				return reposition
		return act(id, "attack", goal)
	if u.pos != goal and (u.ap>1 or _distance(u.pos,goal)>STRIDE):
		var advance := _approach(id, goal, contact != -1,flank)
		if not advance.is_empty():
			return advance
	return act(id,"overwatch",u.pos)

func ai_step() -> Array:
	if team != 1 or outcome != "":
		return []
	for u in units:
		if not _can_act(u.id):
			continue
		var callout := {}
		if officer(u.id) and u.ap==2:
			var spotted := _contact(u.id)
			if spotted>=0:
				marks[patrol(u.id)] = spotted
				_report(u.id,units[spotted].pos)
				if u.pos in visible:
					callout = _event("order",u.id,u.pos,"%s marks %s • Flank ordered" % [label_for(u),label_for(units[spotted])])
					callout.target = spotted
		var events := _think(u.id)
		if events.is_empty():
			u.ap = 0
			continue
		if not callout.is_empty(): events.push_front(callout)
		return events
	return end_turn()

func dump() -> Dictionary:
	return {
		"version":5, "units":units.duplicate(true), "props":props.duplicate(true),
		"alarm":alarm, "patrol_contacts":patrol_contacts.duplicate(),
		"marks":marks.duplicate(),
		"observed_hp":observed_hp.duplicate(),
		"explored":explored.duplicate(), "round_no":round_no, "team":team,
		"outcome":outcome, "case_cell":case_cell, "carrier":carrier,
		"container_cells":container_cells.duplicate(), "crane_round":_crane_round,
		"last_contact":_last_contact, "rng":_rng.state,
	}

func _valid_snapshot(data: Dictionary) -> bool:
	# Reject incomplete checkpoints before touching the running battle.
	var formats := [6,7] if exchange else [1,2,3,4,5]
	if data.get("version") not in formats or not data.get("units") is Array or data.units.size() != units.size():
		return false
	if data.version>=5:
		if not data.get("alarm") is bool or not data.get("patrol_contacts") is Array or data.patrol_contacts.size()!=2: return false
		for contact in data.patrol_contacts:
			if not contact is Vector2i or (contact!=INVALID and not _inside(contact)): return false
		if data.has("marks"):
			if not data.marks is Array or data.marks.size()!=2: return false
			for index in data.marks:
				if not index is int or index < -1 or index>3: return false
	if not data.get("props") is Dictionary or not data.get("explored") is Dictionary:
		return false
	# Checkpoints from before terrain memory only know currently visible HP.
	if data.has("observed_hp"):
		if not data.observed_hp is Dictionary:
			return false
		for p in data.observed_hp:
			var hp = data.observed_hp[p]
			if not props.has(p) or not hp is int or hp < 0 or hp > props[p].max_hp:
				return false
	if data.get("container_cells") != _bay(bay_a) and data.get("container_cells") != _bay(bay_b):
		return false
	for key in ["round_no", "team", "carrier", "crane_round", "rng"]:
		if not data.get(key) is int:
			return false
	if data.team not in [0,1] or data.round_no < 1 or data.carrier < -1 or data.carrier > 3:
		return false
	if data.get("outcome") not in ["", "victory", "defeat"]:
		return false
	if not data.get("case_cell") is Vector2i or not _inside(data.case_cell) or not data.get("last_contact") is Vector2i:
		return false
	for id in data.units.size():
		var u = data.units[id]
		if not u is Dictionary:
			return false
		for key in ["id", "team", "role", "name", "max_hp"]:
			if key=="name" and exchange and data.version==6 and id>=4 and u.get(key) is String: continue
			if u.get(key) != units[id][key]:
				return false
		if not u.get("pos") is Vector2i or not _inside(u.pos):
			return false
		if data.version<4:
			if not u.get("reserve") is bool: return false
		elif not u.get("reactions") is int or u.reactions not in [0,1,2] or (u.reactions==2 and id!=1):
			return false
		if not u.get("hp") is int or u.hp < 0 or u.hp > u.max_hp:
			return false
		if not u.get("special_round") is int or u.get("ap") not in [0,1,2]:
			return false
		if data.version >= 3 and (not u.get("finished") is bool or (u.finished and u.ap != 0)):
			return false
		if data.version>=4 and u.reactions>0 and (not u.finished or u.hp<=0): return false
		if data.version >= 2 and (not u.get("grenades") is int or u.grenades not in [0,1]):
			return false
	if data.props.size() != props.size():
		return false
	for cell in props:
		var piece = data.props.get(cell)
		if not piece is Dictionary or not piece.get("hp") is int:
			return false
		for key in ["kind","axis","max_hp","trailing","other"]:
			if piece.get(key) != props[cell].get(key):
				return false
		if piece.hp < 0 or piece.hp > piece.max_hp:
			return false
	return true

func restore(data: Dictionary) -> bool:
	if not _valid_snapshot(data):
		return false
	units = data.units.duplicate(true)
	if data.version < 4:
		for u in units:
			if data.version < 3: u.finished = u.reserve
			u.reactions = int(u.reserve)
			u.erase("reserve")
	if data.version == 1:
		for u in units: u.grenades = 0
	props = data.props.duplicate(true)
	explored = data.explored.duplicate()
	observed_hp = data.get("observed_hp", {}).duplicate()
	round_no = data.round_no
	team = data.team
	outcome = data.outcome
	case_cell = data.case_cell
	carrier = data.carrier
	container_cells = data.container_cells.duplicate()
	_crane_round = data.crane_round
	_last_contact = data.last_contact
	marks = data.get("marks",[-1,-1]).duplicate()
	if data.version>=5:
		alarm = data.alarm
		patrol_contacts = data.patrol_contacts.duplicate()
	else:
		alarm = carrier!=-1 or case_cell!=CUSTOMS
		var reported := _last_contact if _last_contact!=INVALID else CUSTOMS
		patrol_contacts = [reported,reported] if alarm else [INVALID,INVALID]
	_rng.state = data.rng
	_refresh(true)
	return true
