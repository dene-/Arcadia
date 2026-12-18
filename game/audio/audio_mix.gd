class_name AudioMix
extends Node

## One mix per live world. Positional effects die at the threshold of another room.
const ROOT := "res://assets/audio/"
const BUSES := [&"Master", &"Music", &"Ambience", &"Weather", &"Footsteps", &"Combat",
	&"Voices", &"World", &"UI"]
const UNIQUE := ["tick", "select", "confirm", "cancel", "reject", "ready", "coin", "tusk",
	"ear", "merge", "notice", "vial", "plate", "anvil", "bell", "build", "door"]
const LIMITS := {"Footsteps": 6, "Combat": 10, "Voices": 5, "World": 8, "UI": 4}
var listener: BasePlayer
var random := RandomNumberGenerator.new()
var _voices: Array[AudioStreamPlayer2D] = []
var _beds: Dictionary[String, AudioStreamPlayer] = {}
var _targets: Dictionary[String, float] = {}
var _cache: Dictionary[String, AudioStream] = {}
var _last: Dictionary[String, int] = {}
var _space: StringName
var _ui_time: int = -100

func _ready() -> void:
	add_to_group(&"audio_mix")
	_space = listener.world_space

func ui(cue: String, db: float = -12.0) -> void:
	if cue == "tick" and Time.get_ticks_msec() - _ui_time < 85:
		return
	_ui_time = Time.get_ticks_msec()
	play(cue, listener, &"UI", db)

func audible(actor: BaseActor) -> bool:
	return is_instance_valid(actor) and actor.world_space == listener.world_space \
		and actor.global_position.distance_squared_to(listener.global_position) < 180.0 * 180.0

func play(cue: String, actor: BaseActor, bus: StringName, db: float, pitch: float = 1.0) -> void:
	if audible(actor):
		at(cue, actor.global_position, bus, db, pitch, actor == listener)

func at(cue: String, point: Vector2, bus: StringName, db: float, pitch: float = 1.0,
		center: bool = false) -> void:
	if not center and point.distance_to(listener.global_position) >= 180.0:
		return
	_clear_previous_room()
	var free: AudioStreamPlayer2D
	var oldest: AudioStreamPlayer2D
	var count: int = 0
	for voice: AudioStreamPlayer2D in _voices:
		if not voice.playing:
			free = voice
		elif voice.bus == bus:
			count += 1
			if oldest == null or voice.get_playback_position() > oldest.get_playback_position():
				oldest = voice
	if count >= LIMITS.get(bus, 4):
		if not center:
			return
		free = oldest
	if free == null:
		free = AudioStreamPlayer2D.new()
		free.max_distance = 180.0
		add_child(free)
		_voices.append(free)
	var key := cue
	if cue not in UNIQUE:
		var variants := 4 if cue.begins_with("step_") else 3
		var index := (int(_last.get(cue, 0)) + random.randi_range(1, variants - 1)) % variants
		_last[cue] = index
		key += str(index)
	if not _cache.has(key):
		_cache[key] = load(ROOT + key + ".wav")
	free.stop()
	free.stream = _cache[key]
	free.bus = bus
	free.global_position = point
	free.panning_strength = 0.0 if center else 1.0
	free.volume_db = db
	free.pitch_scale = pitch * random.randf_range(0.956, 1.044)
	free.play()

func _clear_previous_room() -> void:
	if listener.world_space != _space:
		_space = listener.world_space
		for voice: AudioStreamPlayer2D in _voices:
			if voice.bus != &"UI":
				voice.stop()

## Submit the desired layers each update. Omitted layers fade out and release their streams.
func layers(wanted: Dictionary, music: String, talking: bool) -> void:
	_targets.clear()
	if not music.is_empty():
		wanted[music] = -17.0 if talking else -10.0
	for key: String in wanted:
		if not _beds.has(key):
			var bed := AudioStreamPlayer.new()
			bed.bus = &"Ambience"
			if key == music:
				bed.bus = &"Music"
			elif key == "charge":
				bed.bus = &"Combat"
			elif key in ["rain", "pour", "roof", "gust"]:
				bed.bus = &"Weather"
			bed.stream = load(ROOT + key + ".ogg")
			bed.volume_linear = 0.0
			add_child(bed)
			_beds[key] = bed
			bed.play()
		_targets[key] = db_to_linear(wanted[key])

func _process(delta: float) -> void:
	_clear_previous_room()
	for key: String in _beds.keys():
		var bed := _beds[key]
		var speed := 1.6 if bed.bus == &"Music" else 30.0 if key == "charge" else 4.0
		var goal: float = _targets.get(key, 0.0)
		bed.volume_linear = lerpf(bed.volume_linear, goal, 1.0 - exp(-speed * delta))
		if goal == 0.0 and bed.volume_linear < 0.001:
			bed.queue_free()
			_beds.erase(key)
