class_name NpcLocalDialogue
extends RefCounted

## Topics are chosen from the speaker's own circumstances. Keep only the fingerprints
## of delivered lines, so cancelled replies never change what someone remembers saying.
const HISTORY: int = 20
const STALL_TIPS: Dictionary = {
	"radishes": "I eat the little radishes whole, with a dab of butter.",
	"river trout": "I tuck a sprig of dill inside the trout before I grill it.",
	"oat rolls": "Split an oat roll while it's warm and let the butter soak in.",
	"berries": "Keep the berries on top of your basket. They bruise so easily.",
	"perch": "I save the perch heads for broth.",
	"honey cakes": "A little burnt honey at the edges makes the best cakes.",
	"apples": "I keep the tart apples for pies.",
	"smoked trout": "Flake a little smoked trout over hot potatoes. That's my supper.",
	"rye loaves": "Give the rye a day. It slices thinner tomorrow.",
	"turnips": "Don't throw the turnip greens away. I stir them into soup.",
	"salt fish": "I soak salt fish overnight and change the water at dawn.",
	"flatbread": "A moment on a hot stone softens the flatbread right up.",
}
const TRADES: Dictionary = {
	"blacksmith": ["Mind the filings on the step.", "Listen to the ring. A cracked bar sounds quite dead.", "A hinge takes longer than you'd think."],
	"jeweller": ["Hold a stone against the sky to see its flaws.", "I keep a cloth below the bench to catch the silver.", "Fine chains are hard on the eyes."],
	"alchemist": ["The blue jars are for dried roots.", "Have you seen any yarrow by the river?", "That bitter smell sticks to everything."],
	"cooker": ["The crust is my favorite part.", "Leave room for a second helping.", "I could stir that pot in my sleep."],
	"tailor": ["Hold still. You've a loose thread.", "I save the offcuts for patchwork.", "A good coat should last a child two winters."],
	"carpenter": ["Green oak twists as it dries.", "The trick is to cut with the grain.", "I could use a second pair of hands on the long boards."],
	"butcher": ["A sharp knife saves a sore wrist.", "Keep the bones for broth.", "A pinch of salt makes all the difference."],
	"dyer": ["My hands give away my trade.", "The first rinse always runs red.", "I want a blue as dark as the river at dusk."],
	"furrier": ["You can tell a winter hide by touch.", "The seams ought to lie flat.", "I keep my best scraps for lining gloves."],
	"farmer": ["You can smell good soil.", "I watch the birds to see where the seed's too shallow.", "I'd like a new handle for my hoe."],
	"farmhand": ["My boots are full of chaff.", "We turn the soil by hand here.", "Those rows look shorter from the road."],
	"guard": ["Keep the bridge clear for carts.", "I know every loose stone on my round.", "Sound carries a long way after dark."],
	"child": ["Bet I can beat you to the green!", "Do you know how to whistle through a leaf?", "I can write my own name now."],
	"teacher": ["Letters first, sums after.", "A question is worth a page of copying.", "Chalk gets into every pocket."],
	"fisher": ["The water goes quiet before a bite.", "I mend my nets in the shade.", "Watch where the current breaks."],
	"miller": ["Flour finds its way under every door.", "I can hear when the stones need dressing.", "Dry sacks keep the grain sweet."],
	"baker": ["Try the heel while it's warm.", "A slow rise makes a fine loaf.", "I wake well before the first cart."],
	"herb gatherer": ["Crush a leaf between your fingers.", "I leave the roots so the plant comes back.", "I tie each bundle with a different knot."],
	"cooper": ["A dry cask needs a soak.", "Each stave has its own curve."],
	"weaver": ["One broken thread can spoil a whole row.", "The shuttle has a rhythm of its own."],
	"bookkeeper": ["It only takes one wrong mark.", "I count it twice before I close the book."],
	"leatherworker": ["A little oil keeps the leather soft.", "I punch the holes before I sew."],
	"delivery worker": ["I know a shortcut past the yards.", "A balanced basket saves your back."],
}
const SPEECH: Dictionary = {
	"warn": ["Stand clear!", "Get back!", "Keep your distance!"],
	"call_for_help": ["Help, over here!", "Someone fetch the watch!", "We need help!"],
	"protest": ["Get off me!", "Stop that!", "Leave me alone!"],
	"grieve": ["Oh, no...", "Please, wake up.", "I can't bear this."],
	"report": ["There's trouble. Listen closely.", "I have something to report."],
	"acknowledge": ["Understood.", "I hear you.", "I'll see to it."],
	"request_help": ["Can you give me a hand?", "Please, I need your help."],
	"decline": ["I can't just now.", "You'll have to ask someone else."],
	"reply": ["Who told you that?", "I'll keep that in mind.", "You think so?", "Go on, I'm listening."],
	"farewell": ["Safe home.", "Until next time.", "Mind the road.", "Be well.", "See you around.", "Take care, Den."],
	"remark": ["What's that?", "Did you hear that?", "Something's going on."],
}
var _history: Dictionary = {}
var _village: Array = []

