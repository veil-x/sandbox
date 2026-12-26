extends CanvasLayer
# Menu, hotbar, inventory, gem counter, tree card and the fishing screens

const Items = preload("res://items.gd")
const UI = preload("res://ui_style.gd")
const Skills = preload("res://skills.gd")
const Blocks = preload("res://block_db.gd")
const Staff = preload("res://staff.gd")
const SettingsPanel = preload("res://settings_panel.gd")

const SLOT = 48
const GAP = 4
const TAB_H = 24                 # pull tab above the hotbar
const BAR_H = 62                 # hotbar height
const INV_H = 232                # inventory height
const WIDTH = 440
const COLUMNS = 8
const HOLD_TIME = 0.5            # seconds to hold before "Lock" appears
const DRAG_START = 8             # pixels before a press counts as a drag
const BAR_WIDTH = 5 * SLOT + 4 * GAP + 20

var world                        # filled in by world.gd
var staff                        # STAFF button and commands
var hotbar = ["punch", "wrench", "", "", ""]
var locked = [false, false, false, false, false]
var selected = 0
var next_replace = 2

var root: Control
var drawer: Control
var tab_label: Label
var bar_slots = []
var inventory_grid: GridContainer
var scroll: ScrollContainer
var search: LineEdit
var recipe_search: LineEdit      # only while Recipes is open
var item_name: Label
var item_icon: TextureRect
var gem_label: Label
var lock_button: Button
var lock_slot = -1
var drop_button: Button
var drop_item_id = ""
var amount_box: LineEdit         # only while the Drop window is open

var menu_panel: PanelContainer
var window: Control              # shop, recipes or help
var catch_popup: Control
var card: PanelContainer
var card_parts = {}
var hint_label: Label
var toast_label: Label
var toast_timer = 0.0
var fps_label: Label
var textures = {}

var lift = 0.0                   # 0 = closed, INV_H = fully open
var target_lift = 0.0
var press_slot = null            # what is being held down
var press_at = Vector2.ZERO
var press_lift = 0.0
var press_time = 0.0
var dragging = false
var moved_away = false
var held_long = false

func _ready():
	root = Control.new()
	root.theme = UI.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	make_card()
	make_gem_counter()
	make_fishing_screens()
	make_drawer()
	make_menu()
	staff = Staff.new()
	staff.world = world
	root.add_child(staff)

	lock_button = make_button("Lock", toggle_lock)
	lock_button.visible = false
	root.add_child(lock_button)
	drop_button = make_button("Drop", func(): open_drop(drop_item_id))
	drop_button.visible = false
	root.add_child(drop_button)

	toast_label = make_label("", 16)
	anchor(toast_label, 0.5, 0.0, Rect2(-250, 120, 500, 24))
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(toast_label)

	fps_label = make_label("", 12)
	anchor(fps_label, 0.0, 0.0, Rect2(100, 34, 80, 18))
	root.add_child(fps_label)

	if Save.hotbar.size() == 5:     # bring back the saved hotbar
		hotbar = Save.hotbar.duplicate()
		locked = Save.locked.duplicate()
	refresh()

# ---------- small building helpers ----------

func sprite(id):
	if not textures.has(id):
		textures[id] = world.texture_for(id)
	return textures[id]

# Pins a control to a point of the screen (0 to 1) with a position and size from there
func anchor(control, x, y, rect):
	control.anchor_left = x
	control.anchor_right = x
	control.anchor_top = y
	control.anchor_bottom = y
	control.offset_left = rect.position.x
	control.offset_top = rect.position.y
	control.offset_right = rect.end.x
	control.offset_bottom = rect.end.y

func make_label(text, size = 14):
	var label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	return label

func make_button(text, action):
	var button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 34)
	button.focus_mode = Control.FOCUS_NONE    # keeps Space for jumping
	if action:
		button.pressed.connect(action)
	else:
		button.disabled = true
	return button

func make_picture(at, size):
	var picture = TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.position = at
	picture.size = size
	picture.custom_minimum_size = size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture

