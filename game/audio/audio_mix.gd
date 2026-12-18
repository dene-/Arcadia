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
var _bags: Dictionary[String, Array] = {}
var _resume: Dictionary[String, float] = {}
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

## Draw each take once before repeating, without consuming gameplay randomness.
func variation(cue: String) -> String:
	if cue in UNIQUE:
		return cue
	var bag: Array = _bags.get(cue, [])
	if bag.is_empty():
		bag = range(8 if cue.begins_with("step_") else 3)
		_bags[cue] = bag
	var index := random.randi_range(0, bag.size() - 1)
	if bag[index] == _last.get(cue, -1):
		index = (index + 1) % bag.size()
	_last[cue] = bag.pop_at(index)
	return cue + str(_last[cue])

func _obstructed(point: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(listener.global_position, point, ActorFootprint.WORLD)
	ray.exclude = [listener.get_rid()]
	return not listener.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()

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
		elif voice.bus == bus or voice.bus == "Far" + String(bus):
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
	var key := variation(cue)
	var distance := point.distance_to(listener.global_position)
	var muffled := not center and distance > 12 and _obstructed(point)
	var distant := not center and (muffled or distance > 78)
	if not _cache.has(key):
		_cache[key] = load(ROOT + key + ".wav")
	free.stop()
	free.stream = _cache[key]
	free.bus = bus
	if distant and bus in [&"World", &"Combat", &"Voices", &"Footsteps"]:
		free.bus = StringName("Far" + String(bus))
	free.global_position = point
	free.panning_strength = 0.0 if center else 1.0
	free.volume_db = db - (5.0 if muffled else 0.0)
	free.pitch_scale = pitch if bus == &"UI" else pitch * random.randf_range(0.968, 1.032)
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
		var gain := -10.0 if music in ["battle", "hunt", "fallen"] else -12.0
		wanted[music] = gain - (7.0 if talking else 0.0)
	for key: String in wanted:
		if not _beds.has(key):
			var bed := AudioStreamPlayer.new()
			bed.bus = &"Ambience"
			if key == music:
				bed.bus = &"Music"
			elif key in ["water", "mill"]:
				bed.bus = StringName(key)
			elif key == "charge":
				bed.bus = &"Combat"
			elif key in ["rain", "pour", "roof", "gust"]:
				bed.bus = &"Weather"
			bed.stream = load(ROOT + key + ".ogg")
			bed.volume_linear = 0.0
			add_child(bed)
			_beds[key] = bed
			var offset := 0.0
			if bed.stream is AudioStreamOggVorbis and bed.stream.loop:
				if bed.bus == &"Music":
					offset = _resume.get(key, 0.0)
				elif bed.bus != &"Combat":
					offset = random.randf() * bed.stream.get_length()
			bed.play(offset)
		_targets[key] = db_to_linear(wanted[key])

func _process(delta: float) -> void:
	_clear_previous_room()
	for key: String in _beds.keys():
		var bed := _beds[key]
		var goal: float = _targets.get(key, 0.0)
		var speed := 30.0 if key == "charge" else 4.0
		if bed.bus == &"Music":
			# Short phrases begin after silence. Preserve their first hammer attack.
			speed = 24.0 if key.begins_with("field_") and goal > 0 else 1.6
		bed.volume_linear = lerpf(bed.volume_linear, goal, 1.0 - exp(-speed * delta))
		if goal == 0.0 and bed.volume_linear < 0.001:
			if bed.bus == &"Music" and bed.stream.loop:
				_resume[key] = bed.get_playback_position()
			bed.stop()
			bed.queue_free()
			_beds.erase(key)
