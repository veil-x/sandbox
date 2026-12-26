extends Node
# The login / register page, and the lobby: active worlds, player count and news.
# A child of Net, so the same path exists on the game and the server.

const UI = preload("res://ui_style.gd")

const REFRESH_SECONDS = 5.0
const REQUEST_GAP_MSEC = 2000
const MAX_WORLDS_SHOWN = 20
const MAX_NEWS = 2000
const DEFAULT_NEWS = "Welcome to Novaria!\n\n- Chat, friends and world locks are open.\n- This is an alpha test. Please report bugs."

signal lobby_changed

# server
var asked_at = {}          # peer id -> time of last request
# game
var lobby = {"worlds": [], "online": 0, "news": ""}
var offline = false        # "Play offline" was chosen
var registering = false
var timer = 0.0
var root: Control
var tabs = {}
var fields: GridContainer
var name_box: LineEdit
var password_box: LineEdit
var confirm_box: LineEdit
var code_box: LineEdit
var address_box: LineEdit
var confirm_cell: Control
var code_cell: Control
var submit_button: Button
var status_label: Label

func _ready():
	make_ui()

# ---------- SERVER ----------

# Edit server_data/news.txt at any time. No restart needed
func news():
	var path = Net.data_folder().path_join("news.txt")
	if not FileAccess.file_exists(path):
		var file = FileAccess.open(path, FileAccess.WRITE)
		if file:
			file.store_string(DEFAULT_NEWS)
			file.close()
		return DEFAULT_NEWS
	return FileAccess.get_file_as_string(path).left(MAX_NEWS)

@rpc("any_peer", "call_remote", "reliable")
func ask_lobby():
	var id = multiplayer.get_remote_sender_id()
	if Net.mode != "server" or not Net.sessions.has(id):
		return
	var now = Time.get_ticks_msec()
	if now - asked_at.get(id, -REQUEST_GAP_MSEC) < REQUEST_GAP_MSEC:
		return
	asked_at[id] = now
	var counts = {}
	var online = 0
	for other in Net.sessions:
		if Net.social.is_hidden(other):     # invisible staff are not counted
			continue
		online += 1
		var world_name = Net.players[other].world if Net.players.has(other) else ""
		if world_name != "":
			counts[world_name] = counts.get(world_name, 0) + 1
	var worlds = []
	for world_name in counts:
		worlds.append([world_name, counts[world_name]])
	worlds.sort_custom(func(a, b): return a[1] > b[1] if a[1] != b[1] else a[0] < b[0])
	send_lobby.rpc_id(id, {"worlds": worlds.slice(0, MAX_WORLDS_SHOWN), "online": online, "news": news()})

# ---------- GAME ----------

@rpc("authority", "call_remote", "reliable")
func send_lobby(data: Dictionary):
	if data != lobby:
		lobby = data
		lobby_changed.emit()

func log_out():
	offline = false
	Net.stop()

func play_offline():
	Net.stop()
	offline = true

# Checks what was typed, then connects. Returns why it can't, or ""
func problem():
	var account = name_box.text.strip_edges()
	if account.length() < 3 or account != Net.clean(account, ""):
		return "Names are 3-16 letters or numbers"
	if password_box.text.length() < 6:
		return "Passwords need at least 6 characters"
	if registering and password_box.text != confirm_box.text:
		return "The passwords don't match"
	if registering and code_box.text.strip_edges() == "":
		return "Ask the server owner for the join code"
	if address_box.text.strip_edges() == "":
		return "Enter the server address"
	return ""

func submit():
	if Net.mode == "client":     # already connecting
		return
	var wrong = problem()
	if wrong != "":
		Net.status = wrong
		return
	var account = name_box.text.strip_edges()
	var address = address_box.text.strip_edges()
	Save.set_setting("account", account)     # the password is never saved
	Save.set_setting("server", address)
	Save.save_settings()
	Net.my_name = account
	Net.name_box.text = account
	Net.password_box.text = password_box.text
	Net.code_box.text = code_box.text if registering else ""
	Net.registering = registering
	Net.join_server(address)

func set_mode(register):
	registering = register
	confirm_cell.visible = register
	code_cell.visible = register
	submit_button.text = "Create account" if register else "Log in"
	for key in tabs:
		tabs[key].add_theme_stylebox_override("normal",
			UI.box(UI.BLUE, UI.YELLOW) if key == register else UI.box(UI.DARK))
	if Net.mode != "client":
		Net.status = ""

func make_button(text, action):
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 32
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	return button

# A titled text box. Returns [the box, its cell]
func field(title, hint, secret = false, length = 0):
	var cell = VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 0)
	var label = Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 11)
	cell.add_child(label)
	var box = LineEdit.new()
	box.placeholder_text = hint
	box.secret = secret
	box.max_length = length
	box.text_submitted.connect(func(_text): submit())
	cell.add_child(box)
	fields.add_child(cell)
	return [box, cell]

func make_ui():
	var layer = CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	root = Control.new()
	root.theme = UI.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	layer.add_child(root)
	var back = ColorRect.new()
	back.color = Color("5aa9e6")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(back)

	# kept near the top, so a phone keyboard covers as little as possible
	var panel = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -215
	panel.offset_right = 215
	panel.offset_top = 10
	root.add_child(panel)
	var list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	panel.add_child(list)
	var title = Label.new()
	title.text = "NOVARIA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	list.add_child(title)
	var row = HBoxContainer.new()
	list.add_child(row)
	for entry in [[false, "LOG IN"], [true, "REGISTER"]]:
		tabs[entry[0]] = make_button(entry[1], set_mode.bind(entry[0]))
		row.add_child(tabs[entry[0]])
	fields = GridContainer.new()
	fields.columns = 2
	fields.add_theme_constant_override("h_separation", 8)
	list.add_child(fields)
	name_box = field("Account name", "3-16 letters or numbers", false, 16)[0]
	password_box = field("Password", "6 or more", true, 64)[0]
	var confirm = field("Password again", "", true, 64)
	confirm_box = confirm[0]
	confirm_cell = confirm[1]
	var code = field("Join code", "From the server owner")
	code_box = code[0]
	code_cell = code[1]
	address_box = field("Server address", "127.0.0.1")[0]
	submit_button = make_button("", submit)
	list.add_child(submit_button)
	list.add_child(make_button("Play offline", play_offline))
	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", UI.YELLOW)
	list.add_child(status_label)
	name_box.text = str(Save.setting("account"))
	address_box.text = str(Save.setting("server"))
	set_mode(false)

func _process(delta):
	if Net.mode == "server":
		return
	var scene = get_tree().current_scene
	var on_menu = scene != null and scene.scene_file_path == Net.MENU_SCENE
	var connected = Net.logged_in and Net.online()
	if connected:
		offline = false
		if root.visible:     # just signed in: don't keep the password around
			password_box.clear()
			confirm_box.clear()
			code_box.clear()
	root.visible = on_menu and not connected and not offline
	if root.visible:
		status_label.text = "" if Net.status == "Offline" else Net.status
	if not connected:
		if lobby.online != 0:
			lobby = {"worlds": [], "online": 0, "news": ""}
			lobby_changed.emit()
		timer = 0.0
		return
	if on_menu:
		timer -= delta
		if timer <= 0.0:
			timer = REFRESH_SECONDS
			ask_lobby.rpc_id(1)
