class_name TownEconomy
extends RefCounted

## Closed coin supply, household budgets, market inventory and pantry reserves.
## Production requires accumulated work; settlement is once per completed game day.
const PRICES: Dictionary = {"grain": 1, "flour": 2, "food": 2, "wood": 2,
	"herbs": 2, "cloth": 3, "tools": 4, "medicine": 4, "leather": 3, "jewelry": 6}
# Output, units per four work hours, input, input units. Empty output denotes a service.
const RECIPES: Dictionary = {
	"farmer": ["grain", 24, "", 0], "farmhand": ["grain", 18, "", 0],
	"miller": ["flour", 18, "grain", 18], "baker": ["food", 24, "flour", 12],
	"cooker": ["food", 24, "flour", 12], "fisher": ["food", 14, "", 0],
	"butcher": ["food", 12, "", 0], "herb gatherer": ["herbs", 10, "", 0],
	"carpenter": ["wood", 10, "", 0], "apprentice carpenter": ["wood", 6, "", 0],
	"cooper": ["tools", 4, "wood", 4], "blacksmith": ["tools", 5, "wood", 3],
	"alchemist": ["medicine", 5, "herbs", 5], "tailor": ["cloth", 6, "", 0],
	"weaver": ["cloth", 8, "", 0], "dyer": ["cloth", 6, "herbs", 2],
	"furrier": ["leather", 6, "", 0], "leatherworker": ["leather", 5, "", 0],
	"jeweller": ["jewelry", 2, "", 0],
}
var accounts: Dictionary = {}
var stock: Dictionary = {}
var work_minutes: Dictionary = {}
var shortages: Dictionary = {}
var pantry: Dictionary = {}
## Household -> person who needs rest today. Cold homes and food shortages increase risk.
var unwell: Dictionary = {}
var cold_homes: Dictionary = {}
var treasury: int = 6000
var settled_day: int = -1
var ledger: Array[Dictionary] = []

func ensure_households(population: TownPopulation, minute: float) -> void:
	if stock.is_empty():
		for good: String in PRICES:
			stock[good] = 100 if good == "food" else 40
	for id: String in population.people:
		var household: String = population.household_for(id)
		if not accounts.has(household):
			accounts[household] = 120
	if settled_day < 0:
		settled_day = floori(minute / 1440.0) - 1

## Scarcity raises prices. An oversupplied market sells below the usual price.
func price(good: String) -> int:
	var base: int = PRICES.get(good, 0)
	var units: int = int(stock.get(good, 0))
	var normal: int = 100 if good == "food" else 40
	if units < normal / 4:
		return base * 2
	if units > normal * 2:
		return maxi(1, base - 1)
	return base

## Rotate the shopping errand among working-age household members once a day.
func shopper(population: TownPopulation, house: String, day: int, dead: Array[String]) -> String:
	var adults: Array[String] = []
	for id: String in population.members_of(house):
		var person: Dictionary = population.people[id]
		if person.age >= 16 and id not in dead and person.job != "guard" and id != unwell.get(house):
			adults.append(id)
	return adults[day % adults.size()] if not adults.is_empty() else ""

func needs_supplies(house: String) -> bool:
	return int(shortages.get(house, 0)) > 0 or int(pantry.get(house, 0)) < 2

func can_buy(house: String, good: String) -> bool:
	return PRICES.has(good) and int(stock.get(good, 0)) > 0 and int(accounts.get(house, 0)) >= price(good)

# Spend the household's own money and remove the goods in the same operation.
func _buy(house: String, good: String, wanted: int, reason: String) -> int:
	if wanted <= 0 or not can_buy(house, good):
		return 0
	var cost: int = price(good)
	var units: int = mini(wanted, mini(int(stock[good]), int(accounts[house]) / cost))
	stock[good] -= units
	accounts[house] -= units * cost
	treasury += units * cost
	_entry(reason, house, -units * cost)
	return units

