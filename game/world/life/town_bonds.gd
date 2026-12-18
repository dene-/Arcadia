class_name TownBonds
extends RefCounted

## Shared history comes only from delivered encounters. Directed feelings stay in the minds.
const STATES: Array[String] = ["acquaintance", "friend", "strained", "courting"]
var _pairs: Dictionary = {}
var _plans: Dictionary = {}

static func _key(a: String, b: String) -> String:
	return a + "|" + b if a < b else b + "|" + a

func status(a: String, b: String) -> String:
	return _pairs.get(_key(a, b), {}).get("state", "acquaintance")

func appointment(id: String, day: int) -> String:
	var plan: Dictionary = _plans.get(id, {})
	return plan.other if plan.get("day", -1) == day else ""

## A meeting with Den is a direct promise, separate from a resident's invitation.
func invite_player(id: String, day: int) -> bool:
	if not _free(id, day):
		return false
	_plans[id] = {"day": day + 1, "other": "player"}
	return true

## A missed promise costs trust only if the resident actually waited at the square.
func wait_for_player(life: TownLifeState, id: String, arrived: bool, saw_player: bool) -> bool:
	var plan: Dictionary = _plans.get(id, {})
	if plan.get("other") != "player" or plan.day != life.day():
		return false
	var today: float = fmod(life.minute, 1440.0)
	if today < 1035:
		return false
	if arrived and today < 1080:
		plan.waited = true
	if not (arrived and saw_player) and today < 1080:
		return false
	_plans.erase(id)
	if not plan.get("waited", false):
		return false
	var mind: NpcMindState = life.minds.get_mind(id)
	var kept: bool = arrived and saw_player and today < 1080
	var receipt: String = "appointment:%s:%d" % [id, life.day()]
	mind.relationships.apply_delta("player", {"trust": 0.08 if kept else -0.06}, receipt)
	mind.feel("relief" if kept else "anger", 0.5, "player", receipt, "", life.minute)
	return true

func meet(life: TownLifeState, population: TownPopulation, a: String, b: String,
		economy: TownEconomy = null) -> void:
	if population == null or not population.people.has(a) or not population.people.has(b) or a == b:
		return
	var key: String = _key(a, b)
	var day: int = life.day()
	var pair: Dictionary = _pairs.get(key, {"day": -1, "days": 0, "state": "acquaintance"})
	if pair.day >= day:
		return
	pair.day = day
	pair.days += 1
	_pairs[key] = pair
	var first: NpcMindState = life.minds.get_mind(a)
	var second: NpcMindState = life.minds.get_mind(b)
	var left: Dictionary = first.relationships.get_relationship(b)
	var right: Dictionary = second.relationships.get_relationship(a)
	var receipt: String = "meeting:%s:%d" % [key, day]
	var angry: bool = _upset_with(first, b, life.minute) or _upset_with(second, a, life.minute)
	var clash: bool = angry and minf(left.trust, right.trust) < 0.1
	var comfort: bool = maxf(first.emotion("grief", life.minute), second.emotion("grief", life.minute)) > 0.3
	var delta: Dictionary = {"trust": 0.018, "affection": 0.025}
	if clash:
		pair.state = "strained"
		delta = {"trust": -0.05, "affection": -0.04, "suspicion": 0.05}
	elif pair.state == "strained":
		pair.state = "acquaintance"
		delta = {"trust": 0.04, "suspicion": -0.04}
	elif comfort:
		delta = {"trust": 0.04, "affection": 0.04}
	for mind: NpcMindState in [first, second]:
		var other: String = b if mind == first else a
		mind.relationships.apply_delta(other, delta, receipt)
		if economy != null and not clash and mind.relationships.get_relationship(other).trust >= 0.35 \
				and economy.share(population.household_for(mind.npc_id), population.household_for(other)):
			var receiver: NpcMindState = life.minds.get_mind(other)
			receiver.relationships.apply_delta(mind.npc_id, {"trust": 0.08, "affection": 0.06}, "gift:" + receipt)
			receiver.feel("relief", 0.6, mind.npc_id, "gift:" + receipt, "", life.minute)
		if comfort and not clash and mind.emotion("grief", life.minute) > 0.3:
			mind.feel("relief", 0.4, other, receipt, "", life.minute)
	if clash or minf(left.trust, right.trust) < 0.18 or minf(left.affection, right.affection) < 0.16:
		return
	if pair.days >= 2 and pair.state == "acquaintance":
		pair.state = "friend"
	if pair.days >= 4 and pair.state == "friend" and minf(left.affection, right.affection) >= 0.55 \
			and _available(population.people[a], b) and _available(population.people[b], a):
		pair.state = "courting"
	if pair.state in ["friend", "courting"] and _free(a, day) and _free(b, day):
		_plans[a] = {"other": b, "day": day + 1}
		_plans[b] = {"other": a, "day": day + 1}

func _upset_with(mind: NpcMindState, other: String, minute: float) -> bool:
	for cause: Dictionary in mind.emotion_causes(minute):
		if cause.emotion == "anger" and cause.subject == other and cause.intensity > 0.45:
			return true
	return false

func _available(person: Dictionary, other: String) -> bool:
	if person.age < 18 or person.kin.has(other) or "partner" in person.kin.values() \
			or "spouse" in person.kin.values():
		return false
	for key: String in _pairs:
		if _pairs[key].state == "courting" and person.id in key.split("|"):
			return false
	return true

func _free(id: String, day: int) -> bool:
	return int(_plans.get(id, {}).get("day", -1)) < day

func to_data() -> Dictionary:
	return {"pairs": _pairs.duplicate(true), "plans": _plans.duplicate(true)}

func from_data(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var pairs: Variant = data.get("pairs", {})
	var plans: Variant = data.get("plans", {})
	if not pairs is Dictionary or pairs.size() > 8192 or not plans is Dictionary or plans.size() > 512:
		return false
	for key: Variant in pairs:
		var pair: Variant = pairs[key]
		if not key is String or key.length() > 401 or key.split("|").size() != 2 \
				or not pair is Dictionary or pair.size() != 3 or not pair.get("state") in STATES \
				or not NpcMemory.is_integer(pair.get("day")) or pair.day < 0 \
				or not NpcMemory.is_integer(pair.get("days")) or pair.days < 1:
			return false
	for id: Variant in plans:
		var plan: Variant = plans[id]
		if not id is String or not plan is Dictionary or not plan.get("other") is String \
				or not NpcMemory.is_integer(plan.get("day")) or plan.day < 0 \
				or plan.size() != (3 if plan.has("waited") else 2) or not plan.get("waited", false) is bool \
				or (plan.other != "player" and not pairs.has(_key(id, plan.other))):
			return false
	_pairs = pairs.duplicate(true)
	_plans = plans.duplicate(true)
	return true
