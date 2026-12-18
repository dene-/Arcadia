class_name NpcCompany
extends RefCounted

## One resident's view of potential company for this decision. No access to other minds,
## live positions or schedules.
const VISIT_MEMORY: float = 50.0
const VENUE_RADIUS: float = 44.0
const RECENT_CHAT: float = 180.0

var _mind: NpcMindState
var _minute: float
var _comfort: float
var _curiosity: float
var _sociability: float
var _recent: Dictionary[String, float] = {}

func _init(mind: NpcMindState, traits: Dictionary, history: Array, minute: float) -> void:
	_mind = mind
	_minute = minute
	_comfort = maxf(mind.emotion("grief", minute), mind.emotion("fear", minute))
	_curiosity = float(traits.get("curiosity", 0.5))
	_sociability = float(traits.get("sociability", 0.5))
	for line: Dictionary in history:
		var age: float = minute - float(line.minute)
		if age >= 0.0 and age < RECENT_CHAT and line.get("delivered", false):
			_recent[line.with] = 1.0 - age / RECENT_CHAT

static func wary(tie: Dictionary) -> bool:
	return tie.fear >= 0.35 or tie.suspicion >= 0.65 or tie.trust <= -0.4 or tie.affection <= -0.5

## Curiosity draws people to strangers. In distress they look for the comfort of a familiar face.
func preference(other: String) -> float:
	var tie: Dictionary = _mind.relationships.get_relationship(other)
	if wary(tie):
		return -INF
	var bond: float = 0.5 * tie.affection + 0.35 * tie.trust + 0.15 * tie.respect
	var novelty: float = _curiosity * (1.0 - tie.familiarity)
	return bond + lerpf(0.35 * novelty, 0.5 * tie.familiarity, _comfort) \
		- 0.45 * tie.fear - 0.3 * tie.suspicion - 0.7 * float(_recent.get(other, 0.0))

## A resident who has had enough company may prefer a stroll. A strong need for
## company can draw even a reserved person back into the square.
func wants_company() -> bool:
	return _mind.needs.social >= _mind.tuning.need_pressing or _sociability + _mind.needs.social >= 0.9

func venues(evening: bool) -> Array[String]:
	var result: Array[String] = []
	if evening:
		result.assign(["tavern", "square"] if wants_company() else ["square", "tavern"])
	else:
		result.assign(["market", "square", "garden"] if wants_company() else ["garden", "square", "market"])
	return result

## Pick a public meeting place, never a private bedroom or a live target to chase.
func visit(places: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_score: float = 0.16
	for fact: Dictionary in _mind.knowledge.recent_sightings(_minute, VISIT_MEMORY):
		var other: String = fact.subject
		if other == "player" or other == _mind.npc_id or not _mind.relationships.has_subject(other):
			continue
		var score: float = preference(other) - 0.25 * (_minute - fact.observed_minute) / VISIT_MEMORY
		if score <= best_score or _mind.knowledge.knows_dead(other):
			continue
		var point := Vector2(fact.value.x, fact.value.y)
		var nearest: float = VENUE_RADIUS
		for venue: String in ["square", "market", "garden", "tavern"]:
			var place: Dictionary = places.get(venue, {})
			if place.is_empty() or place.get("space", "outdoors") != fact.value.space:
				continue
			var distance: float = point.distance_to(place.position)
			if distance <= nearest:
				nearest = distance
				best = {"place": venue, "companion": other, "sighting": point}
				best_score = score
	return best