func delivered(id: String, line: String, topic: String = "") -> void:
	if line.is_empty() or id.is_empty():
		return
	var history: Array = _history.get(id, [])
	history.append({"line": line.hash(), "topic": topic.substr(0, 40)})
	if history.size() > HISTORY:
		history.pop_front()
	_history[id] = history
	_village.append(line.hash())
	if _village.size() > 12:
		_village.pop_front()

func to_data() -> Dictionary:
	return _history.duplicate(true)

func from_data(data: Variant) -> bool:
	if not data is Dictionary or data.size() > 512:
		return false
	for id: Variant in data:
		if not id is String or id.length() > 200 or not data[id] is Array or data[id].size() > HISTORY:
			return false
		for entry: Variant in data[id]:
			if not entry is Dictionary or entry.size() != 2 or not NpcMemory.is_integer(entry.get("line")) \
					or not entry.get("topic") is String or entry.topic.length() > 40:
				return false
	_history = data.duplicate(true)
	_village.clear()
	return true

# Lowest penalty wins. Prefer a new thought over a paraphrase, with a per-speaker tie break.
func pick(id: String, topics: Dictionary, turn: int) -> Dictionary:
	var history: Array = _history.get(id, [])
	var best: Dictionary = {}
	var lowest: float = INF
	for topic: String in topics:
		var age: int = 0
		for previous: Dictionary in history:
			age += 1
			if previous.topic == topic:
				age = 0
		for line: String in topics[topic]:
			var score: float = float(hash([id, turn, line]) % 1000) / 1000.0
			if not history.is_empty() and age < 3:
				score += 3 - age
			if line.hash() in _village:
				score += 4.0
			for i: int in history.size():
				if int(history[i].line) == line.hash():
					score += 20 + i
			if score < lowest:
				lowest = score
				best = {"topic": topic, "line": line}
	return best

static func _trade(job: String) -> Array:
	if job.begins_with("retired"):
		return ["I was a %s. I still miss it some days." % job.trim_prefix("retired "),
			"I've time for a walk these days.", "I like to see how the young ones do it."]
	return TRADES.get(job.trim_prefix("apprentice "), ["There's a knack to my work.",
		"Every %s has a different way of doing it." % job])

static func _news(world: NpcWorldSave, id: String) -> Array:
	var result: Array = []
	for account: Dictionary in world.life.rumors.get_known(id, world.life.minute):
		var lead: String = "%s told me" % account.source_name if account.hops > 0 else "What I remember is this"
		result.append("%s. %s" % [lead, String(account.text).substr(0, 130)])
	if result.is_empty():
		return ["Nothing new has reached me.", "You've likely heard more than I have.",
			"Ask around the square. I've no news today.", "I haven't heard anything I'd pass on."]
	return result

static func _climate(world: NpcWorldSave, request: Dictionary) -> Dictionary:
	var context: Dictionary = request.get("context", {})
	if context.has("climate"):
		return context.climate
	var sky: Dictionary = world.life.climate_at(world.region_seed, world.life.minute)
	return {"season": sky.season, "day": sky.day}

