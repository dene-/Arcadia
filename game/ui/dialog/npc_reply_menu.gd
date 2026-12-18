class_name NpcReplyMenu
extends Control

## Attached to the existing speech panel. Draw the paper, wood and brass behind its
## typewriter so the speaker, reply and page tabs share one native-pixel frame.
signal chosen(topic: String, line: String)

const PAGE_SIZE: int = 3
const ROW: int = 13
const OUTLINE := Color("180f18")
const WOOD := Color("39202a")
const RIM := Color("82402c")
const BRASS := Color("cc803b")
const GOLD := Color("ffcd68")
const CREAM := Color("ffe6b5")
const INK := Color("46202a")
const RUBY := Color("aa3738")
const PALE := Color("fff3cf")

var _replies: Array[Dictionary] = []
var _buttons: Array[Button] = []
var _page: int = 0
var _page_step: int = 1
var _cursor: int = 0
var _paper: Panel
var _tag: Label
var _panel_height: float
var _label: RichTextLabel
var _label_height: float
var _tag_origin: Vector2
var _portrait: Texture2D
var _top: int = 0
var _typing: bool = false

func _ready() -> void:
	name = "ReplyMenu"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = -1
	custom_minimum_size.y = ROW * PAGE_SIZE + 6
	for i: int in PAGE_SIZE + 2:
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT if i < PAGE_SIZE else HORIZONTAL_ALIGNMENT_CENTER
		button.clip_text = true
		for state: String in ["normal", "pressed", "hover", "disabled"]:
			var style := StyleBoxEmpty.new()
			if i < PAGE_SIZE:
				style.content_margin_left = 13
				style.content_margin_right = 11
			button.add_theme_stylebox_override(state, style)
		button.mouse_entered.connect(_hover.bind(i))
		if i == PAGE_SIZE:
			button.gui_input.connect(_page_input)
			button.pressed.connect(func() -> void: _next_page(_page_step))
		else:
			button.pressed.connect(_press.bind(i))
		add_child(button)
		_buttons.append(button)
	resized.connect(_layout)

func _hover(index: int) -> void:
	if not _typing:
		_select(index)

func _layout() -> void:
	if not is_instance_valid(_paper):
		return
	_top = roundi(_paper.position.y - position.y)
	for i: int in PAGE_SIZE:
		_buttons[i].position = Vector2(5, i * ROW)
		_buttons[i].size = Vector2(size.x - 10, ROW)
	_buttons[PAGE_SIZE].position = Vector2(size.x - 108, _top - 9)
	_buttons[PAGE_SIZE].size = Vector2(53, 14)
	_buttons[PAGE_SIZE + 1].position = Vector2(size.x - 53, _top - 9)
	_buttons[PAGE_SIZE + 1].size = Vector2(49, 14)
	queue_redraw()

func present(replies: Array[Dictionary], panel: Panel, label: RichTextLabel, tag: Label,
		npc: BaseNpc) -> void:
	_replies = replies.duplicate(true)
	_page = 0
	_paper = panel
	_label = label
	_label_height = label.size.y
	_tag = tag
	_panel_height = panel.custom_minimum_size.y
	_paper.self_modulate.a = 0.0
	_paper.custom_minimum_size.y = clampf(label.get_content_height() + 16, 29, _panel_height)
	if _tag != null:
		_tag_origin = _tag.position
		_tag.position.x = 20
		_tag.position.y = -8
	var frames: SpriteFrames = npc.animated_sprite.sprite_frames
	_portrait = frames.get_frame_texture(&"idle", 0) if frames.has_animation(&"idle") else null
	_typing = true
	show()
	_select(0)
	_layout.call_deferred()

func enable_choices() -> void:
	_typing = false
	_select(0)

func dismiss() -> void:
	if not visible:
		return
	hide()
	if is_instance_valid(_paper):
		_paper.self_modulate.a = 1.0
		_paper.custom_minimum_size.y = _panel_height
	# A local reply can arrive in the same frame. Give the paginator its full
	# text area immediately, before the next deferred container layout.
	if is_instance_valid(_label):
		_label.size.y = _label_height
	if is_instance_valid(_tag):
		_tag.position = _tag_origin

func _select(index: int) -> void:
	if index != _cursor and is_inside_tree():
		get_tree().call_group(&"audio_mix", &"ui", "tick", -19.0)
	_cursor = index
	var pages: int = ceili(float(_replies.size()) / PAGE_SIZE)
	for i: int in _buttons.size():
		var button: Button = _buttons[i]
		var entry: int = _page * PAGE_SIZE + i
		if i < PAGE_SIZE:
			button.visible = entry < _replies.size()
			if button.visible:
				button.text = _replies[entry].line
		elif i == PAGE_SIZE:
			button.visible = pages > 1
			button.text = "More"
		else:
			button.text = "Goodbye"
		button.disabled = _typing
		var tint: Color = PALE if i == index else CREAM
		if i >= PAGE_SIZE:
			tint = INK if i == index else GOLD
		for color: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(color, tint)
		button.add_theme_color_override("font_disabled_color", Color("b88760"))
	queue_redraw()

