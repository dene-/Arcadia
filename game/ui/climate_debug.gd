extends CanvasLayer

## Live controls. Closing keeps the preview. Reset restores the seeded calendar.
signal changed(season: int, weather: String)

var _panel := Panel.new()
var _seasons: Array[Button] = []
var _weather: Array[Button] = []
var _season: int = -1
var _front: String = ""
var _previous_focus: WeakRef
var _season_label: Label
var _weather_label: Label

func _ready() -> void:
	name = "ClimateDebug"
	layer = 90
	_panel.theme = preload("res://assets/art/ui/theme.tres")
	_panel.position = Vector2(4, 22)
	_panel.size = Vector2(232, 132)
	add_child(_panel)
	_season_label = _heading(6)
	_weather_label = _heading(43)
	_update_labels()
	for index: int in TownClimate.SEASONS.size():
		var button: Button = _button(TownClimate.SEASONS[index], index, 20)
		button.pressed.connect(_select.bind(index, true))
		_seasons.append(button)
	for index: int in TownClimate.WEATHER.size():
		var button: Button = _button(TownClimate.WEATHER[index], index, 57)
		button.pressed.connect(_select.bind(index, false))
		_weather.append(button)
	var reset: Button = _button("Reset both", 0, 104)
	reset.size.x = 106
	reset.pressed.connect(_reset)
	var close: Button = _button("Close  F3", 2, 104)
	close.size.x = 106
	close.pressed.connect(_close)
	hide()

func _heading(y: int) -> Label:
	var label := Label.new()
	label.position = Vector2(10, y)
	_panel.add_child(label)
	return label

func _update_labels() -> void:
	var season: String = TownClimate.SEASONS[_season].capitalize() if _season >= 0 else "Auto"
	var weather: String = _front.capitalize() if not _front.is_empty() else "Auto"
	_season_label.text = "Season  /  " + season
	_weather_label.text = "Weather  /  " + weather
	if _season >= 0:
		_season_label.text += "     Select again for auto"
	if not _front.is_empty():
		_weather_label.text += "     Select again for auto"

func _button(title: String, index: int, top: int) -> Button:
	var button := Button.new()
	button.text = title.left(1).to_upper() + title.substr(1)
	button.position = Vector2(7 + index % 4 * 55, top + floori(index / 4.0) * 21)
	button.size = Vector2(53, 19)
	_panel.add_child(button)
	return button

func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"climate_debug"):
		if visible:
			_close()
		else:
			var focus: Control = get_viewport().gui_get_focus_owner()
			_previous_focus = weakref(focus) if focus != null else null
			add_to_group(&"blocking_player_input")
			show()
			_seasons[maxi(0, _season)].grab_focus()
	elif visible and event.is_action_pressed(&"ui_cancel"):
		_close()
	else:
		return
	get_viewport().set_input_as_handled()

func _close() -> void:
	remove_from_group(&"blocking_player_input")
	hide()
	if _previous_focus != null:
		var focus := _previous_focus.get_ref() as Control
		if is_instance_valid(focus) and focus.is_visible_in_tree():
			focus.grab_focus()

func _reset() -> void:
	_season = -1
	_front = ""
	_apply()

func _select(index: int, season: bool) -> void:
	if season:
		_season = -1 if _season == index else index
	else:
		var next: String = TownClimate.WEATHER[index]
		_front = "" if _front == next else next
	_apply()

func _apply() -> void:
	_update_labels()
	for index: int in _seasons.size():
		_seasons[index].self_modulate = Color("ffc167") if index == _season else Color.WHITE
	for index: int in _weather.size():
		_weather[index].self_modulate = Color("ffc167") if TownClimate.WEATHER[index] == _front else Color.WHITE
	changed.emit(_season, _front)
