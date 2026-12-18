extends SceneTree

const FakeDecisionService = preload("res://tests/fixtures/npc_fake_decision_service.gd")
const WorldAudio = preload("res://game/audio/world_audio.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _run() -> void:
	var cognition: Node = root.get_node("NpcCognition")
	var save: NpcWorldSave = cognition.save_game
	save.path = OS.get_temp_dir().path_join("arcadia-audio-%d.json" % OS.get_process_id())
	save.legacy_world_path = save.path + ".legacy-world"
	save.legacy_memory_path = save.path + ".legacy-memory"
	save.from_data(NpcWorldSave.new().to_data())
	save.region_seed = 274415
	var backend := FakeDecisionService.new()
	root.add_child(backend)
	cognition.backend = backend
	cognition.decisions.transport = backend
	var world: Node2D = load("res://game/world/scenes/world.tscn").instantiate()
	world.audio_enabled = true
	root.add_child(world)
	current_scene = world
	var mix := world.get_node_or_null("Region/WorldAudio") as WorldAudio
	if mix == null:
		push_error("Audio failed to initialize")
		quit(1)
		return
	var player := mix.listener
	player.set_physics_process(false)
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 2.0
	var slot := AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0, capture)
	await create_timer(0.65).timeout
	var samples := capture.get_buffer(capture.get_frames_available())
	var peak := 0.0
	for sample: Vector2 in samples:
		peak = maxf(peak, sample.abs().x)
	print("Master capture: ", samples.size(), " frames, peak ", peak)
	_check(peak > 0.0001 and peak < 1.0, "Empty or clipping master output")
	AudioServer.remove_bus_effect(0, slot)
	_check(mix._beds.has(mix.music), "No music")
	mix.at("song", player.global_position + Vector2(110, 0), &"World", -18)
	var filtered := false
	for channel: AudioStreamPlayer2D in mix._voices:
		if channel.bus == &"FarWorld":
			filtered = true
	_check(filtered, "Missing distance filter")
	var river := Vector2(RegionLayout.river_left_at(4)*8, 32)
	var panner := AudioServer.get_bus_effect(AudioServer.get_bus_index("water"), 0) as AudioEffectPanner
	mix._exterior(.1, river, {"water": -20})
	_check(panner.pan > 0, "River should sound to the right of west bank")
	mix._exterior(.1, river + Vector2(72, 0), {"water": -20})
	_check(panner.pan < 0, "River should sound to the left of east bank")
	var resident: BaseNpc = get_first_node_in_group("town_residents")
	resident.set_physics_process(false)
	resident.global_position = player.global_position + Vector2(18, 0)
	resident.world_space = player.world_space
	var voice: ActorAudio = mix._actors[resident.get_instance_id()]
	voice.speak("Good morning.")
	await create_timer(0.09).timeout
	_check(voice._speech != null and voice._speech.playing, "Missing dialogue bleeps")
	resident.world_space = &"school"
	await process_frame
	await process_frame
	_check(not mix.audible(resident) and not voice._speech.playing, "Speech crossed rooms")
	mix.life.set_debug_climate(3, "blizzard")
	mix._update_mix(0.2)
	_check(mix._targets.has("gust"), "Blizzard missing")
	mix.life.set_debug_climate(0, "rain")
	mix._update_mix(0.2)
	_check(mix._targets.has("rain") and not mix._targets.has("gust"), "Weather did not change")
	mix.life.buildings.move_player(player, &"school")
	mix._update_mix(1.6)
	_check(mix._targets.has("roof") and not mix._targets.has("rain"), "No indoor rain")
	_check(mix.music == "hearth", "No indoor score")
	mix.life.buildings.move_player(player, &"outdoors")
	_check(mix._targets.has("rain"), "Outdoor rain did not return")
	player.state_machine.transition_to(&"charge_loop")
	mix._update_mix(0.2)
	_check(mix._targets.has("charge"), "No charge loop")
	player.state_machine.transition_to(&"charge_attack")
	mix._update_mix(0.2)
	_check(not mix._targets.has("charge"), "Charge loop leaked")
	player.take_damage(1)
	mix._update_mix(0.2)
	_check(mix.music == "battle", "No battle music")
	var event := InputEventKey.new()
	event.keycode = KEY_F4
	event.pressed = true
	root.push_input(event)
	await process_frame
	_check(player.is_input_blocked(), "Mixer did not capture input")
	var path := OS.get_environment("ARCADIA_AUDIO_SCREENSHOT")
	if not path.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(path)
	var settings: Node = mix.get_node("SoundSettings")
	settings.config_path = save.path + ".cfg"
	settings._first.value = 0
	_check(AudioServer.is_bus_mute(0), "Master did not mute")
	settings._first.value = 87
	_check(not AudioServer.is_bus_mute(0), "Master stayed muted")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape)
	await process_frame
	var config := ConfigFile.new()
	_check(config.load(settings.config_path) == OK and config.get_value("volume", "Master") == 87,
		"Mixer settings did not persist")
	_check(not player.is_input_blocked(), "Mixer kept input locked")
	DirAccess.remove_absolute(settings.config_path)
	player.take_damage(100)
	mix._update_mix(0.2)
	_check(mix.music == "fallen", "Player death did not override combat")
	world.queue_free()
	# The audio thread retires playback references on its own mixer clock.
	await create_timer(0.25).timeout
	DirAccess.remove_absolute(save.path)
	print("Audio failures: ", failures)
	quit(0 if failures.is_empty() else 1)
