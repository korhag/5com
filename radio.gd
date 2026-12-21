extends RefCounted
## Presentation only. Observe settled orders, never hypothetical moves.
enum Mode { FULL, TEXT, OFF }
const LINES = {
	"deal":["Both crews are still talking.","Watch the lookouts. Wait for a gap.","People in the hall. Watch your fire.","The deal's still on. Keep it quiet."],
	"contact":["Movement. I've got eyes on them.","Company. So much for a quiet crossing.","Contact. Everyone still with me?","Movement in the rain. I see them."],
	"more":["Another contact. Stay sharp.","More company. Of course.","More of them coming into view.","Another one in sight."],
	"group":["Several in sight. Keep close.","We've got a welcoming party.","Multiple contacts. Stay together.","More than one out there."],
	"detected":["They've seen us.","There goes the quiet approach.","They know we're here. Stay close.","We're made. They saw us."],
	"customs":["Customs ahead. I see the building.","Customs. Looks like it closed early.","That's Customs. Check in when you're inside.","Customs building in sight."],
	"case":["I've got eyes on the case.","All this for one little case.","There's the case. Everyone accounted for?","Found it. Case is still here."],
	"crane":["Crane controls in sight.","That crane might earn its keep.","I see the controls. Watch that load.","That's the crane. We can clear a path."],
	"secure":["Package secured. Move out.","Case in hand. Stay together.","Got it. Let’s move.","I have the case."],
	"relay":["One more to go.","That transmitter’s down.","One station left.","One down. Keep moving."],
	"recover":["Case secure. Moving on.","Got it. Let's catch that boat.","I've got the case. Stay with me.","Case in hand. Next stop, ferry."],
	"drop":["Case is down. We need it back.","We've lost the case. Go back for it.","Carrier's down. Recover the case.","Case on the ground. Pick it up."],
	"ferry":["Ferry in sight. Almost there.","Boat's still here. I'll take it.","There's our ride. Keep together.","I see the boarding ramp."],
	"down":["We're one short. Check in.","Lost one of ours. Damn it.","Soldier down. Talk to me.","We're a voice short on the net."]
}
var rng := RandomNumberGenerator.new()
var mode := Mode.FULL
var history := {}
var pending := []
var active := {}
var remaining := 0.
var cooldown := 0.
var previous_carrier := -1
var living := []
var last_voice := -1

func clear():
	pending.clear()
	active = {}
	remaining = 0.
	cooldown = 0.

func start(sim, saved=null, loading:=false):
	clear()
	last_voice = -1
	history = saved.duplicate() if saved is Dictionary else {}
	previous_carrier = sim.carrier
	living = [0,1,2,3].filter(func(id):return sim.units[id].hp>0)
	observe(sim)
	if loading: clear()

func offer(kind:String, priority:int, speaker:=-1):
	if mode==Mode.OFF or living.is_empty(): return
	if priority==0 and pending.any(func(p):return p.priority==0): return
	if priority==0 and cooldown>0: return
	pending.append({"kind":kind,"priority":priority,"speaker":speaker})
	pending.sort_custom(func(a,b):return a.priority>b.priority)
	if pending.size()>5: pending.pop_back()

func once(kind:String, condition:bool, speaker:int, priority:=1):
	if condition and not history.has(kind):
		history[kind] = true
		offer(kind,priority,speaker)

func observe(sim):
	var case_run:bool = not sim.exchange or sim.mission=="case"
	var ferry:bool = not sim.exchange or sim.exit_kind=="ferry"
	var lost := living.any(func(id):return sim.units[id].hp<=0)
	living = living.filter(func(id):return sim.units[id].hp>0)
	if lost:
		if not active.is_empty() and active.speaker not in living: remaining = 0.
		offer("down",3,2)
	if case_run and sim.carrier!=previous_carrier:
		if sim.carrier<0:
			pending = pending.filter(func(p):return p.kind!="recover")
			offer("drop",4)
		else:
			pending = pending.filter(func(p):return p.kind not in ["case","drop"])
			offer("recover" if ferry else "secure",3,sim.carrier)
		previous_carrier = sim.carrier
	var customs := false
	if sim.exchange:
		once("relay",sim.mission=="relay" and true in sim.offline,3)
		once("deal",sim.layout.is_empty() and sim.visible.keys().any(func(p):return Rect2i(42,39,13,12).has_point(p)),0)
	elif not history.has("customs"):
		for p in sim.explored:
			if Rect2i(5,6,9,8).has_point(p):
				customs = true
				break
	once("customs",customs,0)
	once("case",case_run and (sim.carrier>=0 or sim.case_cell in sim.explored),1,2)
	once("crane",sim.crane_cell in sim.explored,3)
	once("ferry",ferry and sim.carrier>=0 and sim.exits.any(func(p):return p in sim.visible),2,2)
	once("detected",sim._last_contact!=sim.INVALID,1)
	var count := 0
	for u in sim.units:
		if u.team==0 or u.hp<=0 or u.pos not in sim.visible or history.has(u.id): continue
		history[u.id] = true
		count+=1
	if count:
		var first := not history.has("contact")
		history.contact = true
		offer("group" if count>1 else ("contact" if first else "more"),0,0 if first else -1)

func tick(dt:float,sound):
	if mode==Mode.OFF: return
	cooldown = maxf(0.,cooldown-dt)
	if not active.is_empty():
		remaining -= dt
		if remaining>0: return
		if mode==Mode.FULL: sound.cue("end_radio")
		active = {}
		return
	if pending.is_empty() or living.is_empty(): return
	active = pending.pop_front()
	# Vary reports between missions. Only the carrier reports a pickup.
	if active.kind!="recover" and (active.speaker==last_voice or rng.randf()<.4):
		var others := living.filter(func(id):return id!=last_voice)
		if not others.is_empty(): active.speaker = others[rng.randi_range(0,others.size()-1)]
	if active.speaker not in living:
		active.speaker = living[(living.find(last_voice)+1)%living.size()]
	last_voice = active.speaker
	active.text = LINES[active.kind][last_voice]
	if active.priority==0: cooldown = 8.
	remaining = 3.6
	if mode==Mode.FULL: sound.cue("open_radio")