func provision(house: String, sale: Dictionary = {}) -> int:
	if not sale.is_empty() and (not accounts.has(sale.vendor_house) or sale.vendor_house == house):
		return 0
	var missing: int = int(shortages.get(house, 0))
	var amount: int = _buy(house, "food", missing + maxi(0, 4 - int(pantry.get(house, 0))), "provisions")
	if amount <= 0:
		return 0
	_store_food(house, amount)
	if not sale.is_empty():
		# The seller keeps one coin from the proceeds. No money is created.
		var entry: Dictionary = ledger.back()
		sale.portions = amount
		sale.coins = entry.coins
		entry.merge({"buyer": sale.buyer, "seller": sale.seller, "product": sale.product,
			"portions": amount})
		entry.day = sale.day
		treasury -= 1
		accounts[sale.vendor_house] += 1
		_entry("stall_fee", sale.vendor_house, 1)
		ledger.back().day = sale.day
	return amount

func _store_food(house: String, amount: int) -> void:
	var missing: int = int(shortages.get(house, 0))
	if missing <= amount:
		shortages.erase(house)
	else:
		shortages[house] = missing - amount
	pantry[house] = int(pantry.get(house, 0)) + maxi(0, amount - missing)

## One spare portion can change hands in person. A struggling family keeps its last two.
func share(donor: String, receiver: String) -> bool:
	if donor == receiver or int(pantry.get(donor, 0)) <= 2 or not shortages.has(receiver):
		return false
	pantry[donor] -= 1
	_store_food(receiver, 1)
	_entry("gift", receiver, 0)
	return true

func record_work(id: String, minutes: float) -> void:
	if minutes > 0 and is_finite(minutes):
		work_minutes[id] = minf(600, float(work_minutes.get(id, 0)) + minutes)

func settle(minute: float, population: TownPopulation, dead: Array[String],
		season: String = "spring", ambitions: ResidentAmbitions = null) -> void:
	var completed_day: int = floori(minute / 1440.0) - 1
	if completed_day <= settled_day:
		return
	# No offline production or repeated payouts for skipped clock days.
	settled_day = completed_day
	shortages.clear()
	unwell.clear()
	cold_homes.clear()
	var needs: Dictionary = {}
	var ids: Array = population.people.keys()
	ids.sort()
	# Raw harvests enter the market before processing, then flour before baking.
	ids.sort_custom(func(a: String, b: String) -> bool:
		return _stage(population.people[a].job) < _stage(population.people[b].job))
	for id: String in ids:
		if id in dead:
			continue
		var person: Dictionary = population.people[id]
		var house: String = person.household
		needs[house] = int(needs.get(house, 0)) + (1 if person.age < 16 else 2)
		var hours: int = mini(8, int(float(work_minutes.get(id, 0)) / 60.0))
		if person.age < 16 or hours == 0:
			continue
		var recipe: Array = RECIPES.get(person.job, ["", 0, "", 0])
		var output: String = String(recipe[0])
		var input: String = String(recipe[2])
		var batches: int = hours / 4
		# A good the ledger does not track has no stock: nothing to consume, nothing to add.
		if not input.is_empty():
			var input_units: int = maxi(1, int(recipe[3]))
			batches = mini(batches, int(stock.get(input, 0)) / input_units)
			if stock.has(input):
				stock[input] = int(stock[input]) - batches * input_units
		var units: int = batches * int(recipe[1]) if output.is_empty() or stock.has(output) else 0
		var earned: int = hours * 2 if output.is_empty() else units * price(output)
		if units > 0 and not output.is_empty():
			stock[output] = int(stock[output]) + units
		if ambitions != null and earned > 0:
			# A practiced resident can command a modest premium, paid from the same treasury.
			earned += mini(4, int(ambitions.view(id).get("level", 0)))
		var paid: int = mini(treasury, earned)
		treasury -= paid
		accounts[house] = int(accounts.get(house, 0)) + paid
		_entry("income", house, paid)
	# Rotate first access to scarce goods each day.
	var houses: Array = needs.keys()
	houses.sort()
	for index: int in houses.size():
		var house: String = houses[(index + completed_day) % houses.size()]
		var stored: int = mini(int(pantry.get(house, 0)), int(needs[house]))
		pantry[house] = int(pantry.get(house, 0)) - stored
		var portions: int = stored + _buy(house, "food", int(needs[house]) - stored, "food")
		if portions < needs[house]:
			shortages[house] = int(needs[house]) - portions
		if season == "winter" and _buy(house, "wood", 1, "firewood") == 0:
			cold_homes[house] = true
		if shortages.has(house) or cold_homes.has(house):
			var members: Array[String] = population.members_of(house)
			var roll: int = hash([house, completed_day, "illness"])
			if roll % 3 == 0:
				for step: int in members.size():
					var resident: String = members[(roll + step) % members.size()]
					if not resident in dead and population.people[resident].job != "guard":
						unwell[house] = resident
						break
	work_minutes.clear()

