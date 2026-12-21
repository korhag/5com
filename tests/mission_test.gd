extends SceneTree
## Full Last Ferry playthrough using the same public commands as the UI.
## godot --headless --script tests/mission_test.gd

const Sim = preload("res://sim.gd")
const WAYPOINTS := [
	Vector2i(9, 17), Vector2i(9, 13), Vector2i(9, 9),
	Vector2i(14, 10), Vector2i(18, 7), Vector2i(24, 0)
]
var s := Sim.new()
var progress := [0, 0, 0, 0]
var orders := 0
var enemy_actions := 0
var fired := 0
var resumed := false

func _initialize() -> void:
	# Start with a failure exit code so script errors also fail the test.
	quit(1)
	s.reset(42)
	while s.outcome == "" and s.round_no <= 30:
		if s.team == 1:
			if s.ai_step().is_empty() or enemy_actions > 390:
				printerr("Enemy turn stalled")
				return
			enemy_actions += 1
			continue
		var command := _choose()
		if command.is_empty():
			s.end_turn()
			continue
		var id: int = command[0]
		var action: String = command[1]
		var cell: Vector2i = command[2]
		if not s.preview(id,action,cell).ok or s.act(id,action,cell).is_empty():
			printerr("Rejected order ", command)
			return
		if s.carrier != -1 and not resumed:
			# Recreate the whole simulation from the serialized checkpoint
			# mid-turn and play the rest of the battle on that new instance.
			var checkpoint := var_to_bytes(s.dump())
			s = Sim.new()
			resumed = s.restore(bytes_to_var(checkpoint))
			if not resumed or s.carrier != id:
				printerr("Case lost on checkpoint resume")
				return
		if action == "attack":
			fired += 1
		orders += 1
		if orders > 240:
			printerr("Player turn stalled")
			return
	if s.outcome != "victory" or s.carrier < 0 or s.units[s.carrier].pos not in s.exits:
		printerr("Extraction failed after ", s.round_no, " rounds: ", s.outcome)
		return
	if enemy_actions == 0 or fired == 0 or not resumed:
		printerr("Expected a battle before extraction")
		return
	print("Last Ferry won in %d rounds with %d orders and %d AI steps." % [
			s.round_no, orders, enemy_actions])
	quit(0)

func _choose() -> Array:
	var best := []
	var priority := -1
	for id in 4:
		var u: Dictionary = s.units[id]
		if not s.can_order(id):
			continue
		if s.preview(id,"interact",s.case_cell).ok:
			return [id,"interact",s.case_cell]
		if u.ap == 0: continue
		for target in s.units:
			if target.hp <= 0 or target.pos not in s.visible:
				continue
			if target.team == 0:
				if u.role == "Medic" and target.hp <= 4 and s.preview(id,"special",target.pos).ok:
					return [id,"special",target.pos]
				continue
			var offer := s.preview(id,"attack",target.pos)
			if not offer.ok:
				continue
			var score: int = offer.chance + (20 if target.hp <= offer.damage else 0)
			if score > priority:
				priority = score
				best = [id,"attack",target.pos]
	if not best.is_empty():
		return best
	# Advance each squad member along the street and through Customs.
	for id in 4:
		var u: Dictionary = s.units[id]
		if u.hp <= 0 or u.ap == 0:
			continue
		if s.carrier != -1:
			progress[id] = maxi(3,progress[id])
		while progress[id] < WAYPOINTS.size() - 1 and u.pos.distance_to(WAYPOINTS[progress[id]]) < 1.5:
			progress[id] += 1
		var goal: Vector2i = WAYPOINTS[progress[id]]
		if s.carrier == -1 and progress[id] >= 2:
			goal = s.case_cell
		var distance: float = u.pos.distance_to(goal)
		var cells := s.moves(id)
		for cell in cells:
			# Escorts hold the approach. Do not occupy the carrier's berth.
			if cell in s.exits and id!=s.carrier:
				continue
			if cells[cell] != 1:
				continue
			if id==s.carrier and cell in s.exits:
				return [id,"move",cell]
			var remaining: float = cell.distance_to(goal)
			if remaining < distance:
				distance = remaining
				best = [id,"move",cell]
		if not best.is_empty():
			return best
	return []