# ---------- gems ----------

func make_gem_counter():
	var row = HBoxContainer.new()
	anchor(row, 0.0, 0.3, Rect2(14, 0, 200, 34))
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	var icon = make_picture(Vector2.ZERO, Vector2(32, 32))
	icon.texture = sprite("gem")
	row.add_child(icon)
	gem_label = make_label("0", 22)
	row.add_child(gem_label)

# ---------- menu ----------

func make_menu():
	var button = make_button("≡  MENU", toggle_menu)
	button.add_theme_stylebox_override("normal", UI.box(UI.DARK))
	anchor(button, 1.0, 0.0, Rect2(-126, 8, 118, 38))
	root.add_child(button)

	menu_panel = PanelContainer.new()
	anchor(menu_panel, 1.0, 0.0, Rect2(-288, 52, 280, 0))
	menu_panel.visible = false
	root.add_child(menu_panel)
	var list = VBoxContainer.new()
	menu_panel.add_child(list)
	list.add_child(make_label("CURRENT WORLD", 10))
	list.add_child(make_label(Save.world_name.to_upper(), 18))
	var grid = GridContainer.new()
	grid.columns = 2
	list.add_child(grid)
	for entry in [["Respawn", respawn], ["Player Info", null], ["Shop", open_shop],
			["Recipes", open_recipes], ["Skills", open_skills], ["Help", open_help], ["Settings", open_settings], ["Friends", func(): Net.social.open_friends()], ["Leave World", world.leave_world]]:
		var item = make_button(entry[0], entry[1])
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(item)

func toggle_menu():
	close_popup()
	if window:
		close_window()
		return
	menu_panel.visible = not menu_panel.visible

func menu_open():
	return menu_panel.visible

func close_menu():
	menu_panel.visible = false

func respawn():
	close_menu()
	var player = world.get_node("Player")
	if not player.is_dead:
		player.die()

# A window in the middle of the screen that blocks the world behind it
func make_window(title, closable = true):
	var shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(320, 0)
	center.add_child(panel)
	var list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	panel.add_child(list)
	var heading = HBoxContainer.new()
	list.add_child(heading)
	var label = make_label(title, 20)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(label)
	if closable:
		heading.add_child(make_button("X", close_window))
	return [shade, list]

func open_window(title):
	close_menu()
	close_window()
	var parts = make_window(title)
	window = parts[0]
	return parts[1]

func close_window():
	if window:
		window.queue_free()
		window = null

func open_shop():
	var list = open_window("Shop")
	list.add_child(make_label("You have %d gems, %d Diamond Cubes"
		% [world.gems, world.inventory.get("diamond_block", 0)]))
	var view = ScrollContainer.new()
	view.custom_minimum_size = Vector2(380, 210)
	view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(view)
	var rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(rows)
	for entry in Items.SHOP:
		var amount = "%dx " % entry.count if entry.count > 1 else ""
		var button = make_button("%s%s: %s" % [amount, Items.title(entry.item), Items.price_text(entry)],
			buy.bind(entry))
		button.icon = sprite(entry.item)
		button.expand_icon = true
		button.custom_minimum_size.y = 44
		button.disabled = not Save.can_afford(entry)
		rows.add_child(button)

func buy(entry):
	var problem = Save.buy(entry)
	if problem != "":
		toast(problem)
	refresh()
	open_shop.call_deferred()     # redraw with the new amounts

func open_settings():
	var list = open_window("Settings")
	list.add_child(SettingsPanel.new())

func open_recipes():
	var list = open_window("Recipes")
	recipe_search = LineEdit.new()
	recipe_search.placeholder_text = "Search..."
	list.add_child(recipe_search)
	var view = ScrollContainer.new()
	view.custom_minimum_size = Vector2(460, 200)
	view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(view)
	var rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(rows)
	for pair in Blocks.recipes():
		var parts = pair.split("+")
		rows.add_child(make_label("%s + %s  =  %s" % [Items.title(parts[0]),
			Items.title(parts[1]), Items.title(Blocks.recipes()[pair])], 13))
	recipe_search.text_changed.connect(func(text):
		for row in rows.get_children():
			row.visible = text == "" or row.text.to_lower().contains(text.to_lower()))