func fetch_medicine(house: String) -> bool:
	if not unwell.has(house) or _buy(house, "medicine", 1, "medicine") == 0:
		return false
	unwell.erase(house)
	return true

static func _stage(job: String) -> int:
	var recipe: Array = RECIPES.get(job, [])
	if recipe.is_empty() or recipe[2] == "":
		return 0
	return 2 if recipe[2] == "flour" else 1

func context(household: String) -> Dictionary:
	return {"household_coins": int(accounts.get(household, 0)),
		"missing_food_portions": int(shortages.get(household, 0)),
		"pantry": int(pantry.get(household, 0)), "food_price": price("food"),
		"last_settled_day": settled_day, "trade_available": can_buy(household, "food")}

func _entry(kind: String, household: String, coins: int) -> void:
	ledger.append({"day": settled_day, "kind": kind, "household": household, "coins": coins})
	while ledger.size() > 96:
		ledger.pop_front()

func to_data() -> Dictionary:
	var data: Dictionary = {"version": 1, "accounts": accounts.duplicate(), "stock": stock.duplicate(),
		"work_minutes": work_minutes.duplicate(), "shortages": shortages.duplicate(),
		"treasury": treasury, "settled_day": settled_day, "ledger": ledger.duplicate(true)}

	if not unwell.is_empty():
		data.unwell = unwell.duplicate()
	if not cold_homes.is_empty():
		data.cold_homes = cold_homes.duplicate()
	if not pantry.is_empty():
		data.pantry = pantry.duplicate()
	return data

func from_data(data: Variant) -> bool:
	if not data is Dictionary or data.get("version") != 1:
		return false
	data = {"pantry": {}}.merged(data, true)
	for field: String in ["accounts", "stock", "work_minutes", "shortages", "pantry"]:
		if not data.get(field) is Dictionary or data[field].size() > 512:
			return false
		for id: Variant in data[field]:
			var value: Variant = data[field][id]
			if not id is String or id.is_empty() or not TownLifeState._number(value) or value < 0 or value > 100000000:
				return false
			if field != "work_minutes" and not NpcMemory.is_integer(value):
				return false
	if not data.stock.is_empty():
		if data.stock.size() != PRICES.size():
			return false
		for good: String in PRICES:
			if not data.stock.has(good):
				return false
	if not NpcMemory.is_integer(data.get("treasury")) or data.treasury < 0 \
		or not NpcMemory.is_integer(data.get("settled_day")) or data.settled_day < -1 \
		or not data.get("ledger") is Array or data.ledger.size() > 96:
		return false
	for entry: Variant in data.ledger:
		if not entry is Dictionary or not NpcMemory.is_integer(entry.get("day")) \
			or not NpcMemory.is_integer(entry.get("coins")) or not entry.get("kind") is String \
			or not entry.get("household") is String:
			return false
		if entry.has("product") or entry.has("buyer") or entry.has("seller"):
			if entry.kind != "provisions" or entry.coins >= 0 or entry.day < 0 \
					or not NpcMemory.is_integer(entry.get("portions")) or entry.portions <= 0:
				return false
			for key: String in ["buyer", "seller", "product"]:
				if not entry.get(key) is String or entry[key].is_empty() or entry[key].length() > 80:
					return false
	for field: String in ["unwell", "cold_homes"]:
		var records: Variant = data.get(field, {})
		if not records is Dictionary or records.size() > 512:
			return false
		for house: Variant in records:
			if not house is String or not data.accounts.has(house):
				return false
			if field == "unwell" and (not records[house] is String or records[house].length() > 200):
				return false
			if field == "cold_homes" and not records[house] is bool:
				return false
	unwell = data.get("unwell", {}).duplicate()
	cold_homes = data.get("cold_homes", {}).duplicate()
	accounts = data.accounts.duplicate()
	stock = data.stock.duplicate()
	work_minutes = data.work_minutes.duplicate()
	shortages = data.shortages.duplicate()
	pantry = data.pantry.duplicate()
	treasury = int(data.treasury)
	settled_day = int(data.settled_day)
	ledger.assign(data.ledger.duplicate(true))
	return true
