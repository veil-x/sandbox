extends Control
# The title screen: join a world, recent and favorite worlds, shop

const Items = preload("res://items.gd")
const UI = preload("res://ui_style.gd")
const SettingsPanel = preload("res://settings_panel.gd")
const WORLD_SCENE = "res://main.tscn"        # change if your game scene has another name

var name_box: LineEdit
var message: Label
var favorite_list: VBoxContainer
var recent_list: VBoxContainer
var overlay: Control           # shop or settings window

func _ready():
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back = ColorRect.new()
	back.color = Color("5aa9e6")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var page = VBoxContainer.new()
	page.custom_minimum_size = Vector2(460, 0)
	page.add_theme_constant_override("separation", 6)
	center.add_child(page)

	var title = make_label("NOVARIA", 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(title)

	var row = HBoxContainer.new()
	page.add_child(row)
	name_box = LineEdit.new()
	name_box.placeholder_text = "Enter world"
	name_box.max_length = 16
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.text_submitted.connect(join)
	row.add_child(name_box)
	row.add_child(make_button("Join", func(): join(name_box.text)))

	message = make_label("", 13)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(message)

	var columns = HBoxContainer.new()
	page.add_child(columns)
	recent_list = make_column(columns, "Recently Visited")
	favorite_list = make_column(columns, "Favorites")

	var bottom = HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(bottom)
	bottom.add_child(make_button("Shop", open_shop))
	bottom.add_child(make_button("Settings", open_settings))
	fill_lists()

func make_label(text, font_size = 14):
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	return label

func make_button(text, action: Callable):
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 34
	if action.is_valid():
		button.pressed.connect(action)
	return button

func make_column(parent, title):
	var panel = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var box = VBoxContainer.new()
	panel.add_child(box)
	box.add_child(make_label(title, 16))
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size.y = 100
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list

func fill_lists():
	for pair in [[recent_list, Save.recent], [favorite_list, Save.favorites]]:
		for child in pair[0].get_children():
			child.queue_free()
		for world_name in pair[1]:
			var row = HBoxContainer.new()
			pair[0].add_child(row)
			var button = make_button(world_name.to_upper(), join.bind(world_name))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(button)
			var mark = "- Fav" if Save.favorites.has(world_name) else "+ Fav"
			row.add_child(make_button(mark, favorite.bind(world_name)))

func favorite(world_name):
	Save.toggle_favorite(world_name)
	fill_lists()

func join(text):
	var world_name = text.strip_edges().to_lower()
	# only letters and numbers, so the name is always a safe file name
	if not RegEx.create_from_string("^[a-z0-9]{1,16}$").search(world_name):
		message.text = "Use 1-16 letters or numbers, no spaces"
		return
	if not ResourceLoader.exists(WORLD_SCENE):
		message.text = "World scene not found: " + WORLD_SCENE
		return
	if Net.mode == "client":     # online: the server sends the world
		Net.enter_world(world_name)
		return
	Save.join(world_name)
	get_tree().change_scene_to_file(WORLD_SCENE)

# A window in the middle of the screen
func open_window(title):
	close_window()
	overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.45)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel = PanelContainer.new()
	panel.custom_minimum_size.x = 380
	center.add_child(panel)
	var list = VBoxContainer.new()
	panel.add_child(list)
	var heading = HBoxContainer.new()
	list.add_child(heading)
	var label = make_label(title, 20)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(label)
	heading.add_child(make_button("X", close_window))
	return list

func close_window():
	if overlay:
		overlay.queue_free()
		overlay = null

func open_settings():
	open_window("Settings").add_child(SettingsPanel.new())

func open_shop(note = ""):
	var list = open_window("Shop")
	list.add_child(make_label("You have %d gems, %d Diamond Cubes"
		% [Save.gems, Save.inventory.get("diamond_block", 0)]))
	var view = ScrollContainer.new()
	view.custom_minimum_size = Vector2(360, 220)
	view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(view)
	var rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(rows)
	for entry in Items.SHOP:
		var amount = "%dx " % entry.count if entry.count > 1 else ""
		var button = make_button("%s%s: %s" % [amount, Items.title(entry.item), Items.price_text(entry)],
			buy.bind(entry))
		button.disabled = not Save.can_afford(entry)
		rows.add_child(button)
	if note != "":
		list.add_child(make_label(note, 13))

func buy(entry):
	open_shop.call_deferred(Save.buy(entry))
