@tool
extends EditorScript
# Run once: open this file, then File > Run (Ctrl+Shift+X).
# Changes all or nothing, and keeps the old files as .bak7

var edits = []   # [file, start, new, end]  end: "" = only "start", "EOF" = to the end of the file

func replace(file, find, new):
	edits.append([file, find, new, ""])

# Replaces from "start" up to (not including) "end"
func cut(file, start, end, new):
	edits.append([file, start, new, end])

func list_edits():
	edits.clear()
	replace("net.gd", "const PROTOCOL = 9", "const PROTOCOL = 10")

	# ---------- gems can't be traded ----------
	replace("trade.gd", "func offer(id, trade, item, amount):\n",
		"func offer(id, trade, item, amount):\n\tif item == \"gem\":\n\t\treturn\n")
	replace("trade.gd", "var owned = [\"gem\"] if Save.gems > 0 else []", "var owned = []")

	# ---------- window look ----------
	cut("ui_style.gd", "static func theme():", "EOF", r"""# A button with a thick bottom edge
static func raised(fill):
	var s = box(fill, fill.darkened(0.45), 9, 2)
	s.border_width_bottom = 5
	s.content_margin_top = 4
	return s

# A window with a title bar, centred in "parent". Returns the list to fill
static func frame(parent, title, on_close: Callable):
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel = PanelContainer.new()
	panel.custom_minimum_size.x = 350
	var edge = box(DARK, Color("58b7ff"), 14, 3)
	edge.set_content_margin_all(3)
	edge.shadow_color = Color(0, 0, 0, 0.45)
	edge.shadow_size = 8
	edge.shadow_offset = Vector2(0, 4)
	panel.add_theme_stylebox_override("panel", edge)
	center.add_child(panel)
	var outer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	panel.add_child(outer)
	var bar = PanelContainer.new()
	var top = box(BLUE, YELLOW, 10, 0)
	top.border_width_bottom = 3
	top.corner_radius_bottom_left = 0
	top.corner_radius_bottom_right = 0
	top.content_margin_top = 3
	top.content_margin_bottom = 3
	bar.add_theme_stylebox_override("panel", top)
	outer.add_child(bar)
	var row = HBoxContainer.new()
	bar.add_child(row)
	var label = Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 18)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if on_close.is_valid():
		var x = Button.new()
		x.text = "X"
		x.focus_mode = Control.FOCUS_NONE
		x.custom_minimum_size = Vector2(32, 30)
		for state in ["normal", "hover", "pressed"]:
			x.add_theme_stylebox_override(state, raised(Color("d9434f")))
		x.pressed.connect(on_close)
		row.add_child(x)
	var body = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 8)
	outer.add_child(body)
	var list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	body.add_child(list)
	return list

static func theme():
	var t = Theme.new()
	t.default_font_size = 14
	for type in ["Label", "Button", "LineEdit"]:
		t.set_constant("outline_size", type, 4)
		t.set_color("font_outline_color", type, BORDER)
		t.set_color("font_color", type, Color.WHITE)
	t.set_stylebox("normal", "Button", raised(BLUE))
	t.set_stylebox("hover", "Button", raised(BLUE.lightened(0.12)))
	t.set_stylebox("pressed", "Button", raised(BLUE.darkened(0.2)))
	t.set_stylebox("disabled", "Button", raised(Color("4a6078")))
	var panel = box(DARK, Color("3f7fc0"), 12, 2)
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 5
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("normal", "LineEdit", box(BORDER, SLOT, 8, 2))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), YELLOW, 8, 2))
	t.set_stylebox("background", "ProgressBar", box(BORDER, BORDER, 4, 1))
	t.set_stylebox("fill", "ProgressBar", box(GREEN, BORDER, 4, 1))
	return t
""")
	cut("hud.gd", "func make_window(title, closable = true):", "func open_window(title):", r"""func make_window(title, closable = true):
	var shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	return [shade, UI.frame(shade, title, close_window if closable else Callable())]

""")
	cut("social.gd", "func window(title):", "func show_message(title, text):", r"""func window(title):
	close()
	if Net.in_world():
		Save.world.hud.close_menu()
		Save.world.hud.close_window()
	shade = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var view = ScrollContainer.new()
	view.custom_minimum_size = Vector2(360, 230)
	view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UI.frame(shade, title, close).add_child(view)
	var list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(list)
	return list

""")
	cut("main_menu.gd", "func open_window(title):", "func close_window():", r"""func open_window(title):
	close_window()
	overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.55)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	return UI.frame(overlay, title, close_window)

""")

	# ---------- main screen: no chat or friends buttons ----------
	replace("social.gd", "friends_button.visible = connected and not world", "friends_button.visible = false")
	replace("main_menu.gd", "page.offset_right = -134", "page.offset_right = -8")
	replace("chat.gd", "root.visible = connected and not covered\n\tif covered and strip.visible:",
		"root.visible = connected and not covered and Net.in_world()\n\tif not root.visible and strip.visible:")

	# ---------- chat: movable drawer, one input row, broadcast button ----------
	replace("chat.gd", "var global_mode = false\n",
		"var shift = 0.0             # sideways position of the drawer\nvar open_at = float(PANEL_H) # where the drawer was left\nvar press_shift = 0.0\nvar input_row: HBoxContainer\nvar drawer_list: VBoxContainer\nvar send_global: Button\nvar close_button: Button\n")
	replace("chat.gd", "func send(text):", "func send(text, everyone = false):")
	replace("chat.gd", "var kind = \"global\" if global_mode else \"world\"", "var kind = \"global\" if everyone else \"world\"")
	cut("chat.gd", "\tvar bottom = HBoxContainer.new()\n", "\ttab = Panel.new()", r"""	drawer_list = list
	ping_label = Label.new()
	ping_label.add_theme_font_size_override("font_size", 11)
	ping_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	list.add_child(ping_label)

""")
	cut("chat.gd", "\tvar row = HBoxContainer.new()\n\tstrip.add_child(row)", "\tbanner = Label.new()", r"""	input_row = HBoxContainer.new()
	strip.add_child(input_row)
	box = LineEdit.new()
	box.max_length = MAX_LENGTH + 24
	box.placeholder_text = "Say something...  /w name"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.text_submitted.connect(submit)
	box.text_changed.connect(func(_text): reset_broadcast())
	box.gui_input.connect(func(event):
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			close_strip()
			box.accept_event())
	input_row.add_child(box)
	input_row.add_child(make_button("Send", func(): submit(box.text)))
	send_global = make_button("", broadcast)
	send_global.visible = false
	input_row.add_child(send_global)
	close_button = make_button("X", close_strip)
	input_row.add_child(close_button)

""")
	replace("chat.gd", "\tupdate_mode()\n\tplace_drawer()", "\treset_broadcast()\n\tplace_drawer()")
	cut("chat.gd", "func update_mode():", "func add_line(kind, bbcode):", r"""func open_strip():
	strip.visible = target_lift <= 0     # an open drawer has its own input
	box.grab_focus()

func close_strip():
	box.clear()
	box.release_focus()
	strip.visible = false
	reset_broadcast()

func submit(text):
	send(text)
	close_strip()

# Two taps, so gems are never spent by accident
func broadcast():
	if box.text.strip_edges() == "":
		box.placeholder_text = "Type your broadcast first"
	elif send_global.text != "Confirm?":
		send_global.text = "Confirm?"
	else:
		send(box.text, true)
		close_strip()

func reset_broadcast():
	send_global.text = "Broadcast %d" % BROADCAST_COST
	box.placeholder_text = "Say something...  /w name"

# Moves the input row into the drawer while it is open, and back to the strip
func dock():
	var docked = target_lift > 0
	var home = drawer_list if docked else strip
	if input_row.get_parent() != home:
		input_row.reparent(home)
		if docked and DisplayServer.is_touchscreen_available():
			drawer_list.move_child(input_row, 0)     # stays above the keyboard
	send_global.visible = docked
	close_button.visible = not docked

""")
	cut("chat.gd", "func set_open(open):", "func typing():", r"""func set_open(open):
	target_lift = open_at if open else 0.0
	if open:
		strip.visible = false
		tab_label.modulate = Color.WHITE
		ping_timer = 0.0
		if Net.in_world():
			Save.world.hud.target_lift = 0.0     # close the inventory
		to_bottom()
	else:
		box.release_focus()
	dock()

# Drag the tab to move the drawer anywhere, tap it to open or close
func on_tab(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pressed = true
			dragging = false
			press_at = event.global_position
			press_lift = lift
			press_shift = shift
		elif pressed:
			release_tab()
	elif event is InputEventMouseMotion and pressed:
		var moved = event.global_position - press_at
		if moved.length() > DRAG_START:
			dragging = true
		if dragging:
			lift = clampf(press_lift + moved.y, 0.0, root.size.y - TAB_H)
			target_lift = lift
			shift = press_shift + moved.x

func release_tab():
	pressed = false
	if not dragging:
		set_open(target_lift <= 0.0)
	elif lift < 40.0:          # pushed back to the top: closed
		set_open(false)
	else:
		open_at = lift         # stays where you left it
		set_open(true)
	dragging = false

func place_drawer():
	var width = minf(440.0, root.size.x - 260.0) if root.size.x > 0 else 380.0
	var side = maxf(0.0, (root.size.x - width) / 2.0)
	shift = clampf(shift, -side, side)
	top_center(drawer, width)
	drawer.offset_left += shift
	drawer.offset_right += shift
	drawer.offset_top = lift - PANEL_H
	drawer.offset_bottom = lift
	drawer.visible = lift > 0.0
	top_center(tab, 110)
	tab.offset_left += shift
	tab.offset_right += shift
	tab.offset_top = lift - 4
	tab.offset_bottom = lift - 4 + TAB_H
	tab_label.text = "▲" if target_lift > 0 else "▼"

# Used by hud.gd and touch_controls.gd
func is_open():
	return target_lift > 0 or strip.visible

""")
	replace("chat.gd", "\t\ttarget_lift = 0.0\n\t\tclose_strip()\n", "\t\tset_open(false)\n\t\tclose_strip()\n")
	replace("chat.gd", "and event.pressed and strip.visible:\n\t\tclose_strip()",
		"and event.pressed:\n\t\tif strip.visible:\n\t\t\tclose_strip()\n\t\telse:\n\t\t\tbox.release_focus()")

	# ---------- ban notice: chat only, no reason or length ----------
	replace("social.gd", "Net.chat.tell(peer, \"announce\", \"\", \"%s was banned %s. Reason: %s\" % [target, length, ban.reason])",
		"Net.chat.tell(peer, \"system\", \"\", \"%s was banned for breaking the rules.\" % target)")

	# ---------- world ban: owner only and 1 hour; staff are free ----------
	replace("social.gd", "\tif same and (staff or local):\n\t\tlist.append_array([[\"pull\", \"Pull to me\"], [\"kick\", \"Kick to door\"], [\"worldban\", \"World ban\"]])\n",
		"\tif same and (staff or local):\n\t\tlist.append_array([[\"pull\", \"Pull to me\"], [\"kick\", \"Kick to door\"]])\n\t\tif staff or is_owner(who, here):\n\t\t\tlist.append([\"worldban\", \"World ban\"])\n")
	replace("social.gd", "\tif same and has_rights(who, here):\n\t\tlist.append_array([[\"pull\", \"Pull to me\"], [\"kick\", \"Kick to door\"], [\"worldban\", \"World ban\"]])\n",
		"\tif same and has_rights(who, here):\n\t\tlist.append_array([[\"pull\", \"Pull to me\"], [\"kick\", \"Kick to door\"]])\n\t\tif rank_of(who) >= MODERATOR or is_owner(who, here):\n\t\t\tlist.append([\"worldban\", \"World ban\"])\n")
	replace("social.gd", "var ban = read_ban(extra)\n\t\t\tif ban.is_empty():\n\t\t\t\ttell(id, \"A ban needs a length and a reason\")\n\t\t\t\treturn\n\t\t\tset_ban(\"worldbans\"",
		"var ban = read_ban(extra) if rank_of(who) >= MODERATOR else {\"seconds\": 3600, \"reason\": \"Banned by the world owner\"}\n\t\t\tif ban.is_empty():\n\t\t\t\ttell(id, \"A ban needs a length and a reason\")\n\t\t\t\treturn\n\t\t\tset_ban(\"worldbans\"")
	replace("social.gd", "var ban = read_ban(extra)\n\t\t\tif allowed and not ban.is_empty():",
		"var staff = rank_of(me) >= MODERATOR\n\t\t\tvar ban = read_ban(extra) if staff else {\"seconds\": 3600}\n\t\t\tif allowed and (staff or is_owner(me.to_lower(), here)) and not ban.is_empty():")
	replace("social.gd", "func ask_ban(action, target):\n", r"""func ask_ban(action, target):
	if action == "worldban" and my_rank < MODERATOR:     # owners: always 1 hour
		var confirm = window("World ban " + target)
		confirm.add_child(make_label("Ban %s from this world for 1 hour?" % target))
		confirm.add_child(make_button("Ban for 1 hour", func():
			send("worldban", target)
			close()))
		confirm.add_child(make_button("Cancel", close))
		return
""")

	# ---------- grass only on the surface ----------
	replace("world_gen.gd", "\tfor id in natural_blocks():\n",
		"\tfor id in natural_blocks():\n\t\tif id == \"grass\":     # only placed on surface dirt\n\t\t\tcontinue\n")
	replace("world.gd", "if block == \"dirt\" and (not is_empty", "if block == \"dirt\" and (cell.y > SURFACE or not is_empty")

	# ---------- solid World Lock ----------
	replace("blocks.json", "\"world_lock\": {\"name\": \"World Lock\", \"kind\": \"decor\"",
		"\"world_lock\": {\"name\": \"World Lock\", \"kind\": \"solid\"")
	replace("world_state.gd", "if layers.decoration.get(cell, \"\") == \"world_lock\":",
		"if \"world_lock\" in [layers.decoration.get(cell, \"\"), layers.ground.get(cell, \"\")]:")
	replace("world_state.gd", "\tlock = data.get(\"lock\", {})\n", r"""	lock = data.get("lock", {})
	if not lock.is_empty():     # older locks were walk-through: make them solid
		var at = Vector2i(int(lock.x), int(lock.y))
		if layers.decoration.get(at, "") == "world_lock" and not layers.ground.has(at):
			layers.decoration.erase(at)
			layers.ground[at] = "world_lock"
			dirty = true
""")

	# ---------- wrench marks and softer grid ----------
	replace("world.gd", "var grid: Node2D\n", "var grid: Node2D\nvar marks: Node2D      # wrench icons\n")
	replace("world.gd", "\tgrid.z_index = 5\n\tgrid.draw.connect(draw_grid)\n\tadd_child(grid)\n",
		"\tgrid.z_index = -1     # over the blocks, behind the players\n\tgrid.draw.connect(draw_grid)\n\tadd_child(grid)\n\tmarks = Node2D.new()\n\tmarks.z_index = 9\n\tmarks.draw.connect(draw_marks)\n\tadd_child(marks)\n")
	replace("world.gd", "\tgrid.queue_redraw()\n", "\tgrid.queue_redraw()\n\tmarks.queue_redraw()\n")
	cut("world.gd", "func draw_grid():", "# ---------- SPAWN DOOR ----------", r"""func draw_grid():
	var item = hud.selected_item()
	if not is_placeable(item) or $Player.is_dead:
		return
	var here = ground.local_to_map($Player.position)
	var mouse = ground.local_to_map(get_global_mouse_position())
	for dx in range(-REACH, REACH + 1):
		for dy in range(-REACH, REACH + 1):
			var cell = here + Vector2i(dx, dy)
			var allowed = can_place(item, cell)
			var color = Color(0.4, 1.0, 0.5, 0.16) if allowed else Color(1, 1, 1, 0.06)
			if cell == mouse:
				color = Color(0.4, 1.0, 0.5, 0.32) if allowed else Color(1.0, 0.3, 0.3, 0.28)
			grid.draw_rect(Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)).grow(-2), color)

# A small wrench on everything the Wrench works on
func draw_marks():
	if hud.selected_item() != "wrench" or $Player.is_dead:
		return
	var spots = []
	for cell in weather.machines:
		spots.append(ground.map_to_local(cell))
	for cell in ground.get_used_cells_by_id(BLOCKS.find("world_lock")):
		spots.append(ground.map_to_local(cell))
	for avatar in Net.avatars.values():
		if is_instance_valid(avatar) and avatar.visible:
			spots.append(avatar.position)
	var icon = hud.sprite("icon_wrench")
	for at in spots:
		marks.draw_circle(at + Vector2(9, -9), 8.0, Color(0, 0, 0, 0.55))
		marks.draw_texture_rect(icon, Rect2(at + Vector2(3, -15), Vector2(12, 12)), false)

""")