static func _weather_lines(view: Dictionary, job: String) -> Array:
	var lines: Array = TownClimate.lines(view)
	var weather: String = view.get("weather", view.get("sound", ""))
	if weather in ["rain", "downpour"]:
		match job:
			"farmer", "farmhand":
				lines.append("A little rain helps. Too much washes the seed away.")
			"miller", "baker":
				lines.append("One leak in the roof and the flour's ruined.")
			"dyer", "weaver", "tailor":
				lines.append("How am I to dry cloth in this rain?")
	elif weather in ["fog", "blizzard"] and job == "guard":
		lines.append("I have to get close to make out a face.")
	elif weather == "heatwave" and job in ["blacksmith", "baker", "cooker"]:
		lines.append("Imagine standing by a fire in this heat.")
	elif weather == "snow" and job == "child":
		lines.append("Do you think it'll stick enough to make a snowball?")
	return lines

static func _season_lines(view: Dictionary, job: String, fixed: bool = false) -> Array:
	var index: int = TownClimate.SEASONS.find(view.season)
	var lines: Array = [
		["Spring mud takes a boot clean off.", "I like the first green of spring."],
		["I love these long summer evenings.", "In summer I do my errands early."],
		["Autumn's the time to lay in wood.", "I like the copper leaves in autumn."],
		["Winter days are over in a blink.", "A warm hearth is worth a lot in winter."]
	][index].duplicate()
	var trades: Dictionary = {
		"farmer": ["Time to sow.", "I watch for dry soil.", "Time to bring the crop in.",
			"Winter gives me time to mend tools."],
		"guard": ["Mud makes for a slow round.", "Long days make the watch easier.",
			"I need a lamp earlier now.", "I keep moving to warm my toes."],
		"child": ["I like hunting for shoots.", "More daylight to play in!",
			"I like to crunch the leaves.", "I wish I had a sled."]
	}
	if trades.has(job):
		lines.append(trades[job][index])
	if view.day == TownClimate.DAYS_PER_SEASON and not fixed:
		lines.append("Tomorrow's the first day of %s." % TownClimate.SEASONS[(index + 1) % 4])
	return lines

## Brief handover after the ledger has accepted payment.
static func handover(world: NpcWorldSave, id: String, product: String) -> String:
	var offers: Array = ["Your %s. Thank you!" % product, "Fresh from the stall. Enjoy!",
		"Here you go. Mind the wrapping.", "Enjoy the %s!" % product]
	if product in ["oat rolls", "honey cakes", "rye loaves", "flatbread"]:
		offers.append("Wrap it in a cloth for the walk.")
	elif product in ["river trout", "perch"]:
		offers.append("Cook it while it's fresh.")
	else:
		offers.append("Pack it on top. There you are.")
	return world.life.dialogue.pick(id, {"market": offers}, int(world.life.minute)).line

## Only a participant gets to name the other party or quote a completed sale.
static func _market_lines(info: Dictionary, season: String, price: int) -> Array:
	var lines: Array = []
	if info.has("receipt"):
		var sale: Dictionary = info.receipt
		var first: String = String(sale.other).get_slice(" ", 0)
		if sale.bought:
			lines.append("I bought %s from %s today." % [sale.product, first])
			lines.append("I spent %d coins on %s for the house." % [sale.coins, sale.product])
		else:
			lines.append("%s bought %s from me today." % [first, sale.product])
			lines.append("I sold %d portions of %s for %d coins." % [
				sale.portions, sale.product, sale.coins])
	if info.get("role") == "seller":
		if not info.in_stock:
			lines.append("I'm out of %s." % info.product)
		elif info.serving:
			lines.append("I've got %s today. %d coins a portion." % [info.product, price])
			if STALL_TIPS.has(info.product):
				lines.append(STALL_TIPS[info.product])
		else:
			lines.append("I'm due at the %s stall." % info.product)
	elif info.get("role") == "buyer":
		lines.append("I'm after %s for the household." % info.product)
		lines.append("I hope there's enough %s left." % info.product)
	elif info.has("specialty"):
		lines.append("I usually sell %s in %s." % [info.specialty, season])
	return lines

