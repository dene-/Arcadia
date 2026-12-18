class_name TownLife
extends Node

## Scene-owned application coordinator. Planning, movement, social sessions and saves have separate owners.
## Each resident's NpcBrain is the only locomotion and sleep authority; planners here, the watch and
## funerals only request tasks from it and let its priorities settle conflicts.

## A repeat sighting of the same target is recorded only after it moved, changed space or this long.
const SIGHTING_MOVE_PIXELS: float = 16.0
const SIGHTING_REFRESH_MINUTES: float = 30.0
## Commitment-driven activities: a search for a relative and a visit to a known grave.
const CHECK_RELATIVE: String = "check_relative"
const VISIT_GRAVE: String = "visit_grave"
## Ad-hoc places: where a relative was last seen, and the grave of a deceased resident.
const SEEN_PREFIX: String = "seen:"
const GRAVE_PREFIX: String = "grave:"
## A visitor stands this far below the grave marker.
const GRAVE_STAND_OFFSET := Vector2(0, 12)

@export_range(0.0, 10.0, 0.1) var minutes_per_second: float = 1.5
@export_range(1, 12, 1) var max_decision_workers: int = 4
var save_game: NpcWorldSave
## Writes `save_game`; this node refreshes positions and task checkpoints before each write.
var saves: NpcSaveCoordinator
var decisions: NpcDecisionService
var navigation := TownNavigation.new()
var encounters: TownEncounters
var buildings: TownBuildings
var watch: TownWatch
var funerals: TownFunerals
## One tuning resource shared by every resident's brain.
var tuning := NpcBehaviorTuning.new()
var _actors: Dictionary[String, BaseNpc] = {}
var _brains: Dictionary[String, NpcBrain] = {}
# id -> "origin|response" of the last safety task requested, so one concern asks only once.
var _safety_keys: Dictionary = {}
var _places: Dictionary[String, Dictionary] = {}
var _public_people: Array[Dictionary] = []
var _pending: Dictionary = {}
var _revisions: Dictionary = {}
var _tick: float = 0.0
# Game hour whose memory and receipt upkeep already ran.
var _maintained_hour: int = -1
# (observer|target) -> {space, position, minute}: last sighting recorded, to throttle re-recording.
var _sighted: Dictionary = {}
# observer|deceased -> true once the observer has seen that grave this session.
var _graves_seen: Dictionary = {}
var _initialized: bool = false
# id -> sociability trait, read once: needs advance every frame.
var _sociability: Dictionary[String, float] = {}
var _light: CanvasModulate
var _atmosphere: RegionAtmosphere
var _clock: Label
var _climate: Dictionary = {}
var _environment_minute: int = -1
var market := preload("res://game/world/life/town_market.gd").new()
var _props: Dictionary[String, ResidentProps] = {}

func _ready() -> void:
	set_process(false)
	var cognition: Node = get_node("/root/NpcCognition")
	save_game = cognition.save_game
	save_game.population.ensure_population(save_game.region_seed)
	save_game.economy.ensure_households(save_game.population, save_game.life.minute)
	decisions = cognition.decisions
	saves = cognition.saves
	decisions.request_settled.connect(_on_request_settled)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var navigation_world: WorldNavigation = get_parent().get_node("WorldNavigation")
	if not navigation_world.outdoors.ready:
		await navigation_world.initialized
	navigation = navigation_world.outdoors
	var bodies: Array[RID] = []
	for actor: Node in get_tree().get_nodes_in_group("interactables") + get_tree().get_nodes_in_group("players"):
		if actor is PhysicsBody2D and not actor.get_rid() in bodies:
			bodies.append(actor.get_rid())
	buildings = get_parent().get_node("Buildings")
	buildings.prepare_navigation(navigation, bodies)
	for player: Node2D in get_tree().get_nodes_in_group(&"players"):
		navigation.register("player:%d" % player.get_instance_id(), player)
	_build_places()
	var ids: Array[String] = []
	for npc: BaseNpc in get_tree().get_nodes_in_group(&"town_residents"):
		if npc.health <= 0 or npc.is_queued_for_deletion():
			continue
		var id: String = String(npc.get_npc_profile().npc_id)
		_actors[id] = npc
		navigation.register(id, npc)
		_revisions[id] = npc.life_revision
		ids.append(id)
	ids.sort()
	market.setup(save_game, _actors, _places, get_parent())
	encounters = TownEncounters.new()
	encounters.state = save_game.life
	encounters.population = save_game.population
	encounters.economy = save_game.economy
	encounters.store = save_game.memory
	encounters.decisions = decisions
	encounters.seed_value = save_game.get_npc_seed()
	encounters.saves = saves
	encounters.brains = brain_for
	encounters.tuning = tuning
	add_child(encounters)
	for id: String in ids:
		var npc: BaseNpc = _actors[id]
		save_game.life.ensure_person(id, save_game.get_npc_seed(), ids, ["market", "garden", "square"],
			save_game.population, save_game.dead_npcs)
		npc.daily_routine = NpcDailyRoutine.new()
		npc.daily_routine.navigation = navigation
		npc.daily_routine.npc_id = id
		buildings.restore(npc, id, save_game.life.get_person(id))
		_add_brain(npc, id)
		if DisplayServer.get_name() != "headless":
			var props := ResidentProps.new()
			props.setup(npc, _brains[id], save_game.population.people[id].job, id)
			npc.add_child(props)
			_props[id] = props
		_revisions[id] = npc.life_revision
		_update_context(npc, id)
	_bootstrap_knowledge(ids)
	watch = TownWatch.new()
	watch.life = self
	add_child(watch)
	funerals = TownFunerals.new()
	funerals.name = "Funerals"
	funerals.life = self
	add_child(funerals)
	for id: String in ids:
		_restore_brain(_actors[id], id)
	_atmosphere = get_parent().get_node("Atmosphere")
	_light = _atmosphere.ambient
	var overlay := CanvasLayer.new()
	add_child(overlay)
	# Keep the season and absolute day together on the health bar row.
	_clock = Label.new()
	_clock.theme = preload("res://assets/art/ui/theme.tres")
	_clock.theme_type_variation = &"HudTag"
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(_clock)
	_clock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_clock.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_clock.offset_left = -119
	_clock.offset_right = -5
	_clock.offset_top = 5
	_clock.offset_bottom = 17
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	buildings.player_space_changed.connect(_update_environment)
	_update_environment()
	if OS.is_debug_build():
		var menu := preload("res://game/ui/climate_debug.gd").new()
		add_child(menu)
		menu.changed.connect(set_debug_climate)
	_initialized = true
	saves.add_snapshot_hook(_snapshot)
	saves.write_failed.connect(_on_write_failed)
	saves.request(&"town_ready")
	set_process(true)

