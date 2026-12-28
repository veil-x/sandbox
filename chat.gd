extends Node
# Chat, system messages, private messages, announcements and ping.
# A child of Net, so the same path exists on the game and the server.

const UI = preload("res://ui_style.gd")
const Titles = preload("res://titles.gd")

const BROADCAST_COST = 1000     # TEMPORARY: gems are still kept on the player's device
const BROADCAST_COOLDOWN = 10   # seconds
const MESSAGE_GAP_MSEC = 700    # anti-spam for normal messages
const MAX_LENGTH = 120
const MAX_LINES = 60
const BUBBLE_SECONDS = 4.0      # how long local chat stays above a head
const PANEL_H = 200             # drawer height
const TAB_H = 24                # pull tab under the drawer
const DRAG_START = 8
# the bar at the left of each message
const ACCENTS = {"world": "5ee06a", "global": "ffd23f", "pm_from": "e79bff", "pm_to": "e79bff",
	"system": "9fe3f5", "welcome": "5fd8ff", "entered": "8a9bb0", "left": "8a9bb0", "announce": "ff5c5c"}

# server
var last_message = {}       # peer id -> time
var last_broadcast = {}     # account name -> time (stays after reconnecting)
var where = {}              # peer id -> [name, world]
var welcomed = {}           # peer id -> world they were welcomed to
var recent = {}             # account -> last few messages, attached to reports
# game
var shift = 0.0             # sideways position of the drawer
var open_at = float(PANEL_H) # where the drawer was left
var press_shift = 0.0
var input_row: HBoxContainer
var drawer_list: VBoxContainer
var send_global: Button
var close_button: Button
var ping_timer = 0.0
var announce_timer = 0.0
var lift = 0.0              # 0 = closed, PANEL_H = fully open
var target_lift = 0.0
var pressed = false
var dragging = false
var press_at = 0.0
var press_lift = 0.0
var moved_label = false
var root: Control
var drawer: PanelContainer
var tab: Panel
var tab_label: Label
var open_button: Button
var strip: PanelContainer
var mode_button: Button
var ping_label: Label
var scroll: ScrollContainer
var lines: VBoxContainer
var box: LineEdit
var banner: Label

func _ready():
	make_ui()

# ---------- SERVER ----------

# The world a player is standing in ("" = main screen)
func world_of(id):
	return Net.players[id].world if Net.players.has(id) else ""

func peers_in(world_name):
	return Net.sessions.keys().filter(func(id): return world_of(id) == world_name)

func find_peer(account):
	for id in Net.sessions:
		if Net.social.shown_name(id).to_lower() == account.to_lower().trim_prefix("@") and not Net.social.is_hidden(id):
			return id
	return 0

# Announcers are listed in server.cfg:  admins="name1,name2"
func is_admin(account):
	var names = str(Net.config.get("admins", "")).to_lower().replace(" ", "").split(",", false)
	return names.has(account.to_lower())

static func clean(text):
	var result = ""
	for i in mini(text.length(), MAX_LENGTH):
		if text.unicode_at(i) >= 32:
			result += text[i]
	return result.strip_edges()

# kind, who it is about, the text, a world name, the speaker's connection and staff rank
func tell(id, kind, who = "", text = "", place = "", peer = 0, title = 0):
	deliver.rpc_id(id, kind, who, text, place, peer, title)