func open_help():
	var list = open_window("Help")
	for line in ["Move and jump as usual. 1-5 picks a hotbar slot.", "E opens the inventory. +/- or wheel zooms.",
			"Tap a rod or wings in the inventory to equip.", "Fishing: select bait and tap water. On a bite,",
			"keep the hook on the fish. Dodge bottles.", "To stop fishing, punch while waiting for a bite.",
			"Punch a ready tackle box to collect its bait.",
			"Hold an item to drop it.",
			"Break and harvest for farming XP to buy skills."]:
		list.add_child(make_label(line))

# ---------- levels and skills ----------

func open_skills(track = "farming", scrolled = 0):
	var list = open_window("Skills")
	var character = Skills.level_info("character")
	list.add_child(make_label("Character level %d  %s" % [character.level, xp_text(character)]))
	var tabs = HBoxContainer.new()
	list.add_child(tabs)
	for choice in ["farming", "fishing"]:
		var tab = make_button(choice.capitalize(), open_skills.bind(choice))
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if choice == track:
			tab.add_theme_stylebox_override("normal", UI.box(UI.BLUE, UI.YELLOW))
		tabs.add_child(tab)
	var info = Skills.level_info(track)
	var header = "Level %d  %s" % [info.level, xp_text(info)]
	if track == "farming":
		header += "   XP to spend: %d" % Skills.spendable_xp()
	else:
		header += "   Points: %d" % Skills.fishing_points()
	list.add_child(make_label(header))
	var view = ScrollContainer.new()
	view.custom_minimum_size = Vector2(380, 170)
	view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(view)
	var rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(rows)
	var skills = Skills.fishing_list()
	if track == "farming":
		skills = Skills.FARMING.keys().map(func(id): return Skills.FARMING[id].merged({"id": id}))
	for skill in skills:
		var row = HBoxContainer.new()
		rows.add_child(row)
		var rank = Skills.rank(skill.id)
		var cost = Skills.xp_cost(skill.id)
		var price = "\nNext level: %d XP" % cost if cost > 0 else ""
		var label = make_label("%s  %d/%d\n%s%s" % [skill.name, rank, skill.max, skill.text, price], 13)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var text = "Max" if rank >= skill.max else ("Learn" if Skills.is_open(skill.id) else "Locked")
		var button = make_button(text, learn.bind(track, skill, view))
		button.custom_minimum_size.x = 70
		button.disabled = text != "Learn" or not Skills.can_afford(skill.id)
		row.add_child(button)
	view.set_deferred("scroll_vertical", scrolled)

func learn(track, skill, view):
	if Skills.buy(skill.id, skill.max):
		refresh()
		open_skills.call_deferred(track, view.scroll_vertical)

func xp_text(info):
	return "(max)" if info.need == 0 else "(%d/%d XP)" % [info.xp, info.need]

# ---------- hotbar and inventory ----------

