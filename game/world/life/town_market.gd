extends RefCounted

signal sale_completed(seller: BaseNpc, stall: int)

## Each counter sells a different seasonal form of the economy's food portion.
const SELLERS := TownResidentSchedule.STALLHOLDERS
const GOODS: Dictionary = {
	"spring": ["radishes", "river trout", "oat rolls"],
	"summer": ["berries", "perch", "honey cakes"],
	"autumn": ["apples", "smoked trout", "rye loaves"],
	"winter": ["turnips", "salt fish", "flatbread"],
}
const OPEN := 460
const CLOSE := 960
const SERVICE_MINUTES := 4.0
const STALL := "stall:"
const COUNTER := "counter:"

var _world: NpcWorldSave
var _actors: Dictionary[String, BaseNpc]
var _displays: Array[Node] = []
var _waiting: Dictionary[String, float] = {}
var _depart: Dictionary[String, float] = {}
var _speech := NpcReportSpeech.new()
var _customers: Dictionary[String, int] = {}
var _receipts: Dictionary[String, Dictionary] = {}
var _climate: Dictionary = {}
var _turn: int = -1
var _open: bool = false

func point(index: int, vendor: bool) -> Vector2:
	var foot: Vector2 = _displays[index].get_parent().global_position
	return (foot + Vector2(0, -16 if vendor else 10)).snapped(Vector2(8, 8))

func setup(world: NpcWorldSave, actors: Dictionary[String, BaseNpc], places: Dictionary,
		region: Node) -> void:
	_world = world
	_actors = actors
	for entry: Dictionary in world.economy.ledger:
		if entry.day == world.life.day() and entry.has("product"):
			_index_sale(entry)
	for index: int in SELLERS.size():
		var stall: Sprite2D = region.layout.stalls.get(index)
		if stall == null:
			_displays.append(null)
			continue
		_displays.append(stall.get_node("Display"))
		var label: String = ["produce", "fish", "bread"][index] + " stall"
		places[STALL + str(index)] = {"position": point(index, true), "label": label}
		places[COUNTER + str(index)] = {"position": point(index, false), "label": label}

func trading() -> bool:
	var time: int = int(_world.life.minute) % 1440
	return time >= OPEN and time < CLOSE and _climate.weather not in ["blizzard", "downpour", "heatwave"]

func update_sky(sky: Dictionary) -> void:
	var first: bool = _climate.is_empty()
	_climate = sky
	if first or trading() != _open:
		_open = trading()
		_turn = -1
		_waiting.clear()
		for id: String in _actors:
			var place: String = _world.life.planned_place(id)
			var assigned: bool = place.begins_with(STALL) or place.begins_with(COUNTER)
			if (not first and id in SELLERS) or (not _open and assigned):
				_world.life.interrupt(id)
	_refresh()

func _at(id: String, index: int, vendor: bool, display_only: bool = false) -> bool:
	if _displays[index] == null:
		return false
	var actor: BaseNpc = _actors.get(id)
	if not is_instance_valid(actor) or actor.world_space != &"outdoors" or actor.is_sleeping() \
			or actor.global_position.distance_to(point(index, vendor)) > 6:
		return false
	if display_only:
		return _world.life.planned_place(id) == STALL + str(index) and actor.health > 0
	if not actor.can_follow_routine():
		return false
	var task := NpcBrain.of(actor).controller.current as NpcRoutineTask
	return task != null and task.params.place == (STALL if vendor else COUNTER) + str(index) \
		and task.confirmed_engagement() == (&"work" if vendor else &"provision")

func _staffed(index: int) -> bool:
	return trading() and _at(SELLERS[index], index, true)

func _refresh() -> void:
	for index: int in _displays.size():
		if _displays[index] == null:
			continue
		var product: String = GOODS[_climate.season][index]
		var present: bool = trading() and _at(SELLERS[index], index, true, true)
		_displays[index].stock(product, present, _world.economy.stock.get("food", 0) > 0)

## Stagger household errands, rotating first access to the stalls each day.
func tick() -> void:
	_refresh()
	var life: TownLifeState = _world.life
	var turn: int = floori(life.minute / 15.0)
	if turn == _turn:
		return
	_turn = turn
	_customers.clear()
	if not trading():
		return
	var houses: Array = _world.economy.accounts.keys()
	houses.sort()
	for slot: int in houses.size():
		var start: int = 480 + slot * 34
		var time: int = int(life.minute) % 1440
		if time < start or time >= start + 75:
			continue
		var house: String = houses[(slot + life.day()) % houses.size()]
		var id: String = _world.economy.shopper(_world.population, house, life.day(), _world.dead_npcs)
		if id in SELLERS:
			for other: String in _world.population.members_of(house):
				var person: Dictionary = _world.population.people[other]
				if other not in SELLERS and other in _actors and person.age >= 16 \
						and person.job != "guard" and other != _world.economy.unwell.get(house):
					id = other
					break
		if id not in _actors or id in SELLERS or not _needs_food(id):
			continue
		_customers[id] = slot
		if not life.planned_place(id).begins_with(COUNTER) and not plan(id, "work").is_empty():
			var activity: String = life.get_person(id).activity
			if activity in ["work", "visit", "socialize", "walk", "indoors"]:
				life.interrupt(id)

