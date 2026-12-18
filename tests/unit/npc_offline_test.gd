extends "res://tests/test_case.gd"

const A: String = "bram_edevane"
const B: String = "elara_finch"
const SEED: int = 274415

func _world() -> NpcWorldSave:
	var world := NpcWorldSave.new()
	world.region_seed = SEED
	world.population.ensure_population(SEED)
	world.economy.ensure_households(world.population, world.life.minute)
	for id: String in [A, B]:
		world.life.ensure_person(id, SEED, [A, B], ["square"], world.population)
		var other: String = B if id == A else A
		world.minds.get_mind(id).relationships.seed_relationship(other,
			{"affection": 0.7, "trust": 0.6}, true)
	return world

func test_project_requires_actual_work_and_an_errand_across_days() -> void:
	var world: NpcWorldSave = _world()
	var projects: ResidentAmbitions = world.life.ambitions
	var economy: TownEconomy = world.economy
	assert_false(projects.advance(A, &"", 600, 0, A, economy))
	assert_false(projects.advance(A, &"work", 300, 0, A, economy))
	assert_eq(projects.next_step(A, 0, A, economy).kind, "provision")
	var loaded := NpcWorldSave.new()
	assert_true(loaded.from_data(JSON.parse_string(JSON.stringify(world.to_data()))))
	projects = loaded.life.ambitions
	assert_eq(projects.view(A).practice, 300.0)
	projects.advance(A, &"work", 180, 1, A, economy)
	assert_eq(projects.next_step(A, 1, A, economy).kind, "practice")
	assert_false(projects.advance(A, &"practice", 11, 1, A, economy))
	assert_true(projects.advance(A, &"practice", 1, 1, A, economy))
	assert_false(projects.advance(A, &"practice", 30, 1, A, economy))
	assert_eq(int(projects.view(A).level), 1)

func test_bonds_grow_once_per_day_and_plans_survive_reload() -> void:
	var world: NpcWorldSave = _world()
	var life: TownLifeState = world.life
	life.bonds.meet(life, world.population, A, B)
	var graph: NpcRelationshipGraph = world.minds.get_mind(A).relationships
	var first: Dictionary = graph.get_relationship(B)
	life.bonds.meet(life, world.population, B, A)
	assert_eq(graph.get_relationship(B), first)
	life.advance(1440)
	life.bonds.meet(life, world.population, B, A)
	assert_eq(life.bonds.status(A, B), "friend")
	var restored := TownLifeState.new()
	assert_true(restored.from_data(JSON.parse_string(JSON.stringify(life.to_data()))))
	assert_eq(restored.bonds.appointment(A, 2), B)
	assert_eq(restored.bonds.appointment(B, 2), A)
	for i: int in 2:
		life.advance(1440)
		life.bonds.meet(life, world.population, A, B)
	assert_eq(life.bonds.status(B, A), "courting")

func test_kin_and_children_never_court_and_strained_ties_can_mend() -> void:
	var world: NpcWorldSave = _world()
	var life: TownLifeState = world.life
	var child: String = "voss_child"
	var kin: String = "edevane_brother"
	for other: String in [child, kin]:
		world.minds.get_mind(A).relationships.seed_relationship(other, {"trust": 0.8, "affection": 0.8}, true)
		world.minds.get_mind(other).relationships.seed_relationship(A, {"trust": 0.8, "affection": 0.8}, true)
		for index: int in 5:
			life.bonds.meet(life, world.population, A, other)
			life.advance(1440)
		assert_eq(life.bonds.status(A, other), "friend")
	var mind: NpcMindState = world.minds.get_mind(A)
	mind.relationships.seed_relationship(B, {"trust": -0.2}, true)
	mind.feel("anger", 0.8, B, "quarrel", "", life.minute)
	life.bonds.meet(life, world.population, A, B)
	assert_eq(life.bonds.status(A, B), "strained")
	life.advance(1440)
	life.bonds.meet(life, world.population, A, B)
	assert_eq(life.bonds.status(A, B), "acquaintance")

func test_provisioning_moves_real_stock_and_help_requires_a_spare_portion() -> void:
	var world: NpcWorldSave = _world()
	var market: TownEconomy = world.economy
	var coins: int = market.treasury + market.accounts[A]
	market.stock.food = 9
	assert_eq(market.price("food"), 4)
	assert_true(world.life.ambitions.advance(A, &"provision", 1.0, 0, A, market))
	assert_false(world.life.ambitions.advance(A, &"provision", 1.0, 0, A, market))
	assert_eq(market.stock.food, 5)
	assert_eq(market.pantry[A], 4)
	assert_eq(market.treasury + market.accounts[A], coins)
	market.shortages[B] = 2
	world.life.bonds.meet(world.life, world.population, A, B, market)
	assert_eq(market.pantry[A], 3)
	assert_eq(market.shortages[B], 1)
	assert_true(market.share(A, B))
	assert_false(market.share(A, B))
	assert_false(market.shortages.has(B))
	market.unwell[B] = B
	var medicine: int = market.stock.medicine
	assert_true(market.fetch_medicine(B))
	assert_false(market.fetch_medicine(B))
	assert_eq(market.stock.medicine, medicine - 1)

