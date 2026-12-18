extends "res://tests/test_case.gd"

func _world() -> Array:
	var population := TownPopulation.new()
	population.ensure_population(1)
	var economy := TownEconomy.new()
	economy.ensure_households(population, 480)
	return [population, economy]

func _coins(economy: TownEconomy) -> int:
	var total: int = economy.treasury
	for coins: int in economy.accounts.values():
		total += coins
	return total

func test_settlement_with_a_missing_input_stock_neither_errors_nor_creates_coins() -> void:
	var world: Array = _world()
	var population: TownPopulation = world[0]
	var economy: TownEconomy = world[1]
	var total: int = _coins(economy)
	economy.stock.erase("grain")
	economy.stock.erase("flour")
	for id: String in population.people:
		economy.record_work(id, 480)
	economy.settle(1440, population, [])
	assert_eq(_coins(economy), total)
	assert_false(economy.stock.has("grain"), "an untracked good is not invented")
	for coins: int in economy.accounts.values():
		assert_true(coins >= 0)

func test_settlement_with_no_food_stock_records_shortages() -> void:
	var world: Array = _world()
	var population: TownPopulation = world[0]
	var economy: TownEconomy = world[1]
	economy.stock.erase("food")
	economy.settle(1440, population, [])
	assert_false(economy.shortages.is_empty())
	assert_false(economy.stock.has("food"))

func test_only_recorded_work_is_paid_and_pay_is_not_repeated() -> void:
	var world: Array = _world()
	var population: TownPopulation = world[0]
	var economy: TownEconomy = world[1]
	economy.record_work("holt_child_a", 600)
	economy.settle(1440, population, [])
	assert_false(economy.ledger.any(func(entry: Dictionary) -> bool:
		return entry.kind == "income" and entry.household == population.household_for("holt_child_a") and entry.coins > 0),
		"children are never paid")
	economy.record_work("rowan_father", 480)
	economy.settle(1440, population, [])
	assert_true(economy.work_minutes.has("rowan_father"), "the same day settles once")

func test_market_sale_transfers_stock_and_fee_once_and_keeps_the_receipt() -> void:
	var world: Array = _world()
	var population: TownPopulation = world[0]
	var economy: TownEconomy = world[1]
	var coins: int = _coins(economy)
	var projects := ResidentAmbitions.new()
	var id: String = "bram_edevane"
	projects.enroll(id, population.people[id])
	var sale: Dictionary = {"buyer": id, "seller": "ash_partner", "vendor_house": "watch_house",
		"product": "oat rolls", "day": 0}
	assert_true(projects.advance(id, &"provision", 4, 0, id, economy, sale))
	assert_false(projects.advance(id, &"provision", 4, 0, id, economy, sale))
	assert_eq(economy.accounts[id], 112)
	assert_eq(economy.accounts.watch_house, 121)
	assert_eq(economy.pantry[id], 4)
	assert_eq(economy.stock.food, 96)
	assert_eq(_coins(economy), coins)
	var restored := TownEconomy.new()
	assert_true(restored.from_data(JSON.parse_string(JSON.stringify(economy.to_data()))))
	assert_eq(restored.ledger[0].product, "oat rolls")
	assert_eq(restored.ledger[0].seller, "ash_partner")
	var corrupt: Dictionary = economy.to_data()
	corrupt.ledger[0].erase("buyer")
	assert_false(restored.from_data(corrupt))

func test_stallholders_take_separate_breaks_and_have_four_seasonal_menus() -> void:
	var population: TownPopulation = _world()[0]
	const Market = preload("res://game/world/life/town_market.gd")
	var end: int = 0
	for index: int in Market.SELLERS.size():
		var id: String = Market.SELLERS[index]
		var plan: Array[Dictionary] = TownResidentSchedule.generate(population, id, 42, 0, ["square"])
		assert_true(plan[3].minute > end)
		assert_eq(plan[3].kind, "meal")
		end = plan[4].minute
		var products: Array[String] = []
		for season: String in TownClimate.SEASONS:
			var item: String = Market.GOODS[season][index]
			assert_false(item in products)
			products.append(item)
