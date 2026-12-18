class_name NpcLocalPolicy
extends DialogBackendClient

## The normal game uses local rules. An explicit opt-in tries the HTTP provider first.
## Both paths use the same tickets, answer validation, incident limits and delivery guards.
var world: NpcWorldSave
var use_models: bool = false
var _retry_at: int = 0

func request_v2(path: String, request: Dictionary, deadline_ms: int, handle_id: String = "") -> Dictionary:
	if use_models and not request.has("reply_topic") and Time.get_ticks_msec() >= _retry_at:
		var remote: Dictionary = await super.request_v2(path, request, deadline_ms, handle_id)
		if remote.outcome in [OUTCOME_SUCCESS, OUTCOME_CANCELLED]:
			remote.body.erase("local_topic")
			return remote
		_retry_at = Time.get_ticks_msec() + 30000
	# Only a greeting or an explicit menu choice can produce an offline player turn.
	# In particular, never infer intent from a failed free-text request.
	if path == NpcDecisionService.CHAT_ROUTE and not request.has("reply_topic") \
			and request.player.message not in NpcConversation.OPENING_GREETINGS:
		return {"outcome": OUTCOME_UNAVAILABLE, "status": 0, "body": {}}
	return local_response(path, request)

func local_response(path: String, request: Dictionary) -> Dictionary:
	var id: String = request.npc_id
	var body: Dictionary = {"protocol_version": request.protocol_version, "request_id": request.request_id}
	var values: Dictionary = {}
	var questions: Dictionary = {}
	if path == NpcReportSpeech.PATH:
		body.response = NpcLocalDialogue.say(world, request)
	elif path == NpcDecisionService.CHAT_ROUTE:
		questions = NpcDecisionService.chat_questions()
		values = NpcLocalDialogue.chat(world, request, body)
	else:
		body.kind = request.kind
		body.prompt_version = request.prompt_version
		questions = NpcDecisionService._questions(request)
		var mind: NpcMindState = world.minds.get_mind(id)
		match StringName(request.kind):
			NpcDecisionTicket.SELECT_GOAL:
				values = _goals(mind, request.candidates)
			NpcDecisionTicket.APPRAISE:
				values = _appraise(mind, request.evidence)
			NpcDecisionTicket.SOCIAL:
				values = _social(mind, request)
			NpcDecisionTicket.LISTEN:
				var tie: Dictionary = request.state.get("relationship", {})
				var trust: float = float(tie.get("trust", 0.0)) - float(tie.get("suspicion", 0.0))
				values = {"believe_account": 0.9 if trust >= 0.15 else 0.45,
					"remember": 0.85, "importance": 2.0}
			NpcDecisionTicket.UTTERANCE:
				for intent: String in ["grieve", "protest", "call_for_help", "warn", "reply", "share", "small_talk"]:
					if intent in request.intents:
						values = {"speak": 1.0, "intent": intent}
						break
	if not questions.is_empty():
		body.judgments = _answers(questions, values)
	return {"outcome": OUTCOME_SUCCESS, "status": 200, "body": body}

# Suitability is only one part of the score. The existing policy also weighs obligation,
# personality, commitments, needs, and how recently the resident changed course.
func _goals(mind: NpcMindState, candidates: Array) -> Dictionary:
	var needs: Dictionary = mind.needs
	var tuning: NpcBehaviorTuning = mind.tuning
	var scores: Dictionary = {"PLAN": 3, "CHECK_RELATIVE": 4, "VISIT_GRAVE": 3,
		"MEAL": 4 if needs.hunger >= tuning.need_pressing else 1,
		"REST": 4 if needs.fatigue >= tuning.need_pressing else 1,
		"SOCIAL": 3 if needs.social >= tuning.need_pressing else 1,
		"VISIT": 3 if needs.social >= tuning.need_moderate else 1}
	var values: Dictionary = {}
	for candidate: Dictionary in candidates:
		var key: String = candidate.id
		values["suitability:" + key] = scores.get(key, 1)
		values["duration:" + key] = "BRIEF" if key in ["REST", "MEAL"] else "ORDINARY"
	return values

func _appraise(mind: NpcMindState, evidence: Array) -> Dictionary:
	if evidence.is_empty():
		return {}
	var observation: Dictionary = mind.evidence.item(evidence[0].id).get("observation", {})
	var death: bool = observation.get("kind") == "actor_died"
	var danger: bool = observation.get("facts", {}).get("danger_possible", false) \
		or evidence[0].modality == "touch" or observation.get("kind") in ["actor_hurt", "actor_attacked"]
	var values: Dictionary = {"immediate_danger": 1.0 if danger else 0.0,
		"remember": 0.95 if danger or death else 0.4, "importance": 4 if death else (3 if danger else 1),
		"fear": 3 if danger else 0, "grief": 2 if death else 0}
	for person: Dictionary in observation.get("participants", []):
		if person.get("role") != "aggressor" or person.get("id", "") in ["", mind.npc_id]:
			continue
		var prefix: String = "disposition:%s:" % person.id
		for dimension: String in ["trust", "fear"]:
			values[prefix + dimension + ":direction"] = "NEGATIVE" if dimension == "trust" else "POSITIVE"
			values[prefix + dimension + ":magnitude"] = 3
		values.anger = 2
	return values

func _social(mind: NpcMindState, request: Dictionary) -> Dictionary:
	var tie: Dictionary = request.state.get("relationship", {})
	var traits: Dictionary = world.life.personality_for(mind.npc_id, world.get_npc_seed()).traits
	var confidence: float = float(tie.get("trust", 0.0))
	var troubled: bool = mind.emotion("grief", world.life.minute) > 0.3
	var topic: String = NpcDecisionService.SMALL_TALK
	if not request.topics.is_empty() and confidence + 0.3 > traits.discretion:
		topic = request.topics[0]
	var tone: String = "concerned" if troubled else ("friendly" if confidence > 0.2 else "reserved")
	return {"engage": 1.0, "topic": topic, "tone": tone}

## Closed decisions are certain about the rule's output, not the truth of a report.
static func _answers(questions: Dictionary, values: Dictionary) -> Dictionary:
	var answers: Dictionary = {}
	for key: String in questions:
		var question: Dictionary = questions[key]
		if question.type == "noul":
			answers[key] = {"type": "noul", "noul": values.get(key, 0.0)}
			continue
		var score: bool = question.type == "score"
		var options: Array = ["0", "1", "2", "3", "4"] if score else question.options
		var fallback: Variant = 0 if score else ("UNCHANGED" if "UNCHANGED" in options else options[0])
		var value: Variant = values.get(key, fallback)
		var probabilities: Dictionary = {}
		for option: String in options:
			probabilities[option] = 1.0 if option == str(value) else 0.0
		answers[key] = {"type": question.type, "confidence": 1.0, "probabilities": probabilities}
		answers[key][question.type] = value
	return answers