@rpc("any_peer", "call_remote", "reliable")
func say(kind: String, text: String, target: String):
	var id = multiplayer.get_remote_sender_id()
	if Net.mode != "server" or not Net.sessions.has(id):
		return
	var now = Time.get_ticks_msec()
	if now - last_message.get(id, -MESSAGE_GAP_MSEC) < MESSAGE_GAP_MSEC:
		tell(id, "system", "", "You are sending messages too fast")
		return
	last_message[id] = now
	var message = clean(text)
	if message == "":
		return
	var account = Net.sessions[id].name
	var sender = Net.social.shown_name(id)     # a disguise, when undercover
	var title = Net.social.shown_rank(id)
	var developer = Net.social.rank_of(account) >= Net.social.DEVELOPER
	var muted = Net.social.muted_for(account)
	if muted > 0 and kind != "announce":
		tell(id, "system", "", "You are muted for %d more minutes" % ceili(muted / 60.0))
		return
	var said = recent.get(account.to_lower(), [])
	said.append(message)
	recent[account.to_lower()] = said.slice(maxi(said.size() - 5, 0))
	match kind:
		"world":
			if world_of(id) == "":
				tell(id, "system", "", "Join a world to use world chat")
				return
			for other in peers_in(world_of(id)):
				tell(other, "world", sender, message, "", id, title)
		"global":
			var key = account.to_lower()
			var waited = now - last_broadcast.get(key, -BROADCAST_COOLDOWN * 1000)
			if waited < BROADCAST_COOLDOWN * 1000 and not developer:
				tell(id, "system", "", "Broadcast ready in %d s" % ceili(BROADCAST_COOLDOWN - waited / 1000.0))
				return
			if not developer and not Net.bags.charge(id, BROADCAST_COST):
				tell(id, "system", "", "A global broadcast costs %d gems" % BROADCAST_COST)
				return
			last_broadcast[key] = now
			for other in Net.sessions:
				tell(other, "global", sender, message, world_of(id), 0, title)
			print("GLOBAL %s: %s" % [account, message])
		"pm":
			var other = find_peer(target)
			if other == 0 or other == id:
				tell(id, "system", "", target + " is not online")
				return
			tell(other, "pm_from", sender, message, "", 0, title)
			tell(id, "pm_to", Net.social.shown_name(other), message, "", 0, Net.social.shown_rank(other))
		"announce":
			if not is_admin(account):
				tell(id, "system", "", "Only admins can make announcements")
				return
			for other in Net.sessions:
				tell(other, "announce", "", message)
			print("ANNOUNCE %s: %s" % [account, message])

# "entered" and "left" messages. Invisible staff send neither
func watch_worlds():
	for id in where.keys():
		if not Net.sessions.has(id) or world_of(id) != where[id][1] or Net.social.is_hidden(id):
			var old = where[id]
			where.erase(id)
			if not Net.sessions.has(id):
				last_message.erase(id)
			elif Net.social.is_hidden(id) and world_of(id) == old[1]:
				continue      # just turned invisible: say nothing
			for other in peers_in(old[1]):
				if other != id:
					tell(other, "left", old[0], "", "", 0, old[2])
	for id in Net.sessions:
		var world_name = world_of(id)
		if world_name == "" or (where.has(id) and not Net.social.is_hidden(id)):
			continue
		var unseen = Net.social.is_hidden(id)
		if unseen and where.has(id):
			continue
		var here = peers_in(world_name).filter(func(p): return p == id or not Net.social.is_hidden(p))
		if not welcomed.get(id, "") == world_name:
			welcomed[id] = world_name
			tell(id, "welcome", "", str(here.size() - 1), world_name)
		if unseen:
			continue
		where[id] = [Net.social.shown_name(id), world_name, Net.social.shown_rank(id)]
		for other in here:
			if other != id:
				tell(other, "entered", where[id][0], "", "", 0, where[id][2])
	for id in welcomed.keys():
		if not Net.sessions.has(id) or world_of(id) != welcomed[id]:
			welcomed.erase(id)

@rpc("any_peer", "call_remote", "unreliable")
func ping(sent: int):
	if Net.mode == "server":
		pong.rpc_id(multiplayer.get_remote_sender_id(), sent)

# ---------- GAME ----------

@rpc("authority", "call_remote", "unreliable")
func pong(sent: int):
	ping_label.text = "Ping %d ms" % (Time.get_ticks_msec() - sent)

@rpc("authority", "call_remote", "reliable")
func deliver(kind: String, who: String, text: String, place: String, peer: int, title: int):
	add_line(kind, format(kind, who, text, place, title))
	if kind == "announce":
		banner.text = "ANNOUNCEMENT\n" + text
		announce_timer = 8.0
	elif kind == "world":     # only local chat shows above heads
		show_bubble(peer, text)

# Player text must never be read as formatting
static func safe(text):
	return text.replace("[", "[lb]")

static func paint(color, text):
	return "[color=#%s]%s[/color]" % [color, text]