func _process(delta: float) -> void:
	var elapsed_minutes: float = delta * minutes_per_second
	save_game.life.advance(elapsed_minutes)
	if floori(save_game.life.minute) != _environment_minute:
		_update_environment()
	funerals.advance(delta)
	save_game.economy.settle(save_game.life.minute, save_game.population, save_game.dead_npcs,
		TownClimate.SEASONS[TownClimate.season_index(save_game.life.minute - 1440.0)],
		save_game.life.ambitions)
	_tick += delta
	for id: String in _actors.keys():
		if not is_instance_valid(_actors[id]):
			navigation.release(id)
			_actors.erase(id)
			_brains.erase(id)
			continue
		var npc: BaseNpc = _actors[id]
		if npc.health <= 0:
			_brains[id].interrupt(NpcTask.Interrupt.DEATH)
			navigation.release(id)
			buildings.release(npc, id)
			_actors.erase(id)
			_brains.erase(id)
			continue
		if _revisions[id] != npc.life_revision:
			_revisions[id] = npc.life_revision
			save_game.life.interrupt(id)
		npc.daily_routine.update(npc.global_position, delta, not npc.can_follow_routine())
		if npc.earns_work_credit():
			save_game.economy.record_work(id, elapsed_minutes)
		_advance_needs(npc, id, elapsed_minutes)
		buildings.advance(npc, id)
		_brains[id].advance(save_game.life.minute, elapsed_minutes)
		var running: NpcTask = _brains[id].controller.current
		if running is NpcGuardTask:
			_show_activity(running, npc.daily_routine) # Its phase changes between transitions.
		# Door transfers and scheduled waking belong to the running task, not an interruption.
		_revisions[id] = npc.life_revision
	if _tick < 1.0:
		return
	var minutes: float = _tick * minutes_per_second
	_tick = 0.0
	var ids: Array[String] = _actors.keys()
	ids.sort()
	market.tick()
	_record_sightings(ids)
	for id: String in ids:
		var npc: BaseNpc = _actors[id]
		save_game.life.ensure_person(id, save_game.get_npc_seed(), ids, ["market", "garden", "square"],
			save_game.population, save_game.dead_npcs)
		_advance_projects(id, npc, minutes)
		# Each system only requests tasks; the brain's priorities settle who moves the resident.
		watch.maintain(npc, id)
		funerals.maintain(npc, id)
		_maintain_safety(npc, id)
		_maintain_commitments(id)
		_update_context(npc, id)
		if _routine_due(id) and npc.can_follow_routine() and not encounters.is_busy(id) \
			and not _pending.has(id) and _pending.size() < max_decision_workers:
			_plan_routine(npc, id)
	var available: Array[BaseNpc] = []
	for id: String in ids:
		var npc: BaseNpc = _actors[id]
		if not funerals.is_assigned(id) and not npc.alert_response.active() and npc.can_speak_reaction():
			available.append(npc)
	encounters.mingle(available)
	var hour: int = floori(save_game.life.minute / 60.0)
	if hour != _maintained_hour:
		_maintained_hour = hour
		save_game.memory.maintain(save_game.life.rumors.live_origins(save_game.life.minute),
			save_game.life.minute)
		saves.request(&"hourly_upkeep")

func _advance_projects(id: String, npc: BaseNpc, minutes: float) -> void:
	var task: NpcTask = _brains[id].controller.current
	var activity: StringName = &""
	if task is NpcRoutineTask and npc.can_follow_routine() and not npc.is_sleeping():
		activity = task.confirmed_engagement()
	elif task is NpcGuardTask and npc.earns_work_credit():
		activity = &"patrol"
	var life: TownLifeState = save_game.life
	if market.serve(id, activity, minutes):
		saves.request(&"market_sale")
	if life.bonds.appointment(id, life.day()) == "player":
		var arrived: bool = activity == &"visit" and life.planned_place(id) == "square"
		var player := get_tree().get_first_node_in_group(&"players") as BasePlayer
		var seen: bool = arrived and player != null and player.health > 0 \
			and player.global_position.distance_to(npc.global_position) <= 48.0 \
			and NpcPerception.can_see(npc, player)
		if life.bonds.wait_for_player(life, id, arrived, seen):
			saves.request(&"appointment")
	if activity == &"medicine":
		var house: String = save_game.population.household_for(id)
		var patient: String = save_game.economy.unwell.get(house, "")
		if save_game.economy.fetch_medicine(house):
			var mind: NpcMindState = save_game.minds.get_mind(patient)
			mind.relationships.apply_delta(id, {"trust": 0.06, "affection": 0.08},
				"care:%s:%d" % [id, save_game.life.day()])
			save_game.life.interrupt(id)
			saves.request(&"family_care")
	if activity != &"provision" and save_game.life.ambitions.advance(id, activity, minutes,
			save_game.life.day(), save_game.population.household_for(id), save_game.economy):
		saves.request(&"resident_project")

func set_debug_climate(season: int, weather: String) -> void:
	if not OS.is_debug_build() or season < -1 or season >= TownClimate.SEASONS.size():
		return
	if not weather.is_empty() and weather not in TownClimate.WEATHER:
		return
	save_game.life.debug_season = season
	save_game.life.debug_weather = weather
	_update_environment()

func _update_environment() -> void:
	_environment_minute = floori(save_game.life.minute)
	var lighting: InteriorLighting
	for player: BasePlayer in get_tree().get_nodes_in_group(&"players"):
		if buildings.rooms.has(player.world_space):
			lighting = buildings.rooms[player.world_space].lighting
			break
	var previous: Dictionary = _climate
	_climate = save_game.life.climate_at(save_game.region_seed, save_game.life.minute)
	_clock.text = "%s  %s" % [String(_climate.season).capitalize(), save_game.life.clock_text()]
	for id: String in _actors:
		var npc: BaseNpc = _actors[id]
		if not is_instance_valid(npc):
			continue
		npc.local_climate = _climate
		if not previous.is_empty() and previous.shelter != _climate.shelter:
			var activity: String = save_game.life.get_person(id).activity
			if activity == "indoors" or (npc.world_space == &"outdoors" and _climate.shelter
					and activity in ["work", "play", "walk", "visit", "socialize"]):
				save_game.life.interrupt(id)
	market.update_sky(_climate)
	_atmosphere.set_minute(save_game.life.minute, lighting, _climate.weather,
		save_game.life.debug_season)
	for id: String in _props:
		if is_instance_valid(_props[id]):
			_props[id].climate = _climate

func _exit_tree() -> void:
	if save_game != null:
		save_game.life.debug_season = -1
		save_game.life.debug_weather = ""
	decisions.request_settled.disconnect(_on_request_settled)
	for request_id: String in _pending.values():
		decisions.cancel(request_id)
	if _initialized:
		saves.flush(&"scene_exit")
		saves.remove_snapshot_hook(_snapshot)
		saves.write_failed.disconnect(_on_write_failed)
	for id: String in _actors:
		if is_instance_valid(_actors[id]):
			_actors[id].daily_routine = null

func _bootstrap_knowledge(ids: Array[String]) -> void:
	var guards: Array[String] = []
	for id: String in save_game.population.people:
		if save_game.population.people[id].get("job") == "guard":
			guards.append(id)
	guards.sort()
	for id: String in ids:
		save_game.minds.get_mind(id).knowledge.bootstrap_public(id, save_game.population.people, _places, guards)