func make_drawer():
	drawer = Control.new()
	drawer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(drawer)

	var tab = make_box(Vector2((WIDTH - 110) / 2.0, 0), Vector2(110, TAB_H + 6), {"type": "bar", "index": -1})
	tab_label = make_label("▲", 14)
	tab_label.position = Vector2(48, 3)
	tab.add_child(tab_label)
	var bar = make_box(Vector2((WIDTH - BAR_WIDTH) / 2.0, TAB_H), Vector2(BAR_WIDTH, BAR_H), {"type": "bar", "index": -1})
	for i in 5:
		var slot = make_slot({"type": "bar", "index": i})
		slot.position = Vector2(10 + i * (SLOT + GAP), 7)
		bar.add_child(slot)
		bar_slots.append(slot)

	var panel = make_box(Vector2(0, TAB_H + BAR_H), Vector2(WIDTH, INV_H), {"type": "none", "index": -1})
	var title = make_label("INVENTORY", 15)
	title.position = Vector2(14, 10)
	panel.add_child(title)
	search = LineEdit.new()
	search.placeholder_text = "Search..."
	search.position = Vector2(130, 6)
	search.size = Vector2(WIDTH - 142, 30)
	search.text_changed.connect(func(_text): fill_inventory())
	search.text_submitted.connect(func(_text): search.release_focus())
	panel.add_child(search)
	scroll = ScrollContainer.new()
	scroll.position = Vector2(14, 42)
	scroll.size = Vector2(WIDTH - 20, INV_H - 80)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	inventory_grid = GridContainer.new()
	inventory_grid.columns = COLUMNS
	inventory_grid.add_theme_constant_override("h_separation", GAP)
	inventory_grid.add_theme_constant_override("v_separation", GAP)
	scroll.add_child(inventory_grid)
	item_icon = make_picture(Vector2(14, INV_H - 34), Vector2(26, 26))
	panel.add_child(item_icon)
	item_name = make_label("", 14)
	item_name.position = Vector2(48, INV_H - 32)
	panel.add_child(item_name)

func make_box(at, box_size, info):
	var box = Panel.new()
	box.position = at
	box.size = box_size
	box.gui_input.connect(on_press.bind(info))
	drawer.add_child(box)
	return box

func make_slot(info):
	var slot = Panel.new()
	slot.size = Vector2(SLOT, SLOT)
	slot.custom_minimum_size = slot.size
	if info.type == "inventory":
		slot.mouse_filter = Control.MOUSE_FILTER_PASS    # lets you swipe to scroll
	slot.gui_input.connect(on_press.bind(info))
	var parts = {"icon": make_picture(Vector2(8, 8), Vector2(32, 32)),
		"mini": make_picture(Vector2(3, 27), Vector2(18, 18)),
		"lock": make_picture(Vector2(33, 3), Vector2(12, 14)),
		"check": make_label("✔", 15), "count": make_label("", 12)}
	parts.check.position = Vector2(32, -2)
	parts.check.add_theme_color_override("font_color", UI.GREEN)
	parts.count.position = Vector2(2, 30)
	parts.count.size = Vector2(43, 16)
	parts.count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for key in parts:
		parts[key].name = key
		slot.add_child(parts[key])
	return slot

func show_item(slot, item, is_selected, is_locked):
	var icon = slot.get_node("icon")
	var mini = slot.get_node("mini")
	var count = slot.get_node("count")
	icon.texture = null
	mini.texture = null
	count.text = ""
	icon.modulate = Color.WHITE
	if item == "punch" or item == "wrench":
		icon.texture = sprite("icon_" + item)
	elif item != "":
		if item.ends_with("_seed"):
			icon.texture = sprite("seed")
			mini.texture = sprite(item.trim_suffix("_seed"))
		else:
			icon.texture = sprite(item)
		var amount = world.inventory.get(item, 0)
		count.text = str(amount)
		if amount == 0:
			icon.modulate = Color(1, 1, 1, 0.3)
	slot.get_node("lock").texture = sprite("icon_lock") if is_locked else null
	slot.get_node("check").visible = item != "" and Save.equipped.values().has(item)
	slot.add_theme_stylebox_override("panel", UI.box(UI.SLOT, UI.YELLOW if is_selected else UI.BORDER, 8))

func refresh():
	# items that ran out leave the hotbar, unless locked
	for i in range(2, 5):
		if hotbar[i] != "" and not locked[i] and world.inventory.get(hotbar[i], 0) == 0:
			hotbar[i] = ""
			if selected == i:
				selected = 0
	Save.set_hotbar(hotbar, locked)
	for i in 5:
		show_item(bar_slots[i], hotbar[i], i == selected, locked[i])
	fill_inventory()
	gem_label.text = str(world.gems)
	show_name(hotbar[selected])

