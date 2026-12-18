extends CanvasLayer

var config_path := "user://audio.cfg"
var _settings := ConfigFile.new()
var _first: HSlider
var _mix: AudioMix

func _ready() -> void:
	layer = 95
	_mix = get_parent() as AudioMix
	name = "SoundSettings"
	_settings.load(config_path)
	var panel := Panel.new()
	panel.position = Vector2(18, 3)
	panel.size = Vector2(204, 154)
	panel.theme = preload("res://assets/art/ui/theme.tres")
	add_child(panel)
	_label(panel, "Sound", 10, 6)
	var close := Button.new()
	close.text = "Close  F4"
	close.position = Vector2(129, 4)
	close.size = Vector2(67, 16)
	close.pressed.connect(_close)
	panel.add_child(close)
	for i: int in AudioMix.BUSES.size():
		var bus: StringName = AudioMix.BUSES[i]
		var y := 22 + i * 14
		_label(panel, String(bus), 10, y + 4)
		var readout := _label(panel, "", 165, y + 4)
		var slider := HSlider.new()
		slider.position = Vector2(68, y - 1)
		slider.size = Vector2(91, 12)
		slider.add_theme_icon_override("grabber", _handle(Color("693623")))
		slider.add_theme_icon_override("grabber_highlight", _handle(Color("ffefb3")))
		slider.add_theme_stylebox_override("grabber_area", _track(Color("bf843f")))
		slider.add_theme_stylebox_override("grabber_area_highlight", _track(Color("ffc66a")))
		slider.add_theme_stylebox_override("slider", _track(Color("422b32")))
		slider.step = 1
		slider.value = float(_settings.get_value("volume", bus, 100))
		panel.add_child(slider)
		_apply(slider.value, bus, readout)
		slider.value_changed.connect(_apply.bind(bus, readout))
		if i == 0:
			_first = slider
	hide()

func _track(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	return style

func _handle(color: Color) -> Texture2D:
	var image := Image.create_empty(5, 9, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)

func _label(panel: Panel, title: String, x: int, y: int) -> Label:
	var label := Label.new()
	label.position = Vector2(x, y)
	label.text = title
	label.add_theme_font_size_override("font_size", 16 if title == "Sound" else 12)
	panel.add_child(label)
	return label

func _apply(value: float, bus: StringName, label: Label) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_mute(index, value <= 0)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(value / 100.0, 0.001)))
	label.text = "%d%%" % int(value)
	_settings.set_value("volume", bus, value)
	if visible and is_node_ready():
		_mix.ui("tick", -16)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"audio_settings"):
		if visible:
			_close()
		elif not get_tree().has_group(&"blocking_player_input") \
				and not get_node("/root/DialogManager").is_dialog_open():
			add_to_group(&"blocking_player_input")
			show()
			_first.grab_focus()
			_mix.ui("select")
	elif visible and event.is_action_pressed(&"ui_cancel"):
		_close()
	elif visible and (event.is_action(&"inventory_toggle") or event.is_action(&"climate_debug")):
		pass
	else:
		return
	get_viewport().set_input_as_handled()

func _close() -> void:
	hide()
	remove_from_group(&"blocking_player_input")
	_mix.ui("cancel")
	if _settings.save(config_path) != OK:
		push_warning("Could not save audio settings.")
