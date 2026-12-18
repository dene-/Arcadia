class_name ResidentAmbitions
extends RefCounted

## Each project has a preparation stage and a concrete errand. Shortages can interrupt
## either stage without erasing progress. Time in transit never counts as practice.
const PRACTICE: float = 480.0
const OUTING: float = 12.0
const TRACKS: Array[String] = ["craft", "study", "watch", "company"]
var _records: Dictionary = {}

func enroll(id: String, person: Dictionary) -> void:
	if _records.has(id):
		return
	var track: String = "craft"
	if person.age < 16:
		track = "study"
	elif person.job == "guard":
		track = "watch"
	elif String(person.job).begins_with("retired"):
		track = "company"
	_records[id] = {"track": track, "practice": 0.0, "outing": 0.0, "level": 0,
		"finished": -1, "attempted": -1}

func view(id: String) -> Dictionary:
	return _records.get(id, {}).duplicate()

func aim(id: String) -> String:
	var progress: Dictionary = _records.get(id, {})
	if progress.is_empty():
		return ""
	var ready: bool = progress.practice >= PRACTICE
	match progress.track:
		"study":
			return "practise my lessons on the green" if ready else "learn my letters"
		"watch":
			return "hear from the traders on my beat" if ready else "learn the watch routes"
		"company":
			return "meet the neighbors in the square" if ready else "get to know the neighborhood"
	return "show my work at the market" if ready else "improve my trade"

## Offer only the next feasible step. The schedule, search and safety owners decide when.
func next_step(id: String, day: int, household: String, economy: TownEconomy,
		shopping: bool = true) -> Dictionary:
	var record: Dictionary = _records.get(id, {})
	if record.is_empty():
		return {}
	if shopping and record.track != "study" and record.attempted != day and economy.needs_supplies(household) \
			and (record.practice < PRACTICE or economy.shortages.has(household)):
		if economy.can_buy(household, "food"):
			return {"kind": "provision", "place": "market",
				"description": "Buy provisions for the household."}
		if record.track == "craft" and int(economy.accounts.get(household, 0)) < economy.price("food"):
			return {"kind": "work", "place": "work:" + id, "description": "Earn money for food."}
	if record.finished == day or record.practice < PRACTICE:
		return {}
	var place: String = {"study": "playground", "company": "square"}.get(record.track, "market")
	return {"kind": "practice", "place": place, "description": "Take time to " + aim(id) + "."}

func advance(id: String, activity: StringName, minutes: float, day: int, household: String,
		economy: TownEconomy, sale: Dictionary = {}) -> bool:
	if activity == &"" or minutes <= 0.0 or not _records.has(id):
		return false
	var record: Dictionary = _records[id]
	if activity == &"provision" and record.attempted != day:
		record.attempted = day
		return economy.provision(household, sale) > 0
	if record.finished == day:
		return false
	if activity == &"practice" and record.practice >= PRACTICE:
		record.outing += minutes
		if record.outing >= OUTING:
			record.level += 1
			record.finished = day
			record.outing = 0.0
			record.practice = 0.0
			return true
	elif (record.track == "study" and activity == &"school") \
			or (record.track == "craft" and activity == &"work") \
			or (record.track == "watch" and activity == &"patrol") \
			or (record.track == "company" and activity in [&"walk", &"visit", &"socialize"]):
		record.practice = minf(PRACTICE, record.practice + minutes)
	return false

func to_data() -> Dictionary:
	return _records.duplicate(true)

func from_data(data: Variant) -> bool:
	if not data is Dictionary or data.size() > 512:
		return false
	for id: Variant in data:
		var record: Variant = data[id]
		if not id is String or id.is_empty() or not record is Dictionary \
				or record.size() != 6 or not record.get("track") in TRACKS:
			return false
		for field: String in ["practice", "outing"]:
			if not TownLifeState._number(record.get(field)) or record[field] < 0 \
					or record[field] > (PRACTICE if field == "practice" else OUTING):
				return false
		for field: String in ["level", "finished", "attempted"]:
			if not NpcMemory.is_integer(record.get(field)) or record[field] < (0 if field == "level" else -1):
				return false
	_records = data.duplicate(true)
	return true
