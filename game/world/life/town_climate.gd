class_name TownClimate
extends RefCounted

## Seven-day seasons. Four-hour weather fronts derive from the map seed and absolute
## game time, so loading a save cannot reroll the weather or consume a resident's RNG.
const SEASONS: Array[String] = ["spring", "summer", "autumn", "winter"]
const WET_CHANCE: Array[int] = [28, 12, 38, 32]

static func at(seed_value: int, minute: float) -> Dictionary:
	var season: int = posmod(floori(minute / 10080.0), 4)
	var front: int = floori(minute / 240.0)
	var random := RandomNumberGenerator.new()
	random.seed = hash([seed_value, front, "weather"])
	var roll: int = random.randi_range(0, 99)
	var weather: String = "clear"
	if roll < WET_CHANCE[season]:
		weather = "snow" if season == 3 else "rain"
	elif roll < WET_CHANCE[season] + 20:
		weather = "overcast"
	var hour: int = posmod(floori(minute / 60.0), 24)
	var temperature: int = [12, 23, 10, 0][season] + (roll % 5) - 2
	if hour < 7 or hour >= 19:
		temperature -= 5
	if weather == "rain":
		temperature -= 3
	return {"season": SEASONS[season], "weather": weather, "temperature": temperature,
		"night": hour < 6 or hour >= 20, "wet": weather in ["rain", "snow"]}

static func lines(climate: Dictionary) -> Array:
	var result: Array = []
	match climate.weather:
		"rain":
			result = ["Hear that rain on the roofs?", "Good weather for a seat by the fire.",
				"The paths will be mud before long.", "I hope the grain is under cover."]
		"snow":
			result = ["Snow makes the whole town quiet.", "Mind your footing on the bridge.",
				"Snow again. Best keep the fire going."]
		"overcast":
			result = ["The sky's the color of tin.", "Those clouds have me watching the sky.",
				"Hard to tell the hour under that sky."]
		_:
			result = ["A clear sky for once.", "You can see a long way today.",
				"I like the air down by the water."]
	if climate.temperature <= 5:
		result.append("It's cold enough for a second cloak.")
	elif climate.temperature >= 22:
		result.append("I'll take the shady side of the street.")
	result.append("There's a feel of %s in the air." % climate.season)
	return result