static func _subjects(world: NpcWorldSave, id: String, request: Dictionary) -> Dictionary:
	var person: Dictionary = world.population.people.get(id, {})
	var life: TownLifeState = world.life
	var mind: NpcMindState = world.minds.get_mind(id)
	var tie: Dictionary = mind.relationships.get_relationship("player")
	var name: String = person.get("name", request.npc.profile.get("name", "a local"))
	var job: String = person.get("job", request.npc.profile.get("job", "villager"))
	var hour: int = int(life.minute / 60.0) % 24
	var time: String = "morning" if hour < 12 else ("afternoon" if hour < 18 else "evening")
	var aim: String = life.ambitions.aim(id)
	var climate: Dictionary = _climate(world, request)
	var house: String = person.get("household", "")
	var hungry: bool = world.economy.shortages.has(house)
	var wary: bool = NpcCompany.wary(tie) or tie.fear > 0.1 or tie.trust < -0.1
	var friendly: bool = tie.trust >= 0.15 or tie.affection >= 0.15
	var subjects: Dictionary = {}
	subjects.name = ["I'm %s." % name, "%s. I live here in Rekala." % name,
		"Most folk here call me %s." % name.get_slice(" ", 0)]
	subjects.work = _trade(job).duplicate()
	if person.get("age", 18) < 16:
		subjects.work.append("I've lessons at the schoolhouse.")
	elif not job.begins_with("retired"):
		subjects.work.append("I work as %s %s here in Rekala." % ["an" if job.left(1) in "aeiou" else "a", job])
	var record: Dictionary = life.ambitions.view(id)
	if int(record.get("level", 0)) > 0:
		subjects.work.append("I've come a long way since I started. I'm proud of that.")
	var activity: String = life.get_person(id).get("activity", "")
	var task_lines: Dictionary = {"work": "I can spare a moment before I get back to it.",
		"school": "We're supposed to be paying attention.", "medicine": "I'm fetching medicine for someone at home.",
		"practice": "I've been practising for this.", "meal": "You've caught me at mealtime.",
		"provision": "I'm here to get food for the household.", "indoors": "I'm waiting for a break in the weather."}
	if task_lines.has(activity):
		subjects.work.append(task_lines[activity])
	subjects.plans = ["I'd like to %s." % aim, "If I can find the time, I mean to %s." % aim,
		"One thing at a time. First I want to %s." % aim] if not aim.is_empty() else ["I'll see what tomorrow brings."]
	var tomorrow: String = life.bonds.appointment(id, life.day() + 1)
	if tomorrow == "player":
		subjects.plans = ["You and I are meeting in the square tomorrow at 17:15.", "Our meeting. Tomorrow, a quarter past five."]
	elif world.population.people.has(tomorrow):
		subjects.plans.push_front("I'm hoping to meet %s in the square tomorrow." % world.population.people[tomorrow].name)
	subjects.family = []
	for relative: String in person.get("kin", {}):
		if not world.population.people.has(relative):
			continue
		var kin: Dictionary = world.population.people[relative]
		if mind.knowledge.knows_dead(relative):
			subjects.family.append("I miss %s. The house feels different now." % kin.name)
		else:
			subjects.family.append("%s is my %s." % [kin.name, person.kin[relative]])
	if subjects.family.is_empty():
		subjects.family = ["I keep my family affairs to myself.", "Home is a quiet place for me."]
	var business: Dictionary = request.get("context", {}).get("market", {})
	var price: int = world.economy.price("food")
	subjects.market = _market_lines(business, climate.season, price)
	if subjects.market.is_empty():
		subjects.market = ["Food costs %d coins a portion." % price,
			"We're short of food at home." if hungry else "We try to keep a little food in reserve."]
		if world.economy.stock.get("food", 0) <= 0:
			subjects.market.append("There's no food left at market.")
		else:
			var goods: Array = preload("res://game/world/life/town_market.gd").GOODS[climate.season]
			subjects.market.append("In %s I look for %s at the market." % [
				climate.season, goods[absi(id.hash()) % goods.size()]])
	if business.get("role") == "seller":
		subjects.work = subjects.market.duplicate()
		subjects.plans.append("I'll pack up the stall at four.")
	elif business.get("role") == "buyer":
		subjects.plans = ["I'm picking up %s for home." % business.product]
	if world.economy.cold_homes.has(house):
		subjects.market.append("We couldn't get firewood. I hope the night stays mild.")
	subjects.weather = _weather_lines(climate, job)
	subjects.season = _season_lines(climate, job, world.life.debug_season >= 0)
	if business.has("specialty"):
		subjects.season.append("This is the season for %s at my stall." % business.specialty)
	if activity == "indoors":
		subjects.weather.append("I'm waiting for a break before I head back out.")
	if world.economy.cold_homes.has(house) and climate.season == "winter":
		subjects.season.append("Winter's hard on us. We couldn't get firewood.")
	subjects.news = _news(world, id)
	subjects.trust = ["I'd prefer a little distance.", "I haven't forgotten how you treated me."] if wary else (
		["I trust you, Den.", "You've been good to me.", "I'm glad we're friends."] if friendly else
		["We're still getting to know each other.", "Give it time. Trust takes a while."])
	subjects.mood = ["I'm well enough.", "A little peace would suit me.", "I could use some fresh air."]
	if world.economy.unwell.get(house, "") == id:
		subjects.mood = ["I'm feeling poorly. I need a little rest.", "I could use a warm blanket."]
	elif mind.emotion("grief", life.minute) > 0.25:
		subjects.mood = ["I still listen for footsteps that won't come.", "Some days are harder than others.",
			"Would you sit with me for a moment?"]
	elif mind.emotion("fear", life.minute) > 0.3:
		subjects.mood = ["Every little sound makes me jump.", "I'd feel safer indoors."]
	elif mind.needs.hunger >= 0.65 or hungry:
		subjects.mood = ["I could eat a whole loaf.", "My stomach's been growling all day."]
	elif mind.needs.fatigue > 0.6:
		subjects.mood = ["My feet ache.", "I'm ready for bed.", "It's been a long day."]
	var voice: Dictionary = life.personality_for(id, world.get_npc_seed()).voice
	subjects.hello = ["Good %s, Den." % time, "Where are you headed?", "Got a moment?",
		"How's the road today?", "There you are.", "What brings you my way?"]
	if voice.cadence == "BRISK":
		subjects.hello.append_array(["Den. What's up?", "Go on, then.", "Make it quick, will you?"])
	elif voice.questions == "PURPOSEFUL":
		subjects.hello.append_array(["Have you been down to the bridge?", "Any news from the square?"])
	else:
		subjects.hello.append_array(["Stay a while, there's time.", "I'd welcome a little company."])
	if business.get("serving", false):
		subjects.hello = ["Good %s, Den. Have a look." % time, "How's the market treating you?"]
		subjects.hello.append_array(subjects.market)
	elif business.get("role") == "buyer":
		subjects.hello.append_array(subjects.market)
	if wary:
		subjects.hello = ["What do you want?", "That's close enough.", "Say your piece.", "I'm listening. Briefly."]
	elif friendly:
		subjects.hello.append_array(["Good to see you again!", "Den! Just the person I wanted to see."])
	return subjects

