class_name ActorAudio
extends Node

const TRADES := {
	"blacksmith": ["anvil", "sizzle"], "jeweller": ["coin", "anvil"],
	"alchemist": ["bubble", "vial"], "cooker": ["chop", "sizzle", "plate"],
	"tailor": ["shears", "cloth"], "carpenter": ["saw", "wood"],
	"butcher": ["chop"], "dyer": ["splash", "cloth"], "furrier": ["shears", "slide"],
	"farmer": ["dig", "crunch"], "farmhand": ["dig", "cloth"], "guard": ["latch"],
	"teacher": ["page", "quill"], "fisher": ["splash"], "miller": ["wood", "slide"],
	"baker": ["chop", "plate"], "herb gatherer": ["crunch"], "cooper": ["wood"],
	"weaver": ["loom"], "bookkeeper": ["quill"], "leatherworker": ["cloth", "chop"],
	"delivery worker": ["bag", "stack"],
}
var mix: AudioMix
var area: Soundscape
var actor: BaseActor
var npc: BaseNpc
var profile: NpcProfile
var monster := ""
var pitch := 1.0
var pursuing := false
var selling := false
var _next_activity := 0.0
var _step := -1
var _ran := false
var _seated := false
var _phase := ""
var _steps := 0
var _speech: DialogVoicePlayer
var _line := ""
var _progress := 0.0

func bind(source: BaseActor, mixer: AudioMix, region: Soundscape) -> void:
	set_process(false)
	actor = source
	mix = mixer
	area = region
	npc = actor as BaseNpc
	if npc != null:
		profile = npc.get_npc_profile()
		if npc.npc_data.ai_enabled:
			monster = "goblin" if npc.scene_file_path.ends_with("/goblin.tscn") else "orc"
			pitch = 1.65 if monster == "goblin" else 0.69
		elif profile != null:
			pitch = 1.0 + (hash(profile.npc_id) % 9 - 4) * 0.012
	actor.tree_exiting.connect(queue_free)
	actor.state_machine.transitioned.connect(_transition)
	actor.animated_sprite.frame_changed.connect(_frame)
	actor.swing_started.connect(_swing)
	_next_activity = mix.random.randf_range(1, 5)

func _swing() -> void:
	if npc != null:
		mix.play("swing", actor, &"Combat", -8, pitch)

func _transition(state: StringName, previous: StringName) -> void:
	if not mix.audible(actor):
		return
	if previous == &"jump" and state != &"dead":
		_footfall(true)
	if previous in [&"charge_build", &"charge_loop"] and state not in [&"charge_loop", &"charge_attack"]:
		mix.play("fade", actor, &"Combat", -13)
	if previous == &"sleep":
		mix.play("sigh", actor, &"Voices", -19, pitch)
	if previous in [&"walk", &"run"] and state == &"idle" and _ran:
		mix.play("slide", actor, &"Footsteps", -22)
	match state:
		&"walk", &"run":
			_steps = 0
			_step = -1
			_ran = false
		&"jump":
			mix.play("jump", actor, &"Footsteps", -11)
		&"attack":
			if npc == null:
				mix.play("swing", actor, &"Combat", -8)
			else:
				mix.play("effort", actor, &"Voices", -9, pitch)
		&"charge_build":
			mix.play("build", actor, &"Combat", -13)
		&"charge_loop":
			mix.play("ready", actor, &"Combat", -13)
		&"charge_attack":
			mix.play("slash", actor, &"Combat", -5)
			mix.play("effort", actor, &"Voices", -12)
		&"sleep":
			mix.play("cloth", actor, &"World", -18)
		&"dead":
			mix.play("body", actor, &"Combat", -10, pitch)

func _frame() -> void:
	if not mix.audible(actor) or actor.get_real_velocity().length_squared() < 4:
		return
	var sprite := actor.animated_sprite
	var clip := String(sprite.animation)
	if not (clip.begins_with("walk") or clip.begins_with("run")):
		return
	var frames := sprite.sprite_frames.get_frame_count(sprite.animation)
	var contact := int(sprite.frame * 2 >= frames)
	if contact == _step:
		return
	_step = contact
	var walk := npc.current_walk_speed() if npc != null else mix.listener.current_walk_speed()
	var running := actor.get_real_velocity().length() > walk * 1.15
	if running and not _ran:
		mix.play("cloth", actor, &"Footsteps", -22)
	if not running:
		_steps = 0
	else:
		_steps += 1
		if _steps > 16 and npc == null and mix.random.randf() < .21:
			mix.play("sigh", actor, &"Voices", -25)
			_steps = 0
	_ran = running
	_footfall(false)

