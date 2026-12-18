class_name TownClimate
extends RefCounted

## Four-hour fronts are pure functions of the map seed and absolute game time.
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const WEATHER: Array[String] = ["clear", "overcast", "fog", "rain", "downpour", "heatwave",
	"snow", "blizzard"]
const WET_CHANCE: Array[int] = [28, 12, 38, 32]
const DAYS_PER_SEASON := 7
const DAYLIGHT_SHIFT: Array[float] = [0.0, 1.5, -0.5, -2.0]

static func season_index(minute: float) -> int:
	return posmod(floori(minute / (1440.0 * DAYS_PER_SEASON)), SEASONS.size())

## Map local solar time to the atmosphere's spring lighting curve, keeping noon fixed.
static func solar_hour(minute: float, season: int = -1) -> float:
	var hour: float = fposmod(minute / 60.0, 24.0)
	var shift: float = DAYLIGHT_SHIFT[season_index(minute) if season < 0 else season]
	return 13.0 + (hour - 13.0) * 7.0 / (7.0 + shift)

static func at(seed_value: int, minute: float, season: int = -1, forced: String = "") -> Dictionary:
	if season < 0:
		season = season_index(minute)
	var front: int = floori(minute / 240.0)
	var random := RandomNumberGenerator.new()
	random.seed = hash([seed_value, front, "weather"])
	var roll: int = random.randi_range(0, 99)
	var hour: int = posmod(floori(minute / 60.0), 24)
	var weather: String = "clear"
	if not forced.is_empty():
		weather = forced
	elif roll < WET_CHANCE[season]:
		if season == 3:
			weather = "blizzard" if roll < 8 else "snow"
		else:
			weather = "downpour" if roll < 7 else "rain"
	elif hour >= 4 and hour < 8 and roll < WET_CHANCE[season] + (35 if season == 2 else 18):
		weather = "fog"
	elif roll < WET_CHANCE[season] + 20:
		weather = "overcast"
	elif season == 1 and hour >= 12 and hour < 16 and roll >= 65:
		weather = "heatwave"
	var sun: float = solar_hour(minute, season)
	var night: bool = sun < 6.0 or sun >= 20.0
	var temperature: int = [12, 23, 10, 0][season] + (roll % 5) - 2
	temperature += int({"rain": -3, "downpour": -4, "heatwave": 10, "blizzard": -7}.get(weather, 0))
	if night:
		temperature -= 5
	# Debug combinations can cross season boundaries.
	if weather in ["snow", "blizzard"]:
		temperature = mini(temperature, 0)
	elif weather == "heatwave":
		temperature = maxi(temperature, 30)
	var wet: bool = weather in ["rain", "snow", "downpour", "blizzard"]
	return {"season": SEASONS[season], "day": posmod(floori(minute / 1440.0), DAYS_PER_SEASON) + 1,
		"weather": weather, "temperature": temperature, "night": night, "wet": wet,
		"shelter": wet or weather == "heatwave"}

## A roof blocks the view. Rain and strong wind still carry through it.
static func perceived(sky: Dictionary, outside: bool, hearing: bool = true) -> Dictionary:
	var view: Dictionary = {"season": sky.season, "day": sky.day}
	if outside:
		view.merge({"weather": sky.weather, "temperature": sky.temperature, "night": sky.night})
	elif hearing and sky.weather in ["rain", "downpour", "blizzard"]:
		view.sound = "wind" if sky.weather == "blizzard" else sky.weather
	return view

static func lines(view: Dictionary) -> Array:
	var result: Array = []
	match view.get("weather", view.get("sound", "")):
		"rain":
			result = ["Hear that rain on the roofs?", "I hope the grain is under cover.",
				"The paths will be mud before long."]
		"downpour":
			result = ["What a racket that rain makes!", "I'd wait for the rain to ease.",
				"Hard to hear a word over that drumming."]
		"wind":
			result = ["Hear the shutters rattle?", "That wind gets in through every crack."]
		"snow":
			result = ["Snow makes the whole town quiet.", "Mind your footing on the bridge."]
		"blizzard":
			result = ["The snow's blowing sideways!", "I can barely see the road.",
				"Stay close. It's easy to lose someone in this snow."]
		"fog":
			result = ["That fog swallows the road.", "Keep to the near bank till it lifts.",
				"I can hear folk long before I see them."]
		"heatwave":
			result = ["Even the shade feels hot.", "Take water if you're going far.",
				"I'd leave the heavy work till dusk."]
		"overcast":
			result = ["The sky's the color of tin.", "Those clouds have me watching the sky."]
		"clear":
			result = ["A fine night for stars.", "Not a cloud up there."] if view.night else [
				"A clear sky for once.", "You can see a long way today."]
		_:
			result = ["What's it like out there?", "I can't see the sky from here."]
	if view.get("temperature", 12) <= 5:
		result.append("It's cold enough for a second cloak.")
	elif view.get("temperature", 12) >= 22 and not view.get("night", false):
		result.append("I'll take the shady side of the street.")
	return result