static func chat(world: NpcWorldSave, request: Dictionary, body: Dictionary) -> Dictionary:
	var id: String = request.npc_id
	var deck: NpcLocalDialogue = world.life.dialogue
	var text: String = request.player.message
	var topic: String = request.get("reply_topic", "hello")
	var subjects: Dictionary = _subjects(world, id, request)
	var tie: Dictionary = world.minds.get_mind(id).relationships.get_relationship("player")
	var values: Dictionary = {"interaction_intent": "QUESTION", "response_mode": "NEUTRAL"}
	body.memory_writes = []
	body.recalled_memory_ids = []
	var options: Dictionary = {}
	var history: Array = deck._history.get(id, [])
	var player_name: String = request.player.get("identity", {}).get("name", "Den")
	match topic:
		"hello":
			values.interaction_intent = "GREETING"
			options.hello = subjects.hello
			if not history.is_empty():
				if NpcCompany.wary(tie):
					options.trust = subjects.trust
				else:
					for key: String in ["mood", "work", "season", "plans"]:
						options[key] = subjects[key]
					var view: Dictionary = _climate(world, request)
					if view.has("weather") or view.has("sound"):
						options.weather = subjects.weather
					if not world.life.rumors.get_known(id, world.life.minute).is_empty():
						options.news = subjects.news
		"road":
			options.road = ["Then keep an eye on the bend by the bridge.", "Take the high street. It's easier going.",
				"Stop by the square if you've time."]
		"listen":
			options.listen = subjects.plans
			options.work = subjects.work
		"comfort":
			values.interaction_intent = "KINDNESS"
			values.trust_change = "POSITIVE"
			options.comfort = ["Thanks. It's easier with someone here.", "That means a great deal.",
				"We could just sit a while.", "I'm glad you stopped."]
		"arrange":
			values.interaction_intent = "REQUEST"
			var life: TownLifeState = world.life
			var tomorrow: int = life.day() + 1
			var job: String = world.population.people.get(id, {}).get("job", "")
			var forecast: Dictionary = life.climate_at(world.region_seed, tomorrow * 1440.0 + 1035)
			if life.bonds.appointment(id, tomorrow) == "player":
				options.plans = ["We've agreed already. The square at 17:15 tomorrow."]
			elif job in ["", "cooker", "guard", "child"] or NpcCompany.wary(tie) or forecast.wet \
					or not life.bonds.appointment(id, tomorrow).is_empty() or not life.bonds.appointment(id, life.day()).is_empty():
				options.decline = ["I can't make tomorrow. Another day?", "Better catch me here instead."]
			else:
				options.arrange = ["I'll meet you in the square tomorrow at 17:15. I can stay until 18:00.",
					"Tomorrow then. The square, from 17:15 until 18:00."]
		"farewell":
			values.interaction_intent = "FAREWELL"
			values.should_end_conversation = 1.0
			options.farewell = SPEECH.farewell
		"surrender":
			if world.population.people.get(id, {}).get("job") == "guard":
				values.interaction_intent = "SURRENDER"
				values.should_end_conversation = 1.0
				options.surrender = ["Keep your hands where I can see them.", "All right. Stay still."]
			else:
				options.surrender = ["Tell the watch.", "Find a guard, Den."]
		"insult", "threat", "apology", "kindness", "promise":
			values.interaction_intent = topic.to_upper()
			values.memory_importance = 3
			values.emotional_intensity = 2
			values.should_remember = 1.0
			body.memory_writes.append({"type": "social", "source": "player_claim",
				"gist": "%s said, \"%s\"" % [player_name, text.substr(0, 130)],
				"topics": [topic], "people": ["player"]})
			match topic:
				"threat", "insult":
					values.trust_change = "NEGATIVE"
					values.affection_change = "NEGATIVE"
					values.response_mode = "GUARDED"
					if topic == "threat":
						values.fear_change = "POSITIVE"
					options[topic] = ["Watch your tongue.", "I won't forget that.", "That's enough, Den.",
						"Leave me be.", "What have I done to deserve that?"]
				"apology":
					values.suspicion_change = "NEGATIVE"
					values.trust_change = "POSITIVE" if tie.trust < 0 else "UNCHANGED"
					options.apology = ["I'll remember you said that.", "Give me a little time.",
						"I appreciate the apology.", "Let's start again, slowly."]
				"kindness":
					values.affection_change = "POSITIVE"
					values.response_mode = "WARM"
					options.kindness = ["That's kind of you.", "Thank you, Den.", "You've brightened my day.",
						"I needed to hear that.", "You always know what to say."]
				"promise":
					options.promise = ["I'm counting on you.", "I'll hold you to that.",
						"Then let's see it done.", "You have my ear. I'll remember."]
		"memory":
			options.memory = []
			for memory: Dictionary in request.memories:
				if memory.has("gist") and memory.source == "player_claim":
					options.memory.append("I remember this. " + String(memory.gist))
					body.recalled_memory_ids.append(memory.id)
			if options.memory.is_empty():
				options.memory = ["Remind me what you mean?", "I can't quite place it.", "Give me a clue."]
			else:
				values.should_retrieve_memories = 1.0
		_:
			if subjects.has(topic):
				options[topic] = subjects[topic]
			else:
				values.interaction_intent = "OTHER"
				options.other = ["I'm not sure I follow. Is it about work?", "What do you mean, Den?",
					"Are you asking about someone here?", "Could you put that another way?",
					"Is that about the market?", "You've lost me. Start at the beginning?"]
	# Follow-ups stay on subject first, then move toward a related question once
	# the speaker has exhausted the things they can say about the original subject.
	if options.has(topic) and topic in ["work", "weather", "season", "mood", "plans", "market", "news", "family"]:
		var exhausted: bool = true
		for candidate: String in options[topic]:
			if not history.any(func(previous: Dictionary) -> bool: return int(previous.line) == candidate.hash()):
				exhausted = false
				break
		if exhausted:
			var links: Dictionary = {"work": "plans", "weather": "season", "season": "work", "mood": "plans",
				"plans": "work", "market": "work", "news": "market", "family": "mood"}
			var related: String = links[topic]
			options[related] = subjects[related]
	if player_name != "Den":
		for key: String in options:
			var personal: Array[String] = []
			for phrase: String in options[key]:
				personal.append(phrase.replace("Den", player_name))
			options[key] = personal
	var chosen: Dictionary = deck.pick(id, options, world.memory.turn)
	body.response = chosen.line
	body.local_topic = chosen.topic
	return values