# Residents learn where others are only by seeing them; every record is a first-hand sighting.
func _record_sightings(ids: Array[String]) -> void:
	var minute: float = save_game.life.minute
	var targets: Array[BaseActor] = []
	var target_ids: Array[String] = []
	for id: String in ids:
		targets.append(_actors[id])
		target_ids.append(id)
	for player: Node in get_tree().get_nodes_in_group(&"players"):
		if player is BaseActor and (player as BaseActor).health > 0:
			targets.append(player)
			target_ids.append("player")
	var graves: Dictionary[String, Vector2] = funerals.cemetery.graves()
	for id: String in ids:
		var observer: BaseNpc = _actors[id]
		if observer.health <= 0 or observer.is_sleeping():
			continue
		var knowledge: NpcKnowledge = save_game.minds.get_mind(id).knowledge
		var radius: float = NpcPerception.sight_range(observer)
		for index: int in targets.size():
			var target: BaseActor = targets[index]
			var target_id: String = target_ids[index]
			if target == observer or not is_instance_valid(target) \
					or observer.world_space != target.world_space \
					or observer.global_position.distance_to(target.global_position) > radius \
					or not _sighting_due(id, target_id, target, minute) \
					or not NpcPerception.can_see(observer, target):
				continue
			if knowledge.record_sighting(target_id, String(target.world_space), target.global_position,
					minute, "sighting:%s:%s:%d" % [id, target_id, int(minute * 10.0)]):
				_sighted["%s|%s" % [id, target_id]] = {"space": target.world_space,
					"position": target.global_position, "minute": minute}
		if observer.world_space != &"outdoors":
			continue
		for deceased: String in graves:
			var key: String = "%s|%s" % [id, deceased]
			if not _graves_seen.has(key) and NpcPerception.can_see_point(observer, &"outdoors", graves[deceased]):
				_graves_seen[key] = true
				get_node("/root/NpcCognition").see_grave(id, deceased, graves[deceased])

func _sighting_due(observer_id: String, target_id: String, target: BaseActor, minute: float) -> bool:
	var last: Variant = _sighted.get("%s|%s" % [observer_id, target_id])
	if not last is Dictionary:
		return true
	return last["space"] != target.world_space \
		or minute - float(last["minute"]) >= SIGHTING_REFRESH_MINUTES \
		or (last["position"] as Vector2).distance_to(target.global_position) > SIGHTING_MOVE_PIXELS

func _build_places() -> void:
	var town: Dictionary = get_parent().layout.town
	_places = {"square": {"label": "Rekala square", "position": town.square},
		"market": {"label": "the market stalls", "position": town.market},
		"garden": {"label": "the farm garden", "position": town.garden}}
	_places["playground"] = {"label": "the children's play green", "position": town.playground}
	for index: int in range(4):
		_places["patrol:%d" % index] = {"label": "village watch route", "position":
			town[["patrol_west", "patrol_north", "patrol_east", "patrol_south"][index]]}
	# Lessons happen inside the schoolhouse: every child has a desk of its own.
	var school: NpcInterior = buildings.rooms[&"school"]
	var pupils: Array[String] = []
	for id: String in save_game.population.people:
		if save_game.population.people[id].age < 16:
			pupils.append(id)
	pupils.sort()
	var desks: Dictionary = {}
	for index: int in range(pupils.size()):
		desks[pupils[index]] = index
	var desk_seats: Array[Vector2] = school.seats("pupils")
	_places["school"] = {"label": "the schoolhouse lessons", "position": desk_seats[0],
		"space": String(school.space), "seats": desk_seats, "assigned": desks}
	# The inn's common room is open to everyone; its owner keeps her private room behind it.
	var inn: NpcInterior = buildings.rooms[StringName("home:" + TownPopulation.FOUNDERS.cooker)]
	_places["tavern"] = {"label": "the common room of " + inn.space_label,
		"position": inn.spot("tavern"), "space": String(inn.space), "seats": inn.seats("tavern"),
		"capacity": inn.seats("tavern").size()}
	for id: String in save_game.population.people:
		var person: Dictionary = save_game.population.people[id]
		var space: String = "home:" + person.household
		var room: NpcInterior = buildings.rooms[StringName(space)]
		_places["home:" + id] = {"label": room.resident_name + " family home", "position": room.bed_for(id), "space": space}
		_places["work:" + id] = {"label": person.name + "'s workplace", "position": room.work_for(id), "space": space}
		var outdoor_jobs: Dictionary = {"farmer": Vector2(352, 72), "farmhand": Vector2(376, 120),
			"herb gatherer": Vector2(-304, -200), "fisher": Vector2(432, 208),
			"miller": Vector2(416, -16), "delivery worker": town.market}
		if outdoor_jobs.has(person.job):
			_places["work:" + id] = {"label": person.job + " work", "position": outdoor_jobs[person.job]}
		elif person.job == "teacher":
			_places["work:" + id] = {"label": "the schoolhouse", "position": school.spot("teacher"),
				"space": String(school.space)}
		elif person.age < 16:
			_places["work:" + id] = _places.school
		_public_people.append({"id": id, "name": person.name, "job": person.job,
			"home": room.resident_name + " household in Rekala"})

