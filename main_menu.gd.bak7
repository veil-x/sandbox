extends Control
# The title screen: join a world, active / recent / favorite worlds, news, shop

const Items = preload("res://items.gd")
const UI = preload("res://ui_style.gd")
const SettingsPanel = preload("res://settings_panel.gd")
const WORLD_SCENE = "res://main.tscn"        # change if your game scene has another name
const TABS = ["Active", "Recent", "Favorites"]

var name_box: LineEdit
var message: Label
var account_label: Label
var account_button: Button
var news_label: Label
var world_list: VBoxContainer
var tab_buttons = {}
var tab = "Recent"
var was_online = false
var overlay: Control           # shop or settings window

func _ready():
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back = ColorRect.new()
	back.color = Color("5aa9e6")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)

	# the right side is left free for the CHAT and FRIENDS buttons
	var page = VBoxContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.offset_left = 8
	page.offset_right = -134
	page.offset_top = 28
	page.offset_bottom = -8
	page.add_theme_constant_override("separation", 6)
	add_child(page)

	var header = HBoxContainer.new()
	page.add_child(header)
	header.add_child(make_label("NOVARIA", 26))
	account_label = make_label("", 12)
	account_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	account_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(account_label)

	var row = HBoxContainer.new()
	page.add_child(row)
	name_box = LineEdit.new()
	name_box.placeholder_text = "Enter world"
	name_box.max_length = 16
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.text_submitted.connect(join)
	row.add_child(name_box)
	row.add_child(make_button("Join", func(): join(name_box.text)))

	message = make_label("", 12)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(message)

	var columns = HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(columns)

	var worlds = make_panel(columns, 1.3)
	var tabs = HBoxContainer.new()
	worlds.add_child(tabs)
	for title in TABS:
		var button = make_button(title, show_tab.bind(title))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
		tab_buttons[title] = button
	world_list = make_scroll(worlds)

	var news = make_panel(columns, 1.0)
	news.add_child(make_label("News", 16))
	news_label = make_label("", 12)
	news_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	news_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	make_scroll(news).add_child(news_label)

	var bottom = HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	page.add_child(bottom)
	bottom.add_child(make_button("Shop", open_shop))
	bottom.add_child(make_button("Settings", open_settings))
	account_button = make_button("", change_account)
	bottom.add_child(account_button)

	Net.front.lobby_changed.connect(refresh)
	was_online = online()
	show_tab("Active" if was_online else "Recent")

func online():
	return Net.mode == "client" and Net.logged_in

func make_label(text, font_size = 14):
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	return label

func make_button(text, action: Callable):
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 32
	if action.is_valid():
		button.pressed.connect(action)
	return button

func make_panel(parent, share):
	var panel = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = share
	parent.add_child(panel)
	var box = VBoxContainer.new()
	panel.add_child(box)
	return box

# A scrolling list that fills the rest of a panel
func make_scroll(parent):
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list

func show_tab(title):
	tab = title
	refresh()

func refresh():
	for title in tab_buttons:
		tab_buttons[title].add_theme_stylebox_override("normal",
			UI.box(UI.BLUE, UI.YELLOW) if title == tab else UI.box(UI.DARK))
	if online():
		account_label.text = "%s  -  %d online" % [Net.my_name, Net.front.lobby.online]
		account_button.text = "Log out"
		news_label.text = Net.front.lobby.news
	else:
		account_label.text = "Offline"
		account_button.text = "Log in"
		news_label.text = "Log in to see the news."
	fill_worlds()

func fill_worlds():
	for child in world_list.get_children():
		world_list.remove_child(child)
		child.queue_free()
	var names = Save.recent if tab == "Recent" else Save.favorites
	var counts = {}
	for entry in Net.front.lobby.worlds:
		counts[entry[0]] = entry[1]
	if tab == "Active":
		names = counts.keys()
	if names.is_empty():
		var empty = {"Active": "Nobody is in a world right now." if online() else "Log in to see active worlds.",
			"Recent": "Worlds you visit show up here.", "Favorites": "Tap + Fav to keep a world here."}[tab]
		var label = make_label(empty, 12)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		world_list.add_child(label)
	for world_name in names:
		var row = HBoxContainer.new()
		world_list.add_child(row)
		var text = world_name.to_upper()
		if counts.has(world_name):
			text += "  (%d)" % counts[world_name]
		var button = make_button(text, join.bind(world_name))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
		var mark = "- Fav" if Save.favorites.has(world_name) else "+ Fav"
		row.add_child(make_button(mark, favorite.bind(world_name)))

func favorite(world_name):
	Save.toggle_favorite(world_name)
	fill_worlds.call_deferred()

func change_account():
	if online():
		Net.front.log_out()
	else:
		Net.front.offline = false

# Signing in or out changes what the screen shows
func _process(_delta):
	if online() != was_online:
		was_online = online()
		show_tab("Active" if was_online else "Recent")
	if online() and Net.status.begins_with("Loading"):
		message.text = Net.status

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