func _needs_food(id: String) -> bool:
	var house: String = _world.population.household_for(id)
	return _world.economy.needs_supplies(house) and _world.economy.can_buy(house, "food") \
		and _world.life.ambitions.view(id).get("attempted", -1) != _world.life.day()

func plan(id: String, kind: String, errand: bool = false) -> Dictionary:
	if _world == null or not trading() or kind not in ["work", "visit", "socialize", "walk"]:
		return {}
	var seller: int = SELLERS.find(id)
	if seller >= 0 and kind == "work" and _displays[seller] != null:
		return {"id": "PLAN", "kind": "work", "place": STALL + str(seller),
			"description": "Serve %s at my stall." % GOODS[_climate.season][seller]}
	if not (errand or _customers.has(id)) or not _needs_food(id):
		return {}
	for step: int in SELLERS.size():
		var index: int = (int(_customers.get(id, 0)) + _world.life.day() + step) % SELLERS.size()
		if not _staffed(index) or _world.population.household_for(id) == \
				_world.population.household_for(SELLERS[index]):
			continue
		var place: String = COUNTER + str(index)
		var taken: bool = false
		for other: String in _actors:
			if id != other and _world.life.planned_place(other) == place:
				taken = true
				break
		if not taken:
			return {"id": "PLAN", "kind": "provision", "place": place,
				"description": "Buy %s for the household." % GOODS[_climate.season][index]}
	return {}

## A sale needs two live engagements. The saved project attempt guards repeat charges.
func serve(id: String, activity: StringName, minutes: float) -> bool:
	var life: TownLifeState = _world.life
	var place: String = life.planned_place(id)
	if activity != &"provision" or not place.begins_with(COUNTER):
		_waiting.erase(id)
		_depart.erase(id)
		return false
	if _depart.has(id):
		if life.minute >= _depart[id]:
			_depart.erase(id)
			life.interrupt(id)
		return false
	var index: int = int(place.trim_prefix(COUNTER))
	if index < 0 or index >= SELLERS.size() or not _at(id, index, false) or not _staffed(index):
		_waiting.erase(id)
		life.interrupt(id)
		return false
	_waiting[id] = float(_waiting.get(id, 0.0)) + minutes
	if _waiting[id] < SERVICE_MINUTES:
		return false
	_waiting.erase(id)
	var house: String = _world.population.household_for(id)
	var seller: String = SELLERS[index]
	var sale: Dictionary = {"buyer": id, "seller": seller, "day": life.day(),
		"product": GOODS[_climate.season][index], "vendor_house": _world.population.household_for(seller)}
	if not _needs_food(id) or not life.ambitions.advance(id, activity, minutes, life.day(),
			house, _world.economy, sale):
		life.interrupt(id)
		return false
	_depart[id] = life.minute + 3.0
	_index_sale(sale)
	_displays[index].exchange()
	var speaker: BaseNpc = _actors[seller]
	sale_completed.emit(speaker, index)
	if _speech.audible(speaker) and speaker.reserve_spoken_reaction():
		var line: String = NpcLocalDialogue.handover(_world, seller, sale.product)
		if speaker.show_spoken_reaction(line):
			life.dialogue.delivered(seller, line, "market")
		else:
			speaker.release_spoken_reaction()
	return true

# Retain at most the latest receipt per participant. The ledger owns persistence.
func _index_sale(entry: Dictionary) -> void:
	_receipts[entry.buyer] = entry
	_receipts[entry.seller] = entry

func context(id: String) -> Dictionary:
	if _world == null or _climate.is_empty():
		return {}
	var info: Dictionary = {}
	var place: String = _world.life.planned_place(id)
	var vendor: int = SELLERS.find(id)
	if vendor >= 0:
		info.specialty = GOODS[_climate.season][vendor]
		info.shift = trading()
	for index: int in SELLERS.size():
		if trading() and place == STALL + str(index) and id == SELLERS[index]:
			info.role = "seller"
			info.serving = _at(id, index, true, true)
		elif trading() and place == COUNTER + str(index) and not _depart.has(id):
			info.role = "buyer"
		else:
			continue
		info.product = GOODS[_climate.season][index]
		info.in_stock = _world.economy.stock.get("food", 0) > 0
		break
	var entry: Dictionary = _receipts.get(id, {})
	if entry.get("day", -1) == _world.life.day():
		var buying: bool = id == entry.buyer
		var other: String = entry.seller if buying else entry.buyer
		info.receipt = {"bought": buying, "product": entry.product,
			"coins": -int(entry.coins), "portions": int(entry.portions),
			"other": _world.population.people.get(other, {}).get("name", "a neighbor")}
		if buying and info.get("role") == "buyer":
			info.erase("role")
	return info