func show_name(item):
	item_name.text = "" if item == "" else Items.title(item)
	item_icon.texture = null
	if item.ends_with("_seed"):
		item_icon.texture = sprite("seed")
	elif item != "":
		item_icon.texture = sprite("icon_" + item if item in ["punch", "wrench"] else item)

func owned_items():
	var wanted = search.text.strip_edges().to_lower()
	return world.inventory.keys().filter(func(item):
		return world.inventory[item] > 0 and (wanted == "" or Items.title(item).to_lower().contains(wanted)))

# Updates the inventory slots, adding more rows when you own more things
func fill_inventory():
	var owned = owned_items()
	var needed = max(ceili(owned.size() / float(COLUMNS)) * COLUMNS, COLUMNS * 3)
	while inventory_grid.get_child_count() < needed:
		var index = inventory_grid.get_child_count()
		inventory_grid.add_child(make_slot({"type": "inventory", "index": index}))
	for i in inventory_grid.get_child_count():
		var slot = inventory_grid.get_child(i)
		var item = owned[i] if i < owned.size() else ""
		slot.visible = i < needed
		slot.set_meta("item", item)
		show_item(slot, item, item != "" and item == hotbar[selected], false)

func selected_item():
	return hotbar[selected]

func put_on_hotbar(item):
	var slot = hotbar.find(item)
	if slot == -1:
		slot = hotbar.find("", 2)          # first empty slot
	if slot == -1:
		for tries in 3:                    # otherwise take turns
			var candidate = next_replace
			next_replace = 2 + (next_replace - 1) % 3
			if not locked[candidate]:
				slot = candidate
				break
	if slot == -1:
		return                             # all three are locked
	hotbar[slot] = item
	selected = slot
	refresh()

func toggle_lock():
	locked[lock_slot] = not locked[lock_slot]
	close_popup()
	refresh()

func close_popup():
	lock_button.visible = false
	drop_button.visible = false
	search.release_focus()
	if staff:
		staff.box.release_focus()

func typing():
	return search.has_focus() or (is_instance_valid(recipe_search) and recipe_search.has_focus()) \
		or (is_instance_valid(amount_box) and amount_box.has_focus()) \
		or (staff != null and staff.typing()) or Net.chat.typing() or Net.social.typing()

# ---------- dropping items ----------

# Holding a hotbar or inventory slot shows Lock and/or Drop above it
func show_hold_buttons(info):
	var i = info.index
	var slot
	var item = ""
	if info.type == "bar" and i >= 2:
		slot = bar_slots[i]
		item = hotbar[i]
	elif info.type == "inventory":
		slot = inventory_grid.get_child(i)
		item = slot.get_meta("item", "")
	if item == "":
		return
	held_long = true
	var at = slot.global_position + Vector2(-10, -40)
	if info.type == "bar":
		lock_slot = i
		lock_button.text = "Unlock" if locked[i] else "Lock"
		lock_button.position = at
		lock_button.visible = true
		at.y -= 38
	if world.inventory.get(item, 0) > 0:
		drop_item_id = item
		drop_button.position = at
		drop_button.visible = true

# Asks how many to drop
func open_drop(item):
	close_popup()
	var owned = world.inventory.get(item, 0)
	if owned <= 0:
		return
	if world.fishing.busy():
		toast("Punch to stop fishing first")
		return
	var list = open_window("Drop " + Items.title(item))
	list.add_child(make_label("How many? You have %d" % owned))
	var row = HBoxContainer.new()
	list.add_child(row)
	var box = LineEdit.new()
	amount_box = box
	box.text = "1"
	box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var change = func(step): box.text = str(clampi(int(box.text) + step, 1, owned))
	row.add_child(make_button("-10", change.bind(-10)))
	row.add_child(make_button("-1", change.bind(-1)))
	row.add_child(box)
	row.add_child(make_button("+1", change.bind(1)))
	row.add_child(make_button("+10", change.bind(10)))
	row.add_child(make_button("All", change.bind(owned)))
	var confirm = func():
		var amount = min(int(box.text), owned)
		if amount <= 0:
			toast("Enter a number")
			return
		close_window()
		world.drop_item(item, amount)
	box.text_submitted.connect(func(_text): confirm.call())
	list.add_child(make_button("Drop", confirm))