func _choose_activity(npc: BaseNpc, id: String) -> void:
	var revision: int = npc.life_revision
	var shelter: bool = _climate.get("shelter", false)
	var person: Dictionary = save_game.life.get_person(id)
	var preferred: Dictionary = NpcRoutinePlan.current(person.plan, save_game.life.minute)
	var options: Array[Dictionary] = _options(id, preferred)
	save_game.memory.ensure_npc(npc.get_npc_profile())
	var memory: Dictionary = save_game.memory.working_memory(id)
	var raw: Dictionary = npc.get_cognitive_context(NpcCognitiveContext.DECISION, ["player"])
	var current: Dictionary = NpcCognitiveContext.build(memory, raw)
	current.participants = [id]
	current.memories = save_game.memory.recall(id, NpcMemoryRetriever.new(),
		str(current.get("activity", "")) + " " + preferred.kind + " "
		+ str(current.get("safety_response", {}).get("concern", "")),
		current, npc.get_npc_profile().get_cognition(), NpcMemoryRetriever.links_for(raw))
	var mind: NpcMindState = save_game.minds.get_mind(id)
	var ticket := NpcDecisionTicket.create(id, NpcDecisionTicket.SELECT_GOAL)
	ticket.task_id = "routine:" + id
	ticket.task_generation = revision
	ticket.created_minute = int(save_game.life.minute)
	ticket.read_versions = {"life": revision, "task": int(mind.versions().task),
		"condition": mind.condition_version(save_game.life.minute),
		"commitments": mind.commitments.version}
	var candidates: Array[Dictionary] = []
	for option: Dictionary in options:
		ticket.candidate_ids.append(option.id)
		candidates.append({"id": option.id, "description": option.description})
	_pending[id] = ticket.request_id
	var result: NpcDecisionResult = await decisions.evaluate(ticket, {"evidence": [],
		"state": {"profile": npc.get_backend_profile(), "current": current},
		"candidates": candidates})
	_pending.erase(id)
	if result.outcome in [NpcDecisionResult.Outcome.STALE, NpcDecisionResult.Outcome.CANCELLED]:
		return # A newer request for this resident, or shutdown, owns the decision.
	if not is_inside_tree() or not is_instance_valid(npc) or not npc.can_follow_routine() \
		or npc.life_revision != revision or encounters.is_busy(id) or funerals.is_assigned(id) \
		or not _routine_due(id):
		return
	if (options[0].place.begins_with("stall:") or options[0].place.begins_with("counter:")) \
			and not market.trading():
		return
	if shelter != _climate.get("shelter", false):
		return # Replan with the new front instead of accepting a stale outdoor task.
	if save_game.life.get_person(id).safety != person.safety:
		return # A routine decision cannot supersede a new or newly assessed concern.
	if NpcRoutinePlan.current(save_game.life.get_person(id).plan, save_game.life.minute) != preferred:
		save_game.life.interrupt(id)
		return # A delayed nighttime decision cannot overwrite the morning routine.
	if mind.condition_version(save_game.life.minute) != ticket.read_versions.condition \
			or mind.commitments.version != ticket.read_versions.commitments:
		save_game.life.interrupt(id)
		return # The resident's needs, feelings or commitments moved on while it was judged.
	var frame: NpcDecisionPolicy.GoalFrame = goal_frame(options, mind,
		save_game.life.personality_for(id, save_game.get_npc_seed()).traits,
		save_game.life.get_person(id), save_game.life.minute, save_game.get_npc_seed(), tuning)
	var choice: NpcDecisionPolicy.GoalChoice = NpcDecisionPolicy.goal_choice(result, tuning, frame)
	# Without an eligible candidate (or a provider) the resident keeps today's plan entry.
	var selected: Dictionary = options[0]
	var duration: float = tuning.plan_kept_minutes
	var service: String = "schedule_fallback" if not result.is_success() else "plan_kept"
	for option: Dictionary in options:
		if option.id == choice.candidate_id:
			selected = option
			duration = choice.duration_minutes
			# "priority": the resident's own needs or commitments chose what the judgment did not.
			service = "jev" if choice.endorsed else "priority"
			if decisions.transport is NpcLocalPolicy and not decisions.transport.use_models:
				service = "local"
			break
	_trace(id, NpcDecisionTrace.GOAL, {"reason": service,
		"outcome": NpcDecisionTrace.code(NpcDecisionResult.Outcome.keys()[result.outcome]),
		"request_id": ticket.request_id, "selected": selected.id, "duration": duration,
		"scores": choice.scores, "commitment_id": String(selected.get("commitment_id", ""))})
	save_game.life.select_activity(id, selected, duration)
	_request_routine(npc, id, selected)
	_update_context(npc, id)
	saves.request(&"routine_planned")

## The resident's own reasons for each option, for `NpcDecisionPolicy.goal_choice`. `options`
## carry {id, kind, place} and, for a commitment, {commitment_id, subject}; `person` is the saved
## life record (activity, place, since). Draws the tie-break seed from the mind's decision sequence.
static func goal_frame(options: Array[Dictionary], mind: NpcMindState, traits: Dictionary,
		person: Dictionary, minute: float, seed_value: int,
		source: NpcBehaviorTuning) -> NpcDecisionPolicy.GoalFrame:
	var frame := NpcDecisionPolicy.GoalFrame.new()
	var fear: float = mind.emotion("fear", minute)
	var causes: Array[Dictionary] = mind.emotion_causes(minute)
	frame.urgent = fear >= source.urgent_fear
	for option: Dictionary in options:
		var kind: String = option.kind
		var parts: Dictionary = {"need": 0.0, "obligation": 0.0, "concern": 0.0,
			"commitment": 0.0, "personality": 0.0}
		var need: String = {"meal": "hunger", "rest": "fatigue", "socialize": "social",
			"visit": "social"}.get(kind, "")
		if not need.is_empty():
			parts.need = float(mind.needs.get(need, 0.0))
		if kind in ["work", "patrol", "school"]:
			parts.obligation = 1.0 if option.id == "PLAN" else 0.5
		if option.has("commitment_id"):
			var record: Dictionary = mind.commitments.get_commitment(option.commitment_id)
			parts.commitment = float(record.get("priority", 0.0))
			for cause: Dictionary in causes:
				if cause.emotion in (["fear", "grief"] if kind == CHECK_RELATIVE else ["grief"]) \
						and (cause.subject == option.subject or kind == CHECK_RELATIVE):
					parts.concern = maxf(parts.concern, float(cause.intensity))
		elif kind == "rest":
			parts.concern = fear # Home is the refuge a frightened resident knows.
		var trait_name: String = {"socialize": "sociability", "visit": "sociability",
			"walk": "curiosity", "rest": "sociability"}.get(kind, "")
		if not trait_name.is_empty():
			var signed: float = (float(traits.get(trait_name, 0.5)) - 0.5) * 2.0
			parts.personality = -signed if kind == "rest" else signed
		frame.components[option.id] = parts
		if frame.incumbent.is_empty() and kind == person.get("activity") \
				and option.place == person.get("place"):
			frame.incumbent = option.id
	# Older saves do not know when the current goal began: no inertia protects it.
	if not frame.incumbent.is_empty() and person.has("since"):
		frame.incumbent_minutes = minute - float(person.since)
	frame.tie_seed = hash("%d:%s:goal:%d" % [seed_value, mind.npc_id, mind.next_decision()])
	return frame

# A new ordinary routine is wanted when the brain is idle or its routine ran out (or was
# invalidated through `save_game.life.interrupt`), and nothing in the brain outranks routine.
# Duties and safety tasks are never replanned.
func _routine_due(id: String) -> bool:
	var brain: NpcBrain = _brains[id]
	if brain.blocks_routine():
		return false
	var controller: NpcTaskController = brain.controller
	if controller.current == null:
		return controller.suspended == null
	return controller.current.kind == &"routine" \
		and float(save_game.life.get_person(id).until) <= save_game.life.minute

func _plan_routine(npc: BaseNpc, id: String) -> void:
	var person: Dictionary = save_game.life.get_person(id)
	var preferred: Dictionary = NpcRoutinePlan.current(person.plan, save_game.life.minute)
	if person.activity == "rest" and preferred.kind != "rest":
		# Waking is a schedule obligation, independent of model latency or repeated REST choices.
		if preferred.kind in ["visit", "work", "play", "walk", "socialize"]:
			preferred = _options(id, preferred)[0]
		save_game.life.select_activity(id, preferred, 20)
		_trace(id, NpcDecisionTrace.GOAL, {"reason": "scheduled_wakeup", "selected": "PLAN"})
		_request_routine(npc, id, preferred)
		return
	_choose_activity(npc, id)