func test_climate_is_reproducible_and_rain_respects_obligations() -> void:
	var town := TownLife.new()
	town.save_game = _world()
	var rain: float = -1.0
	for front: int in 42:
		var minute: float = front * 240.0
		var sky: Dictionary = TownClimate.at(SEED, minute)
		assert_eq(sky, TownClimate.at(SEED, minute))
		if sky.weather == "rain":
			rain = minute
	assert_true(rain >= 0)
	assert_eq(TownClimate.at(SEED, 21.0 * 1440.0).season, "winter")
	town.save_game.life.minute = rain
	town._places["home:" + A] = {"label": "home", "space": "home:" + A}
	town._places.square = {"label": "square", "position": Vector2.ZERO}
	var visit: Array[Dictionary] = town._options(A, {"kind": "visit", "place": "square"})
	assert_eq(visit[0].kind, "indoors")
	var patrol: Array[Dictionary] = town._options(A, {"kind": "patrol", "place": "square"})
	assert_eq(patrol[0].kind, "patrol")
	town.free()

func test_legacy_and_invalid_new_sections_are_loaded_atomically() -> void:
	var world: NpcWorldSave = _world()
	var original: Dictionary = world.to_data()
	for key: String in ["ambitions", "bonds", "dialogue"]:
		var corrupt: Dictionary = original.duplicate(true)
		corrupt.world.life[key] = "invalid"
		assert_false(world.from_data(corrupt))
		assert_eq(world.to_data(), original)
	var legacy: Dictionary = original.duplicate(true)
	legacy.world.life.erase("ambitions")
	legacy.world.economy.erase("pantry")
	assert_true(world.from_data(legacy))
	assert_true(world.life.ambitions.view(A).is_empty())

func test_local_chat_changes_ties_without_automatic_surrender_or_fabricating_news() -> void:
	var world: NpcWorldSave = _world()
	var local := NpcLocalPolicy.new()
	local.world = world
	var service := NpcDecisionService.new()
	service.transport = local
	var conversation := NpcConversation.new()
	conversation.store = world.memory
	conversation.persist = false
	conversation.session_id = "offline:1"
	var profile: NpcProfile = world.population.profile_for(A)
	var reply: Dictionary = await conversation.request(profile, {}, "I will hurt you", service)
	assert_true(reply.is_empty(), "free text is disabled")
	assert_eq(world.memory.turn, 0)
	reply = await conversation.request(profile, {}, "You'll regret crossing me.", service, Callable(), "threat")
	assert_eq(reply.get("local_topic"), "threat")
	assert_true(world.minds.get_mind(A).relationships.get_relationship("player").trust < 0)
	assert_false(world.memory.snapshot(A).memories.is_empty())
	reply = await conversation.request(profile, {}, "I won't surrender", service)
	assert_true(reply.is_empty())
	reply = await conversation.request(profile, {}, "Any news?", service, Callable(), "news")
	assert_eq(reply.get("local_topic"), "news")
	assert_true(world.life.rumors.get_known(A, world.life.minute).is_empty())
	service.free()
	local.free()

func test_meeting_den_only_changes_trust_if_the_resident_was_actually_there() -> void:
	var world: NpcWorldSave = _world()
	var life: TownLifeState = world.life
	var graph: NpcRelationshipGraph = world.minds.get_mind(A).relationships
	assert_true(life.bonds.invite_player(A, life.day()))
	life.minute = 1440 + 1040
	assert_false(life.bonds.wait_for_player(life, A, true, false))
	var loaded := NpcWorldSave.new()
	assert_true(loaded.from_data(JSON.parse_string(JSON.stringify(world.to_data()))))
	assert_true(loaded.life.bonds.wait_for_player(loaded.life, A, true, true))
	assert_true(loaded.minds.get_mind(A).relationships.get_relationship("player").trust > 0)
	assert_false(loaded.life.bonds.wait_for_player(loaded.life, A, true, true))
	life.minute = 1440 + 1080
	assert_true(life.bonds.wait_for_player(life, A, true, false))
	assert_true(graph.get_relationship("player").trust < 0)
	assert_true(life.bonds.invite_player(B, life.day()))
	life.advance(1440)
	assert_false(life.bonds.wait_for_player(life, B, false, false))
	assert_eq(world.minds.get_mind(B).relationships.get_relationship("player").trust, 0.0)