# ---------- taps, holds and drags ----------

func on_press(event, info):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if press_slot != null and press_slot.type == "inventory":
				return                # the slot already took this press
			close_popup()
			press_slot = info
			press_at = event.global_position
			press_lift = lift
			press_time = 0.0
			dragging = false
			moved_away = false
			held_long = false
		else:
			release()
	elif event is InputEventMouseMotion and press_slot != null:
		var moved = press_at.y - event.global_position.y
		if press_at.distance_to(event.global_position) > DRAG_START:
			moved_away = true
		if abs(moved) > DRAG_START and press_slot.type == "bar" and not held_long:
			dragging = true
		if dragging:
			lift = clamp(press_lift + moved, 0.0, INV_H)   # never below the bottom
			target_lift = lift

func release():
	if press_slot == null:
		return
	var info = press_slot
	press_slot = null
	if dragging:
		target_lift = INV_H if lift > INV_H / 2.0 else 0.0
	elif not held_long and not moved_away:
		tap(info)

func tap(info):
	if info.type == "bar" and info.index >= 0:
		if info.index < 2 or hotbar[info.index] != "":
			selected = info.index
			refresh()
	elif info.type == "inventory":
		var item = inventory_grid.get_child(info.index).get_meta("item", "")
		if item == "":
			return
		if Items.WEARABLE.get(item, "") == "hand" and world.fishing.busy():
			toast("Punch to stop fishing first")
		elif Items.WEARABLE.has(item):    # wear it or take it off
			Save.toggle_equip(Items.WEARABLE[item], item)
			refresh()
		elif Items.is_fish(item) or Items.MATERIALS.has(item):
			pass                          # fish and materials are just stored for now
		else:
			put_on_hotbar(item)
		show_name(item)
	elif info.type == "bar":              # tapped the tab or the bar itself
		toggle_inventory()

func toggle_inventory():
	target_lift = 0.0 if target_lift > 0 else float(INV_H)
	search.release_focus()

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_5:
			tap({"type": "bar", "index": event.keycode - KEY_1})
		elif event.keycode == KEY_ESCAPE:
			toggle_menu()
		elif event.keycode == KEY_E:
			toggle_inventory()

# ---------- tree and tackle box card ----------

func make_card():
	card = PanelContainer.new()
	card.custom_minimum_size = Vector2(250, 0)
	card.visible = false
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(card)
	var list = VBoxContainer.new()
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(list)
	var top = HBoxContainer.new()
	var bottom = HBoxContainer.new()
	for row in [top, bottom]:
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
	var icon = Control.new()
	icon.custom_minimum_size = Vector2(34, 34)
	card_parts.icon = make_picture(Vector2.ZERO, Vector2(34, 34))
	card_parts.mini = make_picture(Vector2(17, 17), Vector2(18, 18))
	icon.add_child(card_parts.icon)
	icon.add_child(card_parts.mini)
	card_parts.title = make_label("", 16)
	top.add_child(icon)
	top.add_child(card_parts.title)
	list.add_child(top)
	card_parts.bar = ProgressBar.new()
	card_parts.bar.show_percentage = false
	card_parts.bar.max_value = 1.0
	card_parts.bar.step = 0.001
	card_parts.bar.custom_minimum_size = Vector2(0, 7)
	list.add_child(card_parts.bar)
	card_parts.status = make_label("", 12)
	card_parts.status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_parts.reward = make_picture(Vector2.ZERO, Vector2(18, 18))
	card_parts.amount = make_label("", 13)
	bottom.add_child(card_parts.status)
	bottom.add_child(card_parts.reward)
	bottom.add_child(card_parts.amount)
	list.add_child(bottom)