# Replaces the resident's ordinary routine; the saved person record projects the new task.
func _request_routine(npc: BaseNpc, id: String, selected: Dictionary) -> bool:
	var brain: NpcBrain = _brains[id]
	var target: Dictionary = destination(id, selected)
	var current: NpcTask = brain.controller.current
	if current != null and current.kind == &"routine":
		brain.end_task(current.task_id, &"replanned")
	var point: Vector2 = target.point
	var requested: bool = brain.request_task(NpcRoutineTask.create({"activity": selected.kind,
		"place": selected.place, "label": target.label, "space": String(target.space),
		"point": [point.x, point.y], "until_minute": float(save_game.life.get_person(id).until)}, tuning))
	_revisions[id] = npc.life_revision # A scheduled wakeup is part of this plan, not an interruption.
	return requested

# Safety intent becomes one safety task per concern; the brain's priorities displace routines,
# sessions and adapter duties.
func _maintain_safety(npc: BaseNpc, id: String) -> void:
	if npc.is_in_group(&"town_guards"):
		return
	var person: Dictionary = save_game.life.get_person(id)
	var minute: float = save_game.life.minute
	if not NpcSafetyState.active(person.safety, minute):
		return
	var concern: Dictionary = person.safety
	var origin: String = String(concern.get("origin_id", ""))
	if concern.response == "CAUTION" and minute - float(concern.observed_at) < tuning.caution_minutes:
		# Sleepers are covered by the real-second alert reflex; caution is for the awake.
		if not npc.is_sleeping() and _safety_requested(id, origin, "CAUTION"):
			save_game.life.select_activity(id, {"kind": "assess_safety", "place": person.place},
				tuning.caution_minutes)
			_trace(id, NpcDecisionTrace.GOAL, {"reason": "listening_after_disturbance",
				"selected": "assess_safety", "incident_id": origin})
			_brains[id].request_task(NpcSafetyTask.create({"response": "CAUTION", "origin_id": origin,
				"until_minute": minf(float(concern.until), float(concern.observed_at) + tuning.caution_minutes),
				"label": "listening after a disturbance", "refuge_space": "", "refuge_point": []}, tuning))
		return
	if not NpcSafetyState.sheltering(concern, minute):
		return
	if not _safety_requested(id, origin, "SHELTER"):
		return
	# Do not retreat into the room where the threat was perceived. Outdoors, home is
	# a known refuge; a threat in one's own home calls for leaving for the public market.
	var refuge: String = "home:" + id if concern.space != "home:" + save_game.population.household_for(id) else "market"
	if not _places.has(refuge):
		return
	var selected: Dictionary = {"kind": "shelter", "place": refuge}
	var target: Dictionary = destination(id, selected)
	var point: Vector2 = target.point
	save_game.life.select_activity(id, selected, float(concern.until) - minute)
	_trace(id, NpcDecisionTrace.GOAL, {"reason": "safety_response", "selected": "shelter",
		"incident_id": origin})
	_brains[id].request_task(NpcSafetyTask.create({"response": "SHELTER", "origin_id": origin,
		"until_minute": float(concern.until), "label": target.label,
		"refuge_space": String(target.space), "refuge_point": [point.x, point.y]}, tuning))
	saves.request(&"safety_task")

# True (and remembered) when this concern has not asked for this response yet.
func _safety_requested(id: String, origin: String, response: String) -> bool:
	var key: String = origin + "|" + response
	var current: NpcTask = _brains[id].controller.current
	if _safety_keys.get(id) == key or (current != null and current.kind == &"safety"
			and current.params.get("origin_id") == origin and current.params.get("response") == response):
		_safety_keys[id] = key
		return false
	_safety_keys[id] = key
	return true

# Needs drift every frame; fatigue eases only while the resident actually sleeps.
func _advance_needs(npc: BaseNpc, id: String, minutes: float) -> void:
	if not _sociability.has(id):
		_sociability[id] = float(save_game.life.personality_for(id,
			save_game.get_npc_seed()).traits.get("sociability", 0.5))
	save_game.minds.get_mind(id).advance_needs(minutes, npc.is_sleeping(), _sociability[id], tuning)

# Checks on relatives end when the resident sees them (or learns they died); grave visits end on
# arrival. A search place reached without finding the relative leads to the next known place,
# and after the last one the search waits `search_defer_minutes`.
func _maintain_commitments(id: String) -> void:
	var mind: NpcMindState = save_game.minds.get_mind(id)
	var minute: float = save_game.life.minute
	for record: Dictionary in mind.commitments.open_commitments():
		if record.kind != CHECK_RELATIVE:
			continue
		var relative: String = record.other_ids[0]
		var outcome: String = "cancelled" if mind.knowledge.knows_dead(relative) \
			else "completed" if _found(id, relative, float(record.created_minute)) else ""
		if not outcome.is_empty() and mind.commitments.resolve(record.id, outcome, minute):
			save_game.life.end_search(id, record.id)
	var person: Dictionary = save_game.life.get_person(id)
	var commitment_id: String = String(person.get("commitment_id", ""))
	if commitment_id.is_empty() or not person.activity in [CHECK_RELATIVE, VISIT_GRAVE]:
		return
	var record: Dictionary = mind.commitments.get_commitment(commitment_id)
	if record.is_empty() or record.status != "open":
		if String(record.get("kind", "")) == CHECK_RELATIVE and float(person.until) > minute:
			save_game.life.interrupt(id) # Found: the search is over.
		return
	var task: NpcTask = _brains[id].controller.current
	if not task is NpcRoutineTask or task.params.get("activity") != person.activity \
			or (task as NpcRoutineTask).confirmed_engagement() == &"":
		return
	if record.kind == VISIT_GRAVE:
		mind.commitments.resolve(commitment_id, "completed", minute) # Stays until its time is up.
		return
	_search_failed(id)

# The current search place did not show the relative (or could not be reached): move on to the
# next place, or defer the search after the last one. A grave that cannot be reached defers too.
func _search_failed(id: String) -> void:
	var person: Dictionary = save_game.life.get_person(id)
	var commitment_id: String = String(person.get("commitment_id", ""))
	if commitment_id.is_empty() or not person.get("activity") in [CHECK_RELATIVE, VISIT_GRAVE]:
		return
	var record: Dictionary = save_game.minds.get_mind(id).commitments.get_commitment(commitment_id)
	if record.is_empty() or record.status != "open":
		return
	var minute: float = save_game.life.minute
	var step: int = save_game.life.search_for(id, commitment_id).step + 1
	if record.kind == VISIT_GRAVE or step >= _search_places(id, record.other_ids[0]).size():
		save_game.life.set_search(id, commitment_id, 0, minute + tuning.search_defer_minutes)
	else:
		save_game.life.set_search(id, commitment_id, step, 0.0)
	# Clears the commitment from the record, so a stale routine never searches the same place twice.
	save_game.life.select_activity(id, {"kind": person.activity, "place": person.place}, 5.0)
	_trace(id, NpcDecisionTrace.EFFECT, {"reason": "search_failed",
		"commitment_id": commitment_id, "step": step})
	save_game.life.interrupt(id)