## Choices carry stable intents. Wording can vary without changing what the player does.
static func choices(world: NpcWorldSave, id: String, topic: String, line: String = "") -> Array[Dictionary]:
	var person: Dictionary = world.population.people.get(id, {})
	var role: String = person.get("job", "")
	var tie: Dictionary = world.minds.get_mind(id).relationships.get_relationship("player")
	var replies: Dictionary = {}
	match line:
		"Where are you headed?":
			replies.market = "To the market. How are prices?"
			replies.road = "I'm heading out of town."
		"Got a moment?", "I'd welcome a little company.", "Den! Just the person I wanted to see.":
			replies.listen = "Of course. What's on your mind?"
		"How's the road today?", "Have you been down to the bridge?":
			replies.road = "I'm about to head that way."
		"What brings you my way?", "What do you want?", "Any news from the square?":
			replies.news = "I was hoping you'd have news."
		"Would you sit with me for a moment?", "Some days are harder than others.", "I still listen for footsteps that won't come.":
			replies.comfort = "I'll stay with you."
	if topic in ["insult", "threat"] or tie.trust < 0:
		replies.apology = "I'm sorry. That was wrong."
	if topic in ["work", "plans", "market", "news", "family", "mood", "weather", "season"]:
		replies[topic] = "Tell me more."
	if topic != "market" and not replies.has("market"):
		var place: String = world.life.planned_place(id)
		if place.begins_with("stall:"):
			replies.market = "How's business at your stall?"
		elif place.begins_with("counter:"):
			replies.market = "What are you shopping for?"
	if topic == "weather":
		replies.season = "How's this season treating you?"
	if topic in ["mood", "family", "news"]:
		replies.kindness = "I'm glad you told me."
	if not world.life.rumors.get_known(id, world.life.minute).is_empty() and topic != "news":
		replies.news = "What's been happening?"
	if world.economy.shortages.has(person.get("household", "")):
		replies.market = "Do you have enough to eat?"
	if topic == "work" or topic == "name":
		replies.plans = "What are you working toward?"
	if topic == "plans" and role not in ["guard", "child", "cooker"]:
		replies.arrange = "Meet in the square tomorrow?"
	if role == "guard":
		replies.news = "Any trouble on your rounds?"
	if not replies.has("work"):
		replies.work = {"blacksmith": "What's on the anvil?", "guard": "How's the watch?",
			"child": "How are your lessons?", "cooker": "What's cooking?",
			"fisher": "How's the fishing?", "teacher": "How are your pupils?",
			"farmer": "How are the fields?"}.get(role, "How are things at work?")
	if not replies.has("mood"):
		replies.mood = "How are you feeling?"
	if not replies.has("news"):
		replies.news = "Any news from town?"
	if not replies.has("plans"):
		replies.plans = "What are your plans?"
	if not replies.has("family") and not person.get("kin", {}).is_empty():
		replies.family = "How's the family?"
	if not replies.has("market"):
		replies.market = "How are things at the market?"
	if not replies.has("weather"):
		replies.weather = "What do you make of this weather?"
	if not replies.has("season"):
		replies.season = "How's this season treating you?"
	if role not in ["guard", "cooker", "child", ""] and not replies.has("arrange"):
		replies.arrange = "Meet in the square tomorrow?"
	if not replies.has("kindness"):
		replies.kindness = "It's good to see you."
	if tie.familiarity > 0.02:
		replies.trust = "How do you feel about me?"
		replies.memory = "Remember what I told you?"
	else:
		replies.name = "What's your name?"
	replies.insult = "You're a fool."
	if role == "guard":
		replies.surrender = "I surrender."
	if role != "child":
		replies.threat = "You'll regret crossing me."
	var result: Array[Dictionary] = []
	for key: String in replies:
		result.append({"topic": key, "line": replies[key]})
	return result