# Where a point in the world appears on the screen
func on_screen(point):
	return world.get_viewport().get_canvas_transform() * point

func show_card(cell, info):
	if info.icon.ends_with("_seed"):
		card_parts.icon.texture = sprite("seed")
		card_parts.mini.texture = sprite(info.icon.trim_suffix("_seed"))
	else:
		card_parts.icon.texture = sprite(info.icon)
		card_parts.mini.texture = null
	card_parts.title.text = info.title
	card_parts.status.text = info.status
	card_parts.bar.value = info.growth
	card_parts.reward.texture = sprite(info.reward)
	card_parts.amount.text = info.amount
	card.visible = true
	card.reset_size()
	var top = on_screen(Vector2(world.ground.map_to_local(cell).x, world.get_node("Player").position.y - 36))
	var screen = get_viewport().get_visible_rect().size
	card.position = Vector2(clamp(top.x - card.size.x / 2.0, 4, screen.x - card.size.x - 4),
		max(top.y - card.size.y - 8, 4))

func hide_card():
	card.visible = false

# ---------- fishing ----------

func make_fishing_screens():
	hint_label = make_label("Waiting for a bite... (punch to cancel)", 14)
	anchor(hint_label, 0.5, 0.0, Rect2(-170, 60, 340, 24))
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.visible = false
	root.add_child(hint_label)

func show_catch(catch):
	close_menu()
	close_window()
	var material = catch.get("material", false)
	var parts = make_window("You found a material!" if material else "You caught a fish!", false)
	catch_popup = parts[0]
	var list = parts[1]
	var picture = make_picture(Vector2.ZERO, Vector2(56, 56))
	picture.texture = sprite(catch.species)
	list.add_child(picture)
	var lines = [Items.title(catch.species), "Added to your inventory"]
	var buttons = [["OK", false]]
	if not material:
		lines = [Items.title(catch.species), "%s, %.1f kg" % [catch.size.capitalize(), catch.weight],
			"Value: %d gems" % catch.value]
		if catch.bonus > 0:
			lines.append("Includes +%d%% for skilful play" % roundi(catch.bonus * 100))
		buttons = [["Sell +%d" % catch.value, true], ["Keep" if catch.stored else "Release", false]]
	if not catch.stored:
		lines[-1 if material else 0] += " (bag full)"
	lines.append("+%d XP" % catch.xp)
	if catch.get("bonus_gems", 0) > 0:
		lines.append("+%d bonus gems" % catch.bonus_gems)
	list.add_theme_constant_override("separation", 2)
	for line in lines:
		var label = make_label(line, 13)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(label)
	var row = HBoxContainer.new()
	list.add_child(row)
	for entry in buttons:
		var button = make_button(entry[0], close_catch.bind(entry[1]))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)

func close_catch(sell):
	if sell:
		world.fishing.sell()
	else:
		world.fishing.keep()
	catch_popup.queue_free()
	catch_popup = null

func update_fishing():
	hint_label.visible = world.fishing.state == "wait"

# ---------- every frame ----------

# A short message near the top of the screen
func toast(text):
	toast_label.text = text
	toast_timer = 2.5

func _process(delta):
	toast_timer -= delta
	toast_label.visible = toast_timer > 0.0
	fps_label.visible = Save.setting("show_fps")
	if fps_label.visible:
		fps_label.text = "FPS %d" % Engine.get_frames_per_second()
	update_fishing()
	if press_slot != null and not dragging and not held_long and not moved_away:
		press_time += delta
		if press_time >= HOLD_TIME:
			show_hold_buttons(press_slot)
	# a release outside the slot (after scrolling) must not leave it stuck
	if press_slot != null and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		release()
	var screen = get_viewport().get_visible_rect().size
	if not dragging:
		lift = move_toward(lift, target_lift, 1200 * delta)
	drawer.position = Vector2((screen.x - WIDTH) / 2.0, screen.y - TAB_H - BAR_H - lift)
	tab_label.text = "▼" if target_lift > 0 else "▲"