const LOG = "**2026-12-27**\n- Gems can't be traded. New window style. Chat and friends buttons removed from the main screen. Movable chat drawer with its own input and a broadcast button.\n- Account ban notice is chat only, without reason or length. World ban: owner only, 1 hour (staff unrestricted).\n- Grass only on surface dirt, solid World Lock, wrench marks, softer placement grid. Protocol 10.\n"

# Documentation lines: skipped quietly if the wording has changed
const DOCS = [["## Changelog\n", "## Changelog\n" + LOG],
	["8 kinds of items or gems.", "8 kinds of items. Gems can't be traded."],
	["can pull, kick to the door or world ban visitors.", "can pull or kick visitors to the door. Only the owner can world ban, for 1 hour. Staff are not limited."],
	["Account bans are announced to everyone.", "Account bans show a chat line to everyone, without reason or length."]]

func read(path):
	return FileAccess.get_file_as_string(path).replace("\r\n", "\n")

func _run():
	if read("res://net.gd").contains("const PROTOCOL = 10"):
		printerr("Already updated. Nothing was changed.")
		return
	list_edits()
	var texts = {}
	for edit in edits:
		var file = edit[0]
		if not texts.has(file):
			texts[file] = read("res://" + file)
		var text = texts[file]
		var end = edit[3]
		var from = text.find(edit[1])
		var to = from + edit[1].length()
		if end == "EOF":
			to = text.length()
		elif end != "":
			to = text.find(end, from)
		if text.count(edit[1]) != 1 or to < 0:
			printerr("%s is different from what was expected near: %s\nNothing was changed."
				% [file, edit[1].strip_edges().get_slice("\n", 0)])
			return
		texts[file] = text.substr(0, from) + edit[2] + text.substr(to)
	for file in texts:
		DirAccess.copy_absolute("res://" + file, "res://" + file + ".bak7")
		FileAccess.open("res://" + file, FileAccess.WRITE).store_string(texts[file])
	if FileAccess.file_exists("res://MDD.md"):
		var doc = read("res://MDD.md")
		for entry in DOCS:
			doc = doc.replace(entry[0], entry[1])
		FileAccess.open("res://MDD.md", FileAccess.WRITE).store_string(doc)
	print("Fixes applied. Choose 'Reload from disk' if Godot asks.")