func _draw() -> void:
	if not is_instance_valid(_paper) or _top >= 0:
		return
	var w: int = int(size.x)
	var h: int = int(size.y)
	# Behind the parchment, a dark bevel with cut corners and a line of hammered brass.
	_frame(0, -13, w, h + 13, OUTLINE)
	_frame(1, -12, w - 2, h + 10, RIM)
	_frame(2, -11, w - 4, h + 8, BRASS)
	_frame(3, -10, w - 6, h + 6, WOOD)
	_box(5, -4, w - 10, h, Color("2a1921"))
	draw_style_box(_paper.get_theme_stylebox("panel"), Rect2(0, _top, w, -_top - 2))
	_box(7, -4, w - 14, 1, Color("9b502d"))
	_box(8, -3, w - 16, 1, GOLD)
	_jewel(w / 2, -3, GOLD)
	for i: int in PAGE_SIZE:
		if not _buttons[i].visible:
			continue
		var y: int = i * ROW
		if i == _cursor and not _typing:
			_frame(5, y, w - 10, ROW, Color("601f2a"))
			_frame(6, y + 1, w - 12, ROW - 2, RUBY)
			_box(9, y + 1, w - 18, 1, Color("de5c42"))
			_chevron(10, y + 6, 1, GOLD)
			_chevron(w - 11, y + 6, -1, GOLD)
		else:
			_jewel(11, y + 6, Color("c5844f"))
	# Match the nameplate and use the resident's actual sprite as the portrait.
	_frame(4, _top - 10, 18, 17, OUTLINE)
	_frame(5, _top - 9, 16, 15, BRASS)
	_frame(6, _top - 8, 14, 13, GOLD)
	_frame(7, _top - 7, 12, 11, WOOD)
	if _portrait != null:
		draw_texture(_portrait, Vector2(13, _top - 2) - (_portrait.get_size() * 0.5).floor())
	for i: int in range(PAGE_SIZE, PAGE_SIZE + 2):
		if not _buttons[i].visible:
			continue
		var x: int = int(_buttons[i].position.x)
		var width: int = int(_buttons[i].size.x)
		var active: bool = i == _cursor and not _typing
		_frame(x, _top - 9, width, 14, OUTLINE)
		_frame(x + 1, _top - 8, width - 2, 12, GOLD if active else RIM)
		_frame(x + 2, _top - 7, width - 4, 10, CREAM if active else WOOD)
		if i == PAGE_SIZE:
			_chevron(x + 6, _top - 2, -1, INK if active else GOLD)
			_chevron(x + width - 7, _top - 2, 1, INK if active else GOLD)
	var count: int = ceili(float(_replies.size()) / PAGE_SIZE)
	if count > 1:
		var first: int = (w - (count - 1) * 7) / 2
		_box(first - 5, h - 5, (count - 1) * 7 + 11, 4, WOOD)
		for n: int in count:
			_jewel(first + n * 7, h - 4, PALE if n == _page else RIM)

func _box(x: int, y: int, w: int, h: int, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)

func _frame(x: int, y: int, w: int, h: int, color: Color) -> void:
	_box(x + 2, y, w - 4, h, color)
	_box(x + 1, y + 1, w - 2, h - 2, color)
	_box(x, y + 2, w, h - 4, color)

func _jewel(x: int, y: int, color: Color) -> void:
	_box(x - 2, y, 5, 1, OUTLINE)
	_box(x, y - 2, 1, 5, OUTLINE)
	_box(x - 1, y - 1, 3, 3, OUTLINE)
	_box(x - 1, y, 3, 1, color)
	_box(x, y - 1, 1, 3, color)

func _chevron(x: int, y: int, direction: int, color: Color) -> void:
	for dy: int in range(-2, 3):
		_box(x + direction * (1 - absi(dy)), y + dy, 2, 1, color)

func navigate(event: InputEvent) -> bool:
	if _typing:
		return false
	var step: int = 0
	if event.is_action_pressed("ui_down") or event.is_action_pressed("player_down"):
		step = 1
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("player_up"):
		step = -1
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("player_right"):
		_next_page(1)
		return true
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("player_left"):
		_next_page(-1)
		return true
	if step == 0:
		return false
	var index: int = posmod(_cursor + step, _buttons.size())
	while not _buttons[index].visible:
		index = posmod(index + step, _buttons.size())
	_select(index)
	return true

func _page_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_page_step = -1 if event.position.x < 14 else 1

func _next_page(step: int) -> void:
	if is_inside_tree():
		get_tree().call_group(&"audio_mix", &"ui", "page")
	var pages: int = ceili(float(_replies.size()) / PAGE_SIZE)
	_page = posmod(_page + step, maxi(pages, 1))
	_select(0)

func confirm() -> void:
	_press(_cursor)

func _press(index: int) -> void:
	if _typing or not is_visible_in_tree() or not _buttons[index].visible:
		return
	if index == PAGE_SIZE:
		_next_page(1)
	elif index == PAGE_SIZE + 1:
		chosen.emit("farewell", "Goodbye.")
	else:
		var reply: Dictionary = _replies[_page * PAGE_SIZE + index]
		chosen.emit(reply.topic, reply.line)