# The resident saw the relative itself after the reason to check arose (the reason's own sighting
# of a hurt relative does not count), or sees them right now.
func _found(id: String, relative: String, since: float) -> bool:
	for fact: Dictionary in save_game.minds.get_mind(id).knowledge.known_locations(relative):
		if fact.source_id == NpcKnowledge.SELF_SOURCE and float(fact.observed_minute) > since:
			return true
	var observer: BaseNpc = resident(id)
	var target: BaseNpc = resident(relative)
	return observer != null and target != null and not observer.is_sleeping() \
		and observer.world_space == target.world_space \
		and observer.global_position.distance_to(target.global_position) <= NpcPerception.sight_range(observer) \
		and NpcPerception.can_see(observer, target)

func _options(id: String, preferred: Dictionary) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	_add_option(options, "PLAN", preferred.kind, _seated_place(id, preferred.kind, preferred.place),
		"Follow today's planned activity.")
	var hour: int = int(save_game.life.minute / 60.0) % 24
	if hour >= 6 and hour < 21:
		_add_commitment_options(options, id)
	var household: String = save_game.population.household_for(id)
	var patient: String = save_game.economy.unwell.get(household, "")
	if patient == id and preferred.kind not in ["rest", "meal", "patrol"]:
		options[0] = {"id": "PLAN", "kind": "rest", "place": "home:" + id,
			"description": "Stay in bed until I feel better."}
		return options
	if not patient.is_empty() and preferred.kind in ["work", "visit", "socialize", "walk"] \
			and save_game.economy.can_buy(household, "medicine") and save_game.economy.shopper(
				save_game.population, household, save_game.life.day(), save_game.dead_npcs) == id:
		options[0] = {"id": "PLAN", "kind": "medicine", "place": "market",
			"description": "Fetch medicine for %s." % _name_of(patient)}
		return options
	# A long walk can span several decisions. Recheck the counter and pantry on renewal.
	var renewing: bool = save_game.life.planned_place(id).begins_with("counter:")
	var business: Dictionary = market.plan(id, preferred.kind, renewing)
	if not business.is_empty():
		options[0] = business
		return options
	var weather: Dictionary = save_game.life.climate_at(save_game.region_seed, save_game.life.minute)
	var place: Dictionary = _places.get(preferred.place, {})
	var outside: bool = not place.has("space")
	if weather.shelter and outside and preferred.kind in ["work", "play", "walk", "visit", "socialize"]:
		options[0] = {"id": "PLAN", "kind": "indoors", "place": "home:" + id,
			"description": "Wait out the %s at the family table." % weather.weather}
		return options
	if preferred.kind in ["school", "patrol", "meal"]:
		return options
	var resident: Dictionary = save_game.population.people[id]
	if resident.job == "guard" and preferred.kind == "rest":
		return options
	var person: Dictionary = save_game.life.get_person(id)
	var until_change: float = NpcRoutinePlan.next_change(person.plan,
		save_game.life.minute) - save_game.life.minute
	# A break that the schedule would cut short is not worth walking home for.
	if preferred.kind == "rest" or (person.activity != "rest"
			and until_change >= tuning.rest_min_minutes):
		_add_option(options, "REST", "rest", "home:" + id, "Take a bounded rest break at home.")
	var evening: bool = hour >= 17 and hour < 22
	if hour >= 6 and hour < 22:
		_add_company_options(options, id, person, hour)
		if preferred.kind in ["visit", "socialize", "play", "walk"]:
			var friend: String = save_game.life.bonds.appointment(id, save_game.life.day())
			var mind: NpcMindState = save_game.minds.get_mind(id)
			if not friend.is_empty() and not mind.knowledge.knows_dead(friend) \
					and not NpcCompany.wary(mind.relationships.get_relationship(friend)) \
					and hour >= 16 and hour < 18:
				options[0] = {"id": "PLAN", "kind": "visit", "place": "square",
					"companion": friend, "description": "Meet %s in the square." % _name_of(friend)}
				return options
			var step: Dictionary = save_game.life.ambitions.next_step(id, save_game.life.day(),
				resident.household, save_game.economy, id == save_game.economy.shopper(
					save_game.population, resident.household, save_game.life.day(), save_game.dead_npcs))
			if step.get("kind") == "provision":
				step = market.plan(id, preferred.kind, true)
			if not step.is_empty() and _places.has(step.place):
				options[0] = {"id": "PLAN"}.merged(step)
		var eatery: String = "tavern" if evening or (hour >= 11 and hour < 14) else "market"
		_add_option(options, "MEAL", "meal", _seated_place(id, "meal", eatery), "Take a meal break here.")
	if hour >= 6 and hour < 21:
		if resident.age >= 16 and not String(resident.job).begins_with("retired") and resident.job != "guard":
			_add_option(options, "WORK", "work", "work:" + id, "Return to professional work and daily obligations.")
		_add_option(options, "WALK", "walk", "garden", "Take a walk near the farm garden.")
	return options

func _add_company_options(options: Array[Dictionary], id: String, person: Dictionary, hour: int) -> void:
	var traits: Dictionary = save_game.life.personality_for(id, save_game.get_npc_seed()).traits
	var company := NpcCompany.new(save_game.minds.get_mind(id), traits, person.recent_social,
		save_game.life.minute)
	var visit: Dictionary = company.visit(_places)
	if not visit.is_empty() and _inn_full(id, visit.place):
		visit = {}
	var plan: Dictionary = options[0]
	if plan.kind == "visit":
		_free_time(id, plan, person, company, visit)
	elif hour < 21 and not visit.is_empty():
		var reason: String = "Look for %s, last seen here." % _name_of(visit.companion)
		if _add_option(options, "VISIT", "visit", visit.place, reason):
			options.back().merge(visit, true)
	for venue: String in company.venues(hour >= 17):
		if not _inn_full(id, venue) and _add_option(options, "SOCIAL", "socialize", venue,
				"Meet neighbors here." if company.wants_company() else "Spend time in quieter company."):
			break

# The afternoon visit slot is flexible even offline. Keep the chosen outing across
# short replans to avoid chasing every new sighting or reversing course mid-walk.
func _free_time(id: String, plan: Dictionary, person: Dictionary, company: NpcCompany,
		visit: Dictionary) -> void:
	var slot: Dictionary = NpcRoutinePlan.current(person.plan, save_game.life.minute)
	var since: float = save_game.life.day() * NpcRoutinePlan.MINUTES_PER_DAY + slot.minute
	if person.activity in ["walk", "visit", "socialize"] and float(person.get("since", -1.0)) >= since \
			and _places.has(person.place):
		plan.place = _seated_place(id, person.activity, person.place)
		plan.kind = person.activity
		plan.description = "Continue spending time at %s." % _places[plan.place].label
		if plan.kind != "walk" and visit.get("place") == plan.place:
			plan.kind = "visit"
			plan.merge(visit, true)
			plan.description = "Look for %s here at %s." % [_name_of(visit.companion), _places[plan.place].label]
	elif not visit.is_empty():
		plan.merge(visit, true)
		plan.description = "Look for %s, last seen at %s." % [_name_of(visit.companion), _places[plan.place].label]
	elif company.wants_company():
		plan.kind = "socialize"
		plan.description = "Meet neighbors at %s." % _places[plan.place].label
	else:
		plan.kind = "walk"
		plan.description = "Take a quiet stroll around %s." % _places[plan.place].label