static func say(world: NpcWorldSave, request: Dictionary) -> String:
	var id: String = request.npc_id
	var intent: String = request.intent
	var lines: Array = SPEECH.get(intent, SPEECH.remark)
	if intent == "share" and request.has("topic"):
		var news: String = String(request.topic.text).substr(0, 103)
		var source: String = String(request.topic.source_name).substr(0, 22)
		if int(request.topic.hops) > 0:
			lines = ["I heard this from %s. %s" % [source, news], "%s told me this. %s" % [source, news]]
		else:
			lines = ["What I remember is this. " + news, "Have you heard? " + news]
	elif intent in ["report", "request_help"] and request.has("event"):
		lines = ["Please listen. " + String(request.event.text).substr(0, 135)]
	elif intent == "small_talk":
		var other: String = request.listener.id
		var first: String = String(request.listener.name).get_slice(" ", 0)
		var mood: String = world.life.bonds.status(id, other)
		var job: String = world.population.people.get(id, {}).get("job", "villager")
		lines = _trade(job).duplicate()
		var climate: Dictionary = _climate(world, request)
		lines.append_array(_season_lines(climate, job, world.life.debug_season >= 0))
		if climate.has("weather") or climate.has("sound"):
			lines.append_array(_weather_lines(climate, job))
		lines.append_array(["How are things at home?", "Good to see you, %s." % first,
			"Any word from the market?", "Are you heading home soon?"])
		var business: Dictionary = request.get("context", {}).get("market", {})
		var trading: Array = _market_lines(business, climate.season, world.economy.price("food"))
		if business.get("serving", false) or business.get("role") == "buyer":
			lines = trading
		else:
			lines.append_array(trading)
		if mood == "strained":
			lines = ["Can we put yesterday behind us?", "I wish we'd parted on better terms."]
		elif mood == "courting":
			lines = ["Walk with me a while?", "I was hoping I'd see you, %s." % first]
		elif mood == "friend":
			lines.append_array(["I've missed our talks.", "There's my old friend!"])
		if world.life.bonds.appointment(id, world.life.day()) == other:
			lines = ["You made it!", "I saved you a spot.", "I'm glad we arranged this."]
	var chosen: Dictionary = world.life.dialogue.pick(id, {intent: lines}, int(world.life.minute))
	return String(chosen.line).substr(0, NpcReportSpeech.MAX_LENGTH)