func format(kind, who, text, place, title = 0):
	var name_tag = safe(who)
	var staff_tag = paint(Titles.style(title).color, "[b]@%s[/b]" % name_tag) if title > 0 else ""
	var message = safe(text)
	var world_tag = "[lb]" + safe(place.to_upper()) + "]"
	match kind:
		"world":
			return (staff_tag if title > 0 else paint("7dff8a", name_tag)) + paint("8fa9c4", ": ") + message
		"global":
			var from = paint("ffa53d", "Global message from ") + (staff_tag if title > 0 else paint("ffffff", name_tag))
			if place != "":
				from += paint("ffa53d", " in ") + paint("5fd8ff", world_tag)
			return from + paint("ffa53d", ": ") + paint("ffd23f", message)
		"pm_from":
			return paint("e79bff", "From ") + (staff_tag if title > 0 else paint("e79bff", name_tag)) + paint("e79bff", ": ") + message
		"pm_to":
			return paint("b98ad6", "To ") + (staff_tag if title > 0 else paint("b98ad6", name_tag)) + paint("b98ad6", ": ") + message
		"welcome":
			var others = "other player is" if text == "1" else "other players are"
			return paint("ffd23f", "Welcome to ") + paint("5fd8ff", world_tag) + paint("ffd23f", "! ") \
				+ paint("5fd8ff", message) + paint("ffd23f", " %s here." % others)
		"entered", "left":
			return (staff_tag if title > 0 else paint("ffffff", name_tag)) + paint("9fb4c7", " %s the world." % kind)
		"announce":
			return paint("ff5c5c", "Announcement: ") + paint("ffd9d9", message)
	return paint("9fe3f5", message)

# ---------- BUBBLES ----------

func player_node(peer):
	if not Net.in_world():
		return null
	if peer == multiplayer.get_unique_id():
		return Save.world.get_node("Player")
	var avatar = Net.avatars.get(peer)
	return avatar if is_instance_valid(avatar) else null

func show_bubble(peer, text):
	var target = player_node(peer)
	if target == null:
		return
	var old = target.get_node_or_null("bubble")
	if old:
		target.remove_child(old)
		old.queue_free()
	var font = ThemeDB.fallback_font
	var width = minf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 24, 320.0)
	var height = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width - 20, 20).y + 12
	var bubble = Label.new()
	bubble.name = "bubble"
	bubble.text = text
	bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bubble.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bubble.add_theme_font_size_override("font_size", 20)
	bubble.add_theme_color_override("font_color", Color("14263d"))
	var style = UI.box(Color.WHITE, Color("14263d"), 12, 3)
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	bubble.add_theme_stylebox_override("normal", style)
	bubble.size = Vector2(width, height)
	bubble.scale = Vector2(0.5, 0.5)     # sharp text at 2x zoom
	bubble.position = Vector2(-width / 4.0, -38 - height / 2.0)     # above the name tag
	bubble.z_index = 11
	target.add_child(bubble)
	var tween = bubble.create_tween()
	tween.tween_interval(BUBBLE_SECONDS - 0.5)
	tween.tween_property(bubble, "modulate:a", 0.0, 0.5)
	tween.tween_callback(bubble.queue_free)

@rpc("authority", "call_remote", "reliable")
func paid():
	Save.add_gems(-mini(BROADCAST_COST, Save.gems))
	Save.save_now()
	if Net.in_world():
		Save.world.hud.refresh()

# What happens when you press Send. "/w name text" is private
func send(text, everyone = false):
	var message = clean(text)
	if message == "" or not Net.logged_in:
		return
	var kind = "global" if everyone else "world"
	var target = ""
	if message.begins_with("/w "):
		var parts = message.split(" ", false, 2)
		if parts.size() < 3:
			add_line("system", format("system", "", "Use: /w name message", ""))
			return
		kind = "pm"
		target = parts[1]
		message = parts[2]
	elif message.begins_with("/announce "):
		kind = "announce"
		message = message.substr(10)
	elif message.begins_with("/"):
		if not Net.social.command(message):
			add_line("system", format("system", "", "Commands: /w name, /who name, /friends. Staff: /mod /invis /disguise /mute /kick /ban /goto", ""))
		return
	if kind == "global" and Save.gems < BROADCAST_COST and Net.social.my_rank < Net.social.DEVELOPER:
		add_line("system", format("system", "", "A global broadcast costs %d gems" % BROADCAST_COST, ""))
		return
	say.rpc_id(1, kind, message, target)

# ---------- THE DRAWER AND THE INPUT STRIP ----------

func make_button(text, action):
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 30
	button.pressed.connect(action)
	return button

# Centres a control at the top of the screen
func top_center(control, width):
	control.anchor_left = 0.5
	control.anchor_right = 0.5
	control.offset_left = -width / 2.0
	control.offset_right = width / 2.0

