extends SceneTree

## Exercise the shipping offline policy against the real map and a throwaway save.
const Simulation = preload("res://tests/fixtures/npc_simulation_fixture.gd")
var failures: Array[String] = []
var requests: int = 0

# Exercise the real transport switch without opening a socket. The second turn
# loses the provider, so its arbitrary text must never be treated as a menu reply.
class ModelStub extends DialogBackendClient.Transport:
	var online: bool
	var fixture: Node

	func start(_url: String, raw: String) -> Error:
		if not online:
			completed.emit(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedByteArray())
			return OK
		var request: Dictionary = JSON.parse_string(raw)
		var answer: Dictionary = fixture._chat_body(request, {"response": "Good morning."})
		completed.emit(HTTPRequest.RESULT_SUCCESS, 200, JSON.stringify(answer).to_utf8_buffer())
		return OK

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _run() -> void:
	var sim := Simulation.new()
	var cognition: Node = root.get_node("NpcCognition")
	var policy := cognition.backend as NpcLocalPolicy
	if policy == null:
		push_error("Missing native decision policy")
		quit(1)
		return
	policy.use_models = false
	policy.transport_factory = func() -> DialogBackendClient.Transport:
		requests += 1
		return DialogBackendClient.Transport.new()
	sim.setup(self)
	cognition.backend = policy
	cognition.decisions.transport = policy
	sim.save_game().life.minute = 556.0
	await sim.load_world()
	await sim.advance(24.0)
	var working: int = 0
	var save: NpcWorldSave = sim.save_game()
	for id: String in sim.resident_ids():
		if save.economy.work_minutes.get(id, 0) > 0:
			working += 1
	_check(working > 5, "The town did not reach work")
	var smith: BaseNpc = sim.resident("garrin_holt")
	_check(smith.animated_sprite.sprite_frames.has_animation(&"work"), "Missing smith work clip")
	var conversation := NpcConversation.new()
	conversation.store = save.memory
	conversation.saves = cognition.saves
	var spoken: Array[String] = []
	for turn: int in 12:
		conversation.session_id = "offline:%d" % turn
		var reply: Dictionary = await conversation.request(smith.get_npc_profile(),
			smith.get_cognitive_context(), "", cognition.decisions)
		var text: String = reply.get("response", "")
		_check(not text.is_empty() and text not in spoken, "Repeated greeting " + text)
		spoken.append(text)
		if turn == 5:
			var checkpoint: Dictionary = sim.reload_save()
			_check(checkpoint.error == OK and checkpoint.before == checkpoint.after, "Offline data changed on reload")
			await sim.reload_world()
			smith = sim.resident("garrin_holt")
	var topic: Dictionary = await conversation.request(smith.get_npc_profile(),
		smith.get_cognitive_context(), "How is work?", cognition.decisions, Callable(), "work")
	_check(topic.get("local_topic") == "work", "Missing work topic")
	var manager: Node = root.get_node("DialogManager")
	await manager.request_npc_dialog(smith)
	manager.advance_dialog()
	var menu := manager._reply_menu as NpcReplyMenu
	_check(menu.visible and not manager._chat_container.visible and not manager._chat_line_edit.has_focus(),
		"Offline dialogue must show choices and no text entry")
	var before: int = save.memory.turn
	manager._on_chat_submitted("A hidden text input should never submit this")
	_check(save.memory.turn == before, "Offline mode accepted free text")
	var more: Button = menu._buttons[NpcReplyMenu.PAGE_SIZE]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(26, 7)
	more.gui_input.emit(click)
	more.pressed.emit()
	_check(menu._page == 1, "The topic page did not advance")
	click.position.x = 6
	more.gui_input.emit(click)
	more.pressed.emit()
	_check(menu._page == 0, "The previous topic arrow did not go back")
	var selected: Dictionary = menu._replies[0]
	menu.confirm()
	await process_frame
	_check(save.memory.turn == before + 1, "Selecting a reply did not commit exactly one turn")
	var history: Array = save.memory.snapshot("garrin_holt").recent_dialogue
	_check(history[-2].text == selected.line, "The reply did not match the selected line")
	manager.advance_dialog()
	menu._press(NpcReplyMenu.PAGE_SIZE + 1)
	await process_frame
	_check(manager._end_after_response, "Goodbye did not end the offline exchange")
	manager.close_dialog()
	var goodbye: Dictionary = await conversation.request(smith.get_npc_profile(),
		smith.get_cognitive_context(), "Goodbye.", cognition.decisions, Callable(), "farewell")
	_check(goodbye.get("end_conversation", false), "Farewell did not close the exchange")
	_check(requests == 0 and sim.backend.total_calls() == 0, "Offline game requested a provider")
	_check(sim.problems.is_empty(), "Fixture errors")
	print("Offline residents at work ", working, ", replies ", spoken, ", HTTP requests ", requests)
	policy.use_models = true
	policy.transport_factory = func() -> DialogBackendClient.Transport:
		var stub := ModelStub.new()
		stub.online = requests == 0
		stub.fixture = sim.backend
		requests += 1
		return stub
	await manager.request_npc_dialog(smith)
	manager.advance_dialog()
	_check(manager._chat_container.visible and not menu.visible, "AI mode did not reveal the text field")
	before = save.memory.turn
	manager._on_chat_submitted("Can you tell me a story?")
	await process_frame
	manager.advance_dialog()
	_check(menu.visible and not manager._chat_container.visible, "Outage did not restore choices")
	_check(save.memory.turn == before, "A failed free-text request created a local memory")
	policy._retry_at = 0
	menu.confirm()
	await process_frame
	_check(requests == 2 and save.memory.turn == before + 1, "Local menu selection contacted the model")
	manager.close_dialog()
	policy.use_models = false
	policy.transport_factory = Callable()
	if OS.is_debug_build():
		_check_debug_climate(sim.life, smith)
		await _check_market(sim)
	await sim.teardown()
	for failure: String in failures:
		push_error(failure)
	print("NPC offline world ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)

func _check_debug_climate(town: TownLife, smith: BaseNpc) -> void:
	var menu: CanvasLayer = town.get_node("ClimateDebug")
	var life: TownLifeState = town.save_game.life
	var minute: float = life.minute
	var original: Dictionary = town._climate
	var key := InputEventKey.new()
	key.keycode = KEY_F3
	key.pressed = true
	root.push_input(key, true)
	_check(menu.visible, "F3 did not open the weather controls")
	menu._seasons[3].pressed.emit()
	menu._weather[TownClimate.WEATHER.find("blizzard")].pressed.emit()
	_check(town._climate.weather == "blizzard" and town._climate.season == "winter",
		"Debug controls did not change the climate")
	_check(smith.local_climate == town._climate, "Resident kept the old climate")
	_check(town._atmosphere._season == 3 and town._atmosphere._weather == "blizzard",
		"Rendering disagreed with the active front")
	_check(life.minute == minute and not life.to_data().has("debug_season")
		and not life.to_data().has("debug_weather"), "Debug preview changed the saved calendar")
	menu._weather[TownClimate.WEATHER.find("blizzard")].pressed.emit()
	_check(life.debug_weather.is_empty() and life.debug_season == 3, "Independent reset failed")
	menu._reset()
	_check(town._climate == original and smith.local_climate == original, "Reset kept an override")
	root.push_input(key, true)
	_check(not menu.visible, "F3 did not close the weather controls")

func _check_market(sim: Simulation) -> void:
	var town: TownLife = sim.life
	var save: NpcWorldSave = sim.save_game()
	town.set_debug_climate(0, "clear")
	var sale: Dictionary = {}
	for second: int in 65:
		await sim.advance(1.0)
		for entry: Dictionary in save.economy.ledger:
			if entry.has("product"):
				sale = entry
				break
		if not sale.is_empty():
			break
	_check(not sale.is_empty(), "No household reached a staffed counter")
	if sale.is_empty():
		return
	var buyer: Dictionary = town.market.context(sale.buyer)
	var seller: Dictionary = town.market.context(sale.seller)
	_check(buyer.receipt.bought and not seller.receipt.bought, "Reversed sale information")
	_check(buyer.receipt.product == sale.product and seller.receipt.coins == -sale.coins,
		"Receipt disagreed with the ledger")
	var reply: Array = NpcLocalDialogue._market_lines(buyer, "spring", save.economy.price("food"))
	_check(reply.any(func(line: String) -> bool: return line.contains(sale.product)),
		"Buyer did not remember what they bought")
	var checkpoint: Dictionary = sim.reload_save()
	_check(checkpoint.error == OK and checkpoint.before == checkpoint.after, "Sale did not round-trip")
	await sim.reload_world()
	town = sim.life
	_check(town.market.context(sale.buyer).get("receipt") == buyer.receipt,
		"The buyer forgot the purchase after reloading")
	_check(town.market.context(sale.seller).get("receipt") == seller.receipt,
		"The merchant forgot the sale after reloading")
	var index: int = town.market.SELLERS.find(sale.seller)
	town.set_debug_climate(3, "clear")
	_check(town.market.context(sale.seller).specialty != sale.product,
		"Winter kept the spring menu")
	_check(town.market.context(sale.seller).receipt.product == sale.product,
		"Season change rewrote a completed transaction")
	town.set_debug_climate(3, "blizzard")
	_check(not town.market._staffed(index), "Stall stayed open in a blizzard")
	var remaining: int = save.economy.stock.food
	await sim.advance(5.0)
	_check(save.economy.stock.food == remaining, "Closed counter took another payment")
	print("In-person market sale: ", sale)
