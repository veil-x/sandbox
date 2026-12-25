extends ScrollContainer
# The Settings window content: three drawers (Audio, Controls, Graphics).
# Used by the in-game menu and the main screen. Values are stored by save.gd.

const FPS_CHOICES = [0, 30, 60]

var drawers = []     # [header button, body, title]

func _ready():
	custom_minimum_size = Vector2(380, 250)
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(list)

	var audio = add_drawer(list, "Audio")
	add_slider(audio, "Music volume", "music", 0.0, 1.0)
	add_slider(audio, "Effects volume", "effects", 0.0, 1.0)

	var controls = add_drawer(list, "Controls")
	add_slider(controls, "Button size", "button_size", 0.5, 1.4)
	add_slider(controls, "Button visibility", "button_opacity", 0.2, 1.0)
	add_toggle(controls, "Swap sides (left-handed)", "swap_sides")
	add_toggle(controls, "Pinch to zoom", "pinch_zoom")

	var graphics = add_drawer(list, "Graphics")
	add_toggle(graphics, "Particles", "particles")
	add_toggle(graphics, "Punch wobble", "wobble")
	add_toggle(graphics, "Clouds and stars", "sky_details")
	add_toggle(graphics, "Show FPS (in a world)", "show_fps")
	add_fps(graphics)

	tree_exiting.connect(Save.save_settings)

func make_button(text):
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 34
	return button

func add_drawer(list, title):
	var header = make_button("▶  " + title)
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	list.add_child(header)
	var body = VBoxContainer.new()
	body.visible = false
	list.add_child(body)
	drawers.append([header, body, title])
	header.pressed.connect(toggle_drawer.bind(body))
	return body

# Only one drawer is open at a time
func toggle_drawer(body):
	for drawer in drawers:
		drawer[1].visible = drawer[1] == body and not body.visible
		drawer[0].text = ("▼  " if drawer[1].visible else "▶  ") + drawer[2]

func add_row(body, title):
	var row = HBoxContainer.new()
	body.add_child(row)
	var label = Label.new()
	label.text = title
	label.custom_minimum_size.x = 180
	row.add_child(label)
	return row

func add_slider(body, title, id, low, high):
	var row = add_row(body, title)
	var slider = HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.05
	slider.value = Save.setting(id)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(110, 24)
	row.add_child(slider)
	var amount = Label.new()
	amount.custom_minimum_size.x = 44
	amount.text = "%d%%" % roundi(slider.value * 100)
	row.add_child(amount)
	slider.value_changed.connect(func(value):
		Save.set_setting(id, value)
		amount.text = "%d%%" % roundi(value * 100))

func add_toggle(body, title, id):
	var row = add_row(body, title)
	var button = make_button("ON" if Save.setting(id) else "OFF")
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(button)
	button.pressed.connect(func():
		Save.set_setting(id, not Save.setting(id))
		button.text = "ON" if Save.setting(id) else "OFF")

func add_fps(body):
	var row = add_row(body, "Frame rate limit")
	var name_of = func(fps): return "No limit" if fps == 0 else "%d FPS" % fps
	var button = make_button(name_of.call(int(Save.setting("fps_limit"))))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(button)
	button.pressed.connect(func():
		var index = (FPS_CHOICES.find(int(Save.setting("fps_limit"))) + 1) % FPS_CHOICES.size()
		Save.set_setting("fps_limit", FPS_CHOICES[index])
		button.text = name_of.call(FPS_CHOICES[index]))