func make_ui():
	var layer = CanvasLayer.new()
	layer.layer = 4
	add_child(layer)
	root = Control.new()
	root.theme = UI.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.visible = false
	layer.add_child(root)

	# right below the MENU button
	open_button = make_button("CHAT", open_strip)
	open_button.anchor_left = 1.0
	open_button.anchor_right = 1.0
	open_button.offset_left = -126
	open_button.offset_right = -8
	open_button.offset_top = 52
	open_button.offset_bottom = 88
	root.add_child(open_button)

	drawer = PanelContainer.new()
	var back = UI.box(Color(UI.DARK, 0.93), UI.BORDER, 10, 3)
	drawer.add_theme_stylebox_override("panel", back)
	drawer.custom_minimum_size.y = PANEL_H
	root.add_child(drawer)
	var list = VBoxContainer.new()
	drawer.add_child(list)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(scroll)
	lines = VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 2)
	scroll.add_child(lines)
	drawer_list = list
	ping_label = Label.new()
	ping_label.add_theme_font_size_override("font_size", 11)
	ping_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	list.add_child(ping_label)

	tab = Panel.new()
	tab.gui_input.connect(on_tab)
	root.add_child(tab)
	tab_label = Label.new()
	tab_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	tab_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tab_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tab.add_child(tab_label)

	strip = PanelContainer.new()
	top_center(strip, 420)
	strip.offset_top = 30
	strip.visible = false
	root.add_child(strip)
	input_row = HBoxContainer.new()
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

	banner = Label.new()
	top_center(banner, 400)
	banner.offset_top = 72
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_theme_color_override("font_color", Color("ff9a5c"))
	banner.add_theme_stylebox_override("normal", UI.box(UI.DARK, UI.YELLOW))
	banner.visible = false
	root.add_child(banner)
	reset_broadcast()
	place_drawer()

func open_strip():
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

func add_line(kind, bbcode):
	var row = HBoxContainer.new()
	var accent = ColorRect.new()
	accent.color = Color(ACCENTS.get(kind, "ffffff"))
	accent.custom_minimum_size.x = 3
	row.add_child(accent)
	var label = RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.mouse_filter = Control.MOUSE_FILTER_PASS     # lets you swipe to scroll
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("normal_font_size", 12)
	label.add_theme_color_override("default_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", UI.BORDER)
	label.add_theme_constant_override("outline_size", 4)
	label.text = bbcode
	row.add_child(label)
	lines.add_child(row)
	while lines.get_child_count() > MAX_LINES:
		var oldest = lines.get_child(0)
		lines.remove_child(oldest)
		oldest.queue_free()
	if target_lift > 0:
		to_bottom()
	elif kind not in ["entered", "left", "welcome"]:
		tab_label.modulate = UI.YELLOW     # something new to read

func to_bottom():
	await get_tree().process_frame
	await get_tree().process_frame
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)

func set_open(open):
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

func typing():
	return box.has_focus()

func _unhandled_input(event):
	if not root.visible:
		return
	# Enter opens the input strip
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		open_strip()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		if strip.visible:
			close_strip()
		else:
			box.release_focus()      # tapped the world

func _process(delta):
	if Net.mode == "server":
		watch_worlds()
		return
	var connected = Net.logged_in and Net.online()
	if not connected and lines.get_child_count() > 0:     # a new sign-in starts empty
		for line in lines.get_children():
			lines.remove_child(line)
			line.queue_free()
		lift = 0.0
		set_open(false)
		close_strip()
	var covered = false      # another window is using the screen
	var menu = false
	if Net.in_world():
		var hud = Save.world.hud
		covered = hud.window != null or hud.catch_popup != null or Save.world.fishing.state in ["game", "result"]
		menu = hud.menu_open()
		if hud.target_lift > 0 and target_lift > 0:
			set_open(false)
		if Net.get("here_label"):     # keep it clear of the pull tab
			Net.here_label.position = Vector2(100, 52)
	root.visible = connected and not covered and Net.in_world()
	if not root.visible and strip.visible:
		close_strip()
	if not root.visible:
		return
	open_button.visible = not menu      # the menu opens over this spot
	if pressed and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		release_tab()
	if not dragging:
		lift = move_toward(lift, target_lift, 1200 * delta)
	place_drawer()
	# phones: keep it at the top, above the keyboard. PC: under the drawer
	strip.offset_top = 30.0 if DisplayServer.is_touchscreen_available() else maxf(30.0, lift + 24.0)
	announce_timer -= delta
	banner.visible = announce_timer > 0.0
	ping_timer -= delta
	if target_lift > 0 and ping_timer <= 0.0:
		ping_timer = 2.0
		ping.rpc_id(1, Time.get_ticks_msec())
