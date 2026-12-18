class_name ExplorationScore
extends RefCounted

## Each field can borrow the full arrangement after a pair of quieter solo phrases.
## Keep rests across borders so weaving along a bank cannot repeatedly cue a new piece.
const FIELDS := ["woods", "canopy", "mire", "stones", "river",
	"spring", "summer", "autumn", "winter"]
var _region := ""
var _playing := ""
var _remaining := 0.0
var _history: Dictionary[String, int] = {}
var _phrases := 0
var random := RandomNumberGenerator.new()

func advance(theme: String, delta: float, walking: bool, busy: bool) -> String:
	if theme not in FIELDS:
		_region = theme
		_playing = ""
		_remaining = 0
		_phrases = 0
		return theme
	if theme != _region:
		if _region not in FIELDS:
			_remaining = random.randf_range(2.5, 6.0)
		elif not _playing.is_empty():
			_remaining = random.randf_range(5.0, 10.0)
		_region = theme
		_playing = ""
	_remaining -= delta
	if _remaining > 0:
		return _playing
	if not _playing.is_empty():
		_playing = ""
		_remaining = random.randf_range(10, 23) if walking else random.randf_range(20, 39)
	elif not busy:
		if walking and _phrases >= 2:
			_playing = theme
			_remaining = random.randf_range(23, 38)
			_phrases = 0
		else:
			var last: int = _history.get(theme, -1)
			var take := random.randi_range(0, 2) if last < 0 else (last + random.randi_range(1, 2)) % 3
			_history[theme] = take
			_playing = "field_%s%d" % [theme, take]
			var stream := load(AudioMix.ROOT + _playing + ".ogg") as AudioStream
			_remaining = stream.get_length()
			_phrases += 1
	return _playing