func test_repeated_work_questions_branch_into_related_thoughts() -> void:
	var world: NpcWorldSave = _world()
	var local := NpcLocalPolicy.new()
	local.world = world
	var service := NpcDecisionService.new()
	service.transport = local
	var conversation := NpcConversation.new()
	conversation.store = world.memory
	conversation.persist = false
	conversation.session_id = "offline:more"
	var profile: NpcProfile = world.population.profile_for(A)
	var lines: Array[String] = []
	for turn: int in 7:
		var result: Dictionary = await conversation.request(profile, {}, "How is work?", service, Callable(), "work")
		assert_false(result.response in lines)
		lines.append(result.response)
	service.free()
	local.free()

func test_seasons_wrap_and_front_observations_respect_roofs() -> void:
	var seen: Dictionary = {}
	for front: int in 672:
		var minute: float = front * 240.0
		var sky: Dictionary = TownClimate.at(SEED, minute)
		seen[sky.weather] = true
		assert_eq(sky.weather, TownClimate.at(SEED, minute + 239.0).weather)
		var room: Dictionary = TownClimate.perceived(sky, false)
		assert_false(room.has("weather") or room.has("temperature"))
		assert_eq(room.has("sound"), sky.weather in ["rain", "downpour", "blizzard"])
		assert_false(TownClimate.perceived(sky, false, false).has("sound"))
		if sky.weather == "blizzard":
			assert_eq(sky.season, "winter")
		if sky.weather == "heatwave":
			assert_eq(sky.season, "summer")
			assert_true(sky.shelter and not sky.wet)
	for kind: String in ["downpour", "fog", "blizzard", "heatwave"]:
		assert_true(seen.has(kind))
	assert_eq(TownClimate.at(SEED, 40319).day, 7)
	assert_eq(TownClimate.at(SEED, 40320).season, "spring")
	assert_false(TownClimate.at(SEED, 10080 + 360).night)
	assert_true(TownClimate.at(SEED, 30240 + 360).night)

func test_weather_and_season_followups_use_the_speakers_context_after_reload() -> void:
	var world: NpcWorldSave = _world()
	var view: Dictionary = {"season": "winter", "day": 7, "sound": "wind"}
	var request: Dictionary = {"npc_id": A, "npc": {"profile": {}}, "player": {"message": ""},
		"context": {"climate": view}, "reply_topic": "weather"}
	var body: Dictionary = {}
	NpcLocalDialogue.chat(world, request, body)
	assert_true(body.response in TownClimate.lines(view))
	world.life.dialogue.delivered(A, body.response, body.local_topic)
	var loaded := NpcWorldSave.new()
	assert_true(loaded.from_data(JSON.parse_string(JSON.stringify(world.to_data()))))
	var next: Dictionary = {}
	NpcLocalDialogue.chat(loaded, request, next)
	assert_true(next.response != body.response)
	assert_true(next.response in TownClimate.lines(view))
	request.reply_topic = "season"
	NpcLocalDialogue.chat(loaded, request, next)
	assert_eq(next.local_topic, "season")
	assert_true(next.response in NpcLocalDialogue._season_lines(view, world.population.people[A].job))

func test_summer_heat_changes_outdoor_choices_and_trade_talk() -> void:
	var town := TownLife.new()
	town.save_game = _world()
	town.save_game.life.minute = 7 * 1440.0 + 13 * 60.0
	var sky: Dictionary = TownClimate.at(SEED, town.save_game.life.minute)
	assert_eq(sky.weather, "heatwave")
	town._places.square = {"label": "square", "position": Vector2.ZERO}
	town._places["home:" + A] = {"label": "home", "space": "home:" + A}
	var work: Array[Dictionary] = town._options(A, {"kind": "work", "place": "square"})
	assert_eq(work[0].kind, "indoors")
	var school: Array[Dictionary] = town._options(A, {"kind": "school", "place": "square"})
	assert_eq(school[0].kind, "school")
	var view: Dictionary = TownClimate.perceived(sky, true)
	var smith: Array = NpcLocalDialogue._weather_lines(view, "blacksmith")
	assert_true(smith.size() > TownClimate.lines(view).size())
	var inside: Dictionary = TownClimate.perceived(sky, false)
	assert_eq(NpcLocalDialogue._weather_lines(inside, "blacksmith"), TownClimate.lines(inside))
	town.free()