## `place`, or where the activity goes instead when it leads into the inn and every stool there is
## spoken for: a meal to the market stalls by day and home in the evening, company to the square.
func _seated_place(id: String, kind: String, place: String) -> String:
	if not _inn_full(id, place):
		return place
	if kind == "meal":
		return "market" if int(save_game.life.minute / 60.0) % 24 < 17 else "home:" + id
	return "square"

## True when `place` lies in the inn's common room and its guests fill every stool: those on their
## way or already seated, and any still inside on their way out. The inn's household never counts.
func _inn_full(id: String, place: String) -> bool:
	var tavern: Dictionary = _places.get("tavern", {})
	if tavern.is_empty() or String(_place(id, place).get("space", "")) != tavern.space:
		return false
	var room: NpcInterior = buildings.rooms[StringName(tavern.space)]
	if id in room.residents:
		return false
	var guests: int = 0
	for other: String in _actors:
		var npc: BaseNpc = resident(other)
		if other == id or other in room.residents or npc == null:
			continue
		var heading: Dictionary = _place(other, save_game.life.planned_place(other))
		if String(heading.get("space", "")) == tavern.space or npc.world_space == room.space:
			guests += 1
	return guests >= int(tavern.capacity)

# The most pressing open check on a relative and grave visit become candidates; a search that
# found nobody waits out its deferral.
func _add_commitment_options(options: Array[Dictionary], id: String) -> void:
	var mind: NpcMindState = save_game.minds.get_mind(id)
	var best: Dictionary = {}
	for record: Dictionary in mind.commitments.open_commitments():
		if record.kind in [CHECK_RELATIVE, VISIT_GRAVE] \
				and float(record.priority) > float(best.get(record.kind, {}).get("priority", -1.0)) \
				and save_game.life.search_for(id, record.id).deferred_until <= save_game.life.minute \
				and not _commitment_place(id, record).is_empty():
			best[record.kind] = record
	for kind: String in [CHECK_RELATIVE, VISIT_GRAVE]:
		if not best.has(kind):
			continue
		var record: Dictionary = best[kind]
		var subject: String = record.other_ids[0]
		var place: String = _commitment_place(id, record)
		var label: String = _place(id, place).label
		var description: String = "Look for %s at %s to see that they are all right." \
			% [_name_of(subject), label] if kind == CHECK_RELATIVE \
			else "Visit %s at the cemetery and pay respects." % label
		options.append({"id": kind.to_upper(), "kind": kind, "place": place,
			"commitment_id": record.id, "subject": subject, "description": description})

# Where the commitment leads now: the current search place, or the known grave.
func _commitment_place(id: String, record: Dictionary) -> String:
	var subject: String = record.other_ids[0]
	if record.kind == VISIT_GRAVE:
		var grave: String = GRAVE_PREFIX + subject
		return grave if not _place(id, grave).is_empty() else ""
	var places: Array[String] = _search_places(id, subject)
	var step: int = save_game.life.search_for(id, record.id).step
	return places[step] if step < places.size() else ""

## Where a resident looks for a relative, in order: where it last saw them, then their home and
## workplace (public knowledge of every neighbor).
func _search_places(id: String, relative: String) -> Array[String]:
	var places: Array[String] = []
	if not _place(id, SEEN_PREFIX + relative).is_empty():
		places.append(SEEN_PREFIX + relative)
	for place: String in ["home:" + relative, "work:" + relative]:
		if _places.has(place):
			places.append(place)
	return places

## A named place as {label, position, space?}: fixed town places, where `id` last saw someone
## (seen:<other>, from its own knowledge) or a dug grave (grave:<deceased>); {} when unknown.
func _place(id: String, place: String) -> Dictionary:
	if _places.has(place):
		return _places[place]
	if place.begins_with(SEEN_PREFIX):
		var other: String = place.trim_prefix(SEEN_PREFIX)
		for fact: Dictionary in save_game.minds.get_mind(id).knowledge.known_locations(other):
			var value: Variant = fact.value
			if value is Dictionary and value.get("space") is String:
				return {"label": "where %s was last seen" % _name_of(other),
					"position": Vector2(float(value.x), float(value.y)), "space": value.space}
	elif place.begins_with(GRAVE_PREFIX) and funerals != null:
		var deceased: String = place.trim_prefix(GRAVE_PREFIX)
		if funerals.cemetery.graves().has(deceased):
			return {"label": "the grave of %s" % _name_of(deceased),
				"position": funerals.cemetery.plot_for(deceased) + GRAVE_STAND_OFFSET}
	return {}

func _name_of(id: String) -> String:
	return String(save_game.population.people.get(id, {}).get("name", id))

func _add_option(options: Array[Dictionary], id: String, kind: String, place: String, reason: String) -> bool:
	if not _places.has(place) or options.size() >= 8:
		return false
	if id in ["SOCIAL", "VISIT", "WALK"]:
		var crowd: int = 0
		for resident: String in _actors:
			if save_game.life.planned_place(resident) == place:
				crowd += 1
		if crowd >= int(_places[place].get("capacity", 3)):
			return false
	options.append({"id": id, "kind": kind, "place": place,
		"description": "%s At %s. %s" % [kind.capitalize(), _places[place].label, reason]})
	return true

## Where an activity at a named place happens: {space, point, label}. Outdoor gatherings get a
## per-day spot so neighbors do not stack; seated places (school desks, tavern stools) give each
## visitor a seat; meals at home use the household table.
func destination(id: String, selected: Dictionary) -> Dictionary:
	var place: Dictionary = _place(id, selected.place)
	if place.is_empty():
		place = _places["home:" + id]
	var space := StringName(place.get("space", "outdoors"))
	var random := NpcRoutinePlan.random_for(save_game.get_npc_seed(),
		"%s:spot:%s:%s" % [id, save_game.life.day(), selected.place])
	var offset := Vector2(random.randi_range(-4, 4), random.randi_range(-2, 2)) * 8.0
	# Only shared town places spread their visitors; a grave or a sighting is one exact spot.
	var spread: bool = space == &"outdoors" and _places.has(selected.place) \
		and not selected.place.begins_with("stall:") and not selected.place.begins_with("counter:")
	var point: Vector2 = place.position + (offset if spread else Vector2.ZERO)
	if selected.get("companion") == "player":
		point = place.position + Vector2(8, 0)
	if spread and selected.has("sighting"):
		# Stand a conversational distance to one side of the remembered spot.
		var sighting: Vector2 = selected.sighting
		point = sighting.snapped(Vector2(8, 8)) + Vector2(16 if offset.x >= 0 else -16, 0)
	var seats: Array = place.get("seats", [])
	if not seats.is_empty():
		var assigned: Dictionary = place.get("assigned", {})
		var index: int = assigned[id] if assigned.has(id) else _free_seat(id, selected.place, seats)
		point = seats[index % seats.size()]
	elif selected.kind in ["meal", "indoors"] and buildings.rooms.has(space):
		point = buildings.rooms[space].meal_for(id)
	return {"space": space, "point": point, "label": place.label}