func _footfall(landing: bool) -> void:
	var material := area.surface(actor.global_position, actor.world_space)
	var speed := actor.get_real_velocity().length()
	var pressure := 1.0 if landing else clampf(speed / 85.0, 0.1, 1.0)
	var level := (-19.0 if npc == null else -26.0) + pressure * 5.0
	level += mix.random.randf_range(-1.3, 1.0) - (0.9 if _step == 1 else 0.0)
	var weight := 0.76 if landing else sqrt(pitch) * (1.04 - pressure * .09)
	mix.play("step_" + material, actor, &"Footsteps", level, weight)
	if actor.world_space == &"outdoors" and area.sky.weather in ["rain", "downpour"]:
		mix.play("wet", actor, &"Footsteps", level - 9 + pressure*3)
	elif material in ["grass", "leaves"] and mix.random.randf() < pressure * .67:
		mix.play("brush", actor, &"Footsteps", level - 10)
	if landing or mix.random.randf() < pressure * .38:
		var cue := "gear" if npc == null or actor.is_in_group(&"town_guards") else "cloth"
		mix.play(cue, actor, &"Footsteps", level - 10)

## Use the same character oscillator and timing as the dialogue typewriter.
func speak(text: String) -> void:
	if not mix.audible(actor) or text.is_empty():
		return
	if _speech == null:
		_speech = DialogVoicePlayer.new()
		add_child(_speech)
	_line = text.left(32)
	_progress = 0.0
	set_process(true)

func _process(delta: float) -> void:
	if not mix.audible(actor) or actor.health <= 0 or _progress >= _line.length() + 4 \
			or get_node("/root/DialogManager").is_dialog_open():
		_speech.finish()
		set_process(false)
		return
	var distance := actor.global_position.distance_to(mix.listener.global_position)
	_speech.volume_db = -1.5 - distance * 0.12
	var start := floori(_progress)
	_progress += delta * DialogTypewriter.CHARACTERS_PER_SECOND
	for index: int in range(start, mini(floori(_progress), _line.length())):
		_speech.play_character(_line[index], index)

func sample(life: TownLife, elapsed: float) -> void:
	selling = false
	var alert := npc.has_enemy_target() and not npc.is_fighting_monster()
	if alert != pursuing:
		pursuing = alert
		var cue := monster if not monster.is_empty() else "effort"
		mix.play(cue if pursuing else "sigh", actor, &"Voices", -10 if pursuing else -17)
	_next_activity -= elapsed
	if not monster.is_empty():
		if not pursuing and _next_activity <= 0:
			mix.play(monster, actor, &"Voices", -23, 0.8)
			_next_activity = mix.random.randf_range(6, 15)
		return
	if life == null or profile == null or pursuing:
		return
	var brain := life.brain_for(profile.npc_id)
	if brain == null:
		return
	var task := brain.controller.current
	var phase := task.phase if task != null else ""
	if phase != _phase:
		if task is NpcGuardTask and phase == NpcGuardTask.PHASE_INVESTIGATE:
			mix.play("latch", actor, &"World", -17)
		elif task is NpcSafetyTask and phase == NpcSafetyTask.PHASE_FLEE:
			mix.play("effort", actor, &"Voices", -16)
		_phase = phase
	var routine := task as NpcRoutineTask
	var job := routine.confirmed_engagement() if routine != null else &""
	selling = job == &"work" and String(routine.params.place).begins_with("stall:")
	var seated: bool = job in [&"meal", &"school"] or (job != &"" and routine.params.place == "tavern")
	if seated != _seated:
		mix.play("slide", actor, &"World", -22, 0.68)
		_seated = seated
	if _next_activity > 0:
		return
	_next_activity = mix.random.randf_range(3.0, 7.0)
	if npc.is_sleeping():
		mix.play("snore", actor, &"Voices", -26, pitch)
		return
	if String(profile.npc_id) in life.save_game.economy.unwell.values():
		mix.play("cough", actor, &"Voices", -18, pitch)
		return
	if not npc.can_follow_routine():
		return
	var cues: Array = []
	match job:
		&"work":
			cues = ["bag", "cloth"] if selling else TRADES.get(profile.job, [])
		&"meal": cues = ["plate", "crunch", "bubble"]
		&"school", &"indoors": cues = ["page", "quill"]
		&"practice", &"provision": cues = ["bag"]
		&"medicine": cues = ["vial"]
		&"visit_grave": cues = ["cloth"]
		&"play":
			mix.play("cloth", actor, &"World", -21, pitch)
	if not cues.is_empty():
		mix.play(cues[mix.random.randi_range(0, cues.size() - 1)], actor, &"World", -18)