# A guest's stool: the day's own stool, or the next one that no other guest's routine leads to;
# the room's reservations still move anyone whose stool is occupied to the nearest free spot.
func _free_seat(id: String, place: String, seats: Array) -> int:
	var taken: Dictionary = {}
	for other: String in _brains:
		var task: NpcTask = _brains[other].controller.current
		if other == id or task == null or task.kind != &"routine" or task.params.get("place") != place:
			continue
		var point: Variant = task.params.get("point")
		if point is Array and (point as Array).size() == 2:
			taken[seats.find(Vector2(point[0], point[1]))] = true
	var first: int = _day_seat(id, place, seats.size())
	for step: int in range(seats.size()):
		if not taken.has((first + step) % seats.size()):
			return (first + step) % seats.size()
	return first

func _day_seat(id: String, place: String, count: int) -> int:
	return posmod(hash("%s:%s:%d" % [id, place, save_game.life.day()]), count)

func brain_for(id: String) -> NpcBrain:
	return _brains.get(id)

# Only an actively playing child in sight can draw a playmate over.
func _playmate(id: String) -> Variant:
	var child: BaseNpc = _actors[id]
	var nearest: float = 80.0
	var point: Variant = null
	for other: String in _actors:
		var peer: BaseNpc = _actors[other]
		if id == other or peer.daily_routine.activity != "play" or peer.world_space != child.world_space:
			continue
		var distance: float = child.global_position.distance_to(peer.global_position)
		var task: NpcTask = _brains[other].controller.current
		if distance < nearest and task is NpcRoutineTask and task.confirmed_engagement() == &"play" \
				and NpcPerception.can_see(child, peer):
			point = peer.global_position
			nearest = distance
	return point

func _add_brain(npc: BaseNpc, id: String) -> void:
	var brain := NpcBrain.new()
	brain.name = NpcBrain.NODE_NAME
	brain.memory = save_game.memory
	npc.add_child(brain)
	brain.setup(id, save_game.minds.get_mind(id), npc, buildings, tuning, save_game.get_npc_seed())
	brain.provide_service(&"playmate", _playmate.bind(id))
	brain.provide_service(&"face_counter", npc.set_facing_from_direction)
	brain.controller.transitioned.connect(_on_task_transition.bind(id))
	_brains[id] = brain

# Restores the saved task stack with the loaded clock; duty owners drop tasks they no longer
# hold, and an idle resident resumes its saved routine (or replans on the next tick).
func _restore_brain(npc: BaseNpc, id: String) -> void:
	var brain: NpcBrain = _brains[id]
	brain.restore_checkpoint(save_game.life.minute)
	watch.reconcile(id, brain)
	funerals.reconcile(id, brain)
	var saved: Dictionary = save_game.life.get_person(id)
	if brain.controller.current == null and brain.controller.suspended == null \
			and not _place(id, saved.place).is_empty():
		_request_routine(npc, id, {"kind": saved.activity, "place": saved.place})

# The route's activity label drives gait, work accounting and dialogue context.
func _on_task_transition(entry: Dictionary, id: String) -> void:
	if entry["to"] == NpcTask.status_name(NpcTask.Status.FAILED) and String(entry["kind"]) == "routine":
		_search_failed(id) # An unreachable search place counts as searched.
	if entry["to"] != NpcTask.status_name(NpcTask.Status.RUNNING) or not _brains.has(id):
		return
	var task: NpcTask = _brains[id].controller.current
	if task == null or task.task_id != entry["task_id"] or not is_instance_valid(_actors.get(id)):
		return
	_show_activity(task, _actors[id].daily_routine)

# What the resident is shown doing while the task runs: gait, work accounting, dialogue context.
func _show_activity(task: NpcTask, routine: NpcDailyRoutine) -> void:
	if task.kind in [&"routine", &"recovery"]:
		routine.activity = task.params["activity"]
		routine.place = task.params["label"]
	elif task.kind == &"safety" and task.params["response"] == "SHELTER":
		routine.activity = "shelter"
		routine.place = task.params["label"]
	elif task is NpcGuardTask:
		var duty: Array[String] = (task as NpcGuardTask).duty()
		routine.activity = duty[0]
		routine.place = duty[1]

func _update_context(npc: BaseNpc, id: String) -> void:
	var person: Dictionary = save_game.life.get_person(id)
	var relationships: NpcRelationshipGraph = save_game.minds.get_mind(id).relationships
	var neighbors: Array[Dictionary] = []
	for public_person: Dictionary in _public_people:
		if public_person.id == id:
			continue
		var known: Dictionary = public_person.duplicate(true)
		known.relationship = relationships.get_relationship(public_person.id) \
			if relationships.has_subject(public_person.id) else {}
		neighbors.append(known)
	npc.life_context = {"world_time": save_game.life.clock_text(), "world_minute": save_game.life.minute,
		"safety_response": NpcSafetyState.context(person.safety, save_game.life.minute),
		"known_townspeople": neighbors,
		"town_rumors": save_game.life.rumors.get_known(id, save_game.life.minute).slice(-4),
		"personality": npc.get_npc_profile().personality,
		"family_members": save_game.population.family_context(id),
		"household": save_game.population.household_for(id),
		"household_economy": save_game.economy.context(save_game.population.household_for(id))}
	var business: Dictionary = market.context(id)
	if not business.is_empty():
		npc.life_context.market = business
	npc.life_context.recent_social = encounters.social_history(id)
	if funerals != null:
		npc.life_context.known_deaths = funerals.known_losses(id)
	if npc.is_in_group(&"town_guards"):
		npc.life_context.enforcement = save_game.justice.known_to(id)

# Snapshot hook: live positions and task checkpoints join every write of the world save.
func _snapshot() -> void:
	for id: String in _actors:
		if is_instance_valid(_actors[id]) and _actors[id].health > 0:
			save_game.life.remember_position(id, _actors[id].global_position, String(_actors[id].world_space))
			if not _brains[id].save_checkpoint():
				_trace(id, NpcDecisionTrace.SAVE_FAILURE, {"reason": "task_checkpoint_rejected"})

func _on_write_failed(_reason: StringName, error: Error) -> void:
	for id: String in _brains:
		_trace(id, NpcDecisionTrace.SAVE_FAILURE, {"reason": "save_error:%d" % error})

# Records a trace entry in resident `id`'s brain at the current world minute.
func _trace(id: String, kind: String, fields: Dictionary) -> void:
	if _brains.has(id):
		_brains[id].trace.record(save_game.life.minute, kind, fields)

func _on_request_settled(entry: Dictionary) -> void:
	var fields: Dictionary = entry.duplicate()
	fields.erase("npc_id")
	_trace(String(entry.npc_id), NpcDecisionTrace.REQUEST, fields)

func resident_ids() -> Array[String]:
	return _actors.keys()

func resident(id: String) -> BaseNpc:
	var npc: Variant = _actors.get(id)
	return npc if is_instance_valid(npc) and npc.health > 0 else null
