extends Node
# Autoload named "Net". The same script runs the game client and the server.
# The server owns accounts and worlds (db.gd). Inventory and gems are still on each device.

const UI = preload("res://ui_style.gd")
const Database = preload("res://db.gd")
const Titles = preload("res://titles.gd")
const Skills = preload("res://skills.gd")
const WorldGen = preload("res://world_gen.gd")
const Wear = preload("res://wear.gd")

const PORT = 8910
const LOGIN_SECONDS = 10.0      # connections that never sign in are dropped
const BACKUP_SECONDS = 3600.0
const WORLD_BYTES = 4000000    # largest world a client will unpack
const PROTOCOL = 11             # raise when the messages below change
const SEND_EVERY = 1.0 / 15.0
const MENU_SCENE = "res://main_menu.tscn"
const WORLD_SCENE = "res://main.tscn"
const SHEET = "res://sprites/char/base_body.png"

var actions                    # online.gd
var chat                       # chat.gd
var social                     # social.gd
var front                      # front.gd
var bags                       # player_data.gd
var trade                      # trade.gd
var registering = false        # this sign in makes a new account
var mode = "off"               # off, client, server
var my_name = "Myth"
var players = {}               # server only: peer id -> what that player last reported
var avatars = {}               # peer id -> Node2D drawn in your world
var send_timer = 0.0
var status = "Offline"
var logged_in = false          # client only
var wanted_world = ""          # client only: the world we asked for

# server only
var db
var config = {"port": PORT, "max_players": 32, "max_worlds": 200, "join_code": "", "admins": "", "mods": "", "test_kit": true}
var sessions = {}              # peer id -> {"name", "world"} for signed-in players
var waiting = {}               # peer id -> seconds left to sign in
var backup_timer = BACKUP_SECONDS

var layer: CanvasLayer
var open_button: Button
var window: PanelContainer
var name_box: LineEdit
var address_box: LineEdit
var password_box: LineEdit
var code_box: LineEdit
var status_label: Label
var here_label: Label

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	actions = load("res://online.gd").new()
	actions.name = "Actions"
	add_child(actions)
	chat = load("res://chat.gd").new()
	chat.name = "Chat"
	add_child(chat)
	social = load("res://social.gd").new()
	social.name = "Social"
	add_child(social)
	front = load("res://front.gd").new()
	front.name = "Front"
	add_child(front)
	bags = load("res://player_data.gd").new()
	bags.name = "Bags"
	add_child(bags)
	trade = load("res://trade.gd").new()
	trade.name = "Trade"
	add_child(trade)
	multiplayer.connected_to_server.connect(sign_in)
	multiplayer.connection_failed.connect(func(): stop("Could not connect"))
	multiplayer.server_disconnected.connect(func(): stop("Server closed the connection"))
	multiplayer.peer_connected.connect(func(id):
		if mode == "server":
			waiting[id] = LOGIN_SECONDS)
	multiplayer.peer_disconnected.connect(forget)
	make_ui()
	# the server:  godot --headless --path <project> -- --server --data=<folder>
	if OS.get_cmdline_user_args().has("--server"):
		start_server()

# ---------- SERVER START ----------

func data_folder():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--data="):
			return arg.trim_prefix("--data=")
	return ProjectSettings.globalize_path("res://server_data")

# server.cfg is made on the first start. Edit it, then restart the server
func load_config(folder):
	var path = folder.path_join("server.cfg")
	var file = ConfigFile.new()
	var found = file.load(path)
	if found != OK and found != ERR_FILE_NOT_FOUND:
		return false
	for key in config:
		config[key] = file.get_value("server", key, config[key])
	if found == ERR_FILE_NOT_FOUND:
		config.join_code = Crypto.new().generate_random_bytes(4).hex_encode()
		for key in config:
			file.set_value("server", key, config[key])
		return file.save(path) == OK
	return true

# Encrypts the connection. The key is made once and kept in the data folder
func tls(folder):
	var key_path = folder.path_join("server.key")
	var cert_path = folder.path_join("server.crt")
	var key = CryptoKey.new()
	var cert = X509Certificate.new()
	if not FileAccess.file_exists(key_path) or not FileAccess.file_exists(cert_path) \
			or key.load(key_path) != OK or cert.load(cert_path) != OK:
		var crypto = Crypto.new()
		key = crypto.generate_rsa(2048)
		cert = crypto.generate_self_signed_certificate(key, "CN=novaria")
		key.save(key_path)
		cert.save(cert_path)
	return TLSOptions.server(key, cert)

func fail(message):
	push_error(message)
	get_tree().quit(1)

func start_server():
	var folder = data_folder()
	DirAccess.make_dir_recursive_absolute(folder)
	FileAccess.open(folder.path_join(".gdignore"), FileAccess.WRITE)     # Godot skips this folder
	if not load_config(folder):
		fail("server.cfg could not be read. Fix it or delete it")
		return
	db = Database.new()
	var problem = db.open(folder)
	if problem != "":
		fail(problem)
		return
	var peer = ENetMultiplayerPeer.new()
	if peer.create_server(int(config.port), int(config.max_players)) != OK \
			or peer.host.dtls_server_setup(tls(folder)) != OK:
		fail("Could not open port %d. Is a server already running?" % config.port)
		return
	multiplayer.multiplayer_peer = peer
	mode = "server"
	Engine.max_fps = 30          # a server has nothing to draw, so don't burn the CPU
	db.backup()
	print("Novaria server running on UDP port %d" % config.port)
	print("Data folder: " + folder)
	print("Join code for new accounts: " + str(config.join_code))
	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") or address.begins_with("10.") or address.begins_with("100."):
			print("Address: " + address)

# ---------- CLIENT CONNECTING ----------

# "1.2.3.4" or "1.2.3.4:9000"
func join_server(address):
	stop()
	var parts = address.split(":")
	var port = int(parts[1]) if parts.size() == 2 else PORT
	var peer = ENetMultiplayerPeer.new()
	if parts[0] == "" or peer.create_client(parts[0], port) != OK \
			or peer.host.dtls_client_setup(parts[0], TLSOptions.client_unsafe()) != OK:
		status = "Enter a valid address"
		return
	multiplayer.multiplayer_peer = peer
	mode = "client"
	status = "Connecting..."

func sign_in():
	status = "Signing in..."
	login.rpc_id(1, PROTOCOL, my_name, password_box.text, code_box.text.strip_edges(), registering)

func stop(message = "Offline"):
	if mode == "client":
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		mode = "off"
	status = message
	logged_in = false
	wanted_world = ""
	show_players([])
	# lost the server while in an online world: back to the main screen
	if not Save.online_world.is_empty() and Save.leave_world():
		get_tree().change_scene_to_file.call_deferred(MENU_SCENE)

func online():
	return mode != "off" and multiplayer.multiplayer_peer.get_connection_status() \
		== MultiplayerPeer.CONNECTION_CONNECTED

# Called by main_menu.gd when you press Join while connected
func enter_world(world_name):
	if not logged_in:
		front.offline = false
		return
	wanted_world = world_name
	status = "Loading " + world_name + "..."
	ask_world.rpc_id(1, world_name)

# ---------- MESSAGES ----------

# The server never trusts what a player sends

@rpc("any_peer", "call_remote", "reliable")
func login(version: int, account: String, password: String, code: String, register: bool):
	if mode != "server":
		return
	var id = multiplayer.get_remote_sender_id()
	if not waiting.has(id):        # one try per connection
		return
	waiting.erase(id)
	var problem = ""
	if version != PROTOCOL:
		problem = "Your game is a different version from the server"
	elif account != clean(account, "") or account.length() < 3:
		problem = "Names are 3-16 letters or numbers"
	elif password.length() < 6 or password.length() > 64:
		problem = "Passwords need at least 6 characters"
	elif sessions.values().any(func(s): return s.name.to_lower() == account.to_lower()):
		problem = "That name is already online"
	elif social.disguised_account(account) != "":
		problem = "That name is taken"
	elif register and db.has_account(account):
		problem = "That name is already registered"
	elif not register and not db.has_account(account):
		problem = "No account with that name. Register first"
	elif db.has_account(account):
		if not db.check_password(account, password):
			problem = "Wrong password"
	elif code != str(config.join_code):
		problem = "New accounts need the right join code"
	else:
		db.create_account(account, password)
	if problem == "":
		problem = social.account_ban(account)
	if problem == "":
		sessions[id] = {"name": account, "world": ""}
		print(account + " signed in")
		login_result.rpc_id(id, true, "Signed in. Join a world")
		return
	login_result.rpc_id(id, false, problem)
	get_tree().create_timer(0.5).timeout.connect(func():
		if multiplayer.get_peers().has(id):
			multiplayer.multiplayer_peer.disconnect_peer(id))

@rpc("authority", "call_remote", "reliable")
func login_result(ok: bool, message: String):
	if ok:
		logged_in = true
		status = message
	else:
		stop(message)

# The server owns every world: it loads it, or makes it the first time
@rpc("any_peer", "call_remote", "reliable")
func ask_world(world_name: String):
	var id = multiplayer.get_remote_sender_id()
	if mode != "server" or not sessions.has(id):
		return
	if not RegEx.create_from_string("^[a-z0-9]{1,16}$").search(world_name):
		return
	if social.refuse_entry(id, world_name):
		return
	var data = actions.open_world(world_name, sessions[id].name)
	if data.is_empty():
		return
	sessions[id].world = world_name
	send_world.rpc_id(id, world_name, var_to_bytes(data).compress(FileAccess.COMPRESSION_GZIP))

@rpc("authority", "call_remote", "reliable")
func send_world(world_name: String, packed: PackedByteArray):
	if world_name != wanted_world or in_world():
		return
	wanted_world = ""
	var data = bytes_to_var(packed.decompress_dynamic(WORLD_BYTES, FileAccess.COMPRESSION_GZIP))
	if not data is Dictionary or not data.has("ground"):
		status = "The server sent a broken world"
		return
	status = "Signed in"
	actions.prepare(data)
	Save.online_world = data
	Save.join(world_name)
	get_tree().change_scene_to_file(WORLD_SCENE)

# Player -> server: where I am
@rpc("any_peer", "call_remote", "unreliable_ordered")
func report(state: Dictionary):
	var id = multiplayer.get_remote_sender_id()
	if mode == "server" and sessions.has(id):
		store(id, state)

# Server -> player: everyone else in your world
@rpc("authority", "call_remote", "unreliable_ordered")
func snapshot(list: Array):
	if mode == "client":
		show_players(list)

func forget(id):
	if sessions.has(id):
		print(sessions[id].name + " left")
	sessions.erase(id)
	players.erase(id)
	waiting.erase(id)

func clean(text, fallback):
	var result = ""
	for letter in str(text).left(16):
		if RegEx.create_from_string("[A-Za-z0-9]").search(letter):
			result += letter
	return fallback if result == "" else result

func store(id, state):
	var at = state.get("at")
	if not at is Vector2 or not at.is_finite():
		return
	# name and world come from the server's own records, not from the player
	var inside = state.get("inside", false) == true
	if not bags.allow_move(id, at, inside):
		return
	players[id] = {"id": id, "name": social.shown_name(id), "title": social.shown_rank(id),
		"level": social.disguise_of(id).get("level", clampi(int(state.get("level", 1)), 1, Skills.MAX_LEVEL.character)),
		"world": sessions[id].world if inside else "", "at": at,
		"frame": clampi(int(state.get("frame", 0)), 0, 11),
		"flip": bool(state.get("flip", false)), "shown": bool(state.get("shown", true)),
		"wear": bags.looks.get(sessions[id].name.to_lower(), {}) if social.disguise_of(id).is_empty() else {}}

func others_in(world_name, except_id):
	return players.values().filter(func(p):
		return world_name != "" and p.world == world_name and p.id != except_id and not social.is_hidden(p.id))

# ---------- EVERY FRAME ----------

func in_world():
	return Save.world != null and is_instance_valid(Save.world) and Save.world.is_inside_tree()

func my_state():
	if not in_world() or Save.online_world.is_empty():
		return {"inside": false, "at": Vector2.ZERO}
	var player = Save.world.get_node("Player")
	var shown = social.my_disguise if social.my_disguise != "" else my_name
	player.set_title(shown, 0 if social.my_disguise != "" else social.my_rank)
	var sprite = player.get_node("Sprite2D")
	return {"inside": true, "at": player.position,
		"level": Skills.level_info("character").level,
		"frame": sprite.frame,
		"flip": sprite.flip_h, "shown": player.visible}

func _process(delta):
	update_ui()
	move_avatars(delta)
	if mode == "server":
		tick_server(delta)
	send_timer -= delta
	if send_timer > 0.0 or not online():
		return
	send_timer = SEND_EVERY
	if mode == "client":
		if logged_in:
			report.rpc_id(1, my_state())
		return
	for id in multiplayer.get_peers():
		if players.has(id):
			snapshot.rpc_id(id, others_in(players[id].world, id))

func tick_server(delta):
	for id in waiting.keys():
		waiting[id] -= delta
		if waiting[id] <= 0.0:
			waiting.erase(id)
			multiplayer.multiplayer_peer.disconnect_peer(id)
	backup_timer -= delta
	if backup_timer <= 0.0:
		backup_timer = BACKUP_SECONDS
		db.backup()

# ---------- OTHER PLAYERS ON YOUR SCREEN ----------

func show_players(list):
	var seen = []
	if in_world():
		for info in list:
			seen.append(info.id)
			var avatar = avatars.get(info.id)
			if not is_instance_valid(avatar) or avatar.get_parent() != Save.world:
				avatar = make_avatar(info.at)
				avatars[info.id] = avatar
			avatar.set_meta("target", info.at)
			avatar.visible = info.shown
			avatar.get_node("body").frame = info.frame
			avatar.get_node("body").flip_h = info.flip
			avatar.get_node("tag").setup(info.name, info.title)
			avatar.get_node("body/wear").outfit = info.get("wear", {})
	for id in avatars.keys():
		if not seen.has(id):
			if is_instance_valid(avatars[id]):
				avatars[id].queue_free()
			avatars.erase(id)

func make_avatar(at):
	var avatar = Node2D.new()
	avatar.position = at
	var body = Sprite2D.new()
	body.name = "body"
	body.texture = load(SHEET)
	body.hframes = 12
	body.scale = Vector2(0.5, 0.5)
	body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	body.position.y = -6.0     # feet on the floor
	avatar.add_child(body)
	var wear = Wear.new()
	wear.name = "wear"
	wear.outfit = {}
	body.add_child(wear)
	var tag = Titles.new()
	tag.name = "tag"
	tag.scale = Vector2(0.5, 0.5)
	tag.position = Vector2(0, -36)
	tag.z_index = 10
	avatar.add_child(tag)
	Save.world.add_child(avatar)
	return avatar

# Updates arrive 15 times a second, so slide toward them to look smooth
func move_avatars(delta):
	for avatar in avatars.values():
		if not is_instance_valid(avatar):
			continue
		var target = avatar.get_meta("target", avatar.position)
		if avatar.position.distance_to(target) > 96.0:     # teleport or respawn
			avatar.position = target
		else:
			avatar.position = avatar.position.lerp(target, min(delta * 15.0, 1.0))

# ---------- THE ONLINE WINDOW (main screen) ----------

func make_ui():
	layer = CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var root = Control.new()
	root.theme = UI.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	open_button = make_button("Online", func(): window.visible = not window.visible)
	open_button.position = Vector2(8, 8)
	root.add_child(open_button)

	window = PanelContainer.new()
	window.position = Vector2(8, 50)
	window.custom_minimum_size.x = 260
	window.visible = false
	root.add_child(window)
	var list = VBoxContainer.new()
	window.add_child(list)
	name_box = LineEdit.new()
	name_box.text = my_name
	name_box.max_length = 16
	name_box.placeholder_text = "Account name"
	name_box.text_changed.connect(func(text): my_name = clean(text, "Player"))
	list.add_child(name_box)
	password_box = add_box(list, "", "Password (6 or more)")
	password_box.secret = true
	code_box = add_box(list, "", "Join code (first time only)")
	address_box = add_box(list, "127.0.0.1", "Server address")
	var row = HBoxContainer.new()
	list.add_child(row)
	row.add_child(make_button("Connect", func(): join_server(address_box.text.strip_edges())))
	row.add_child(make_button("Disconnect", func(): stop()))
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(status_label)

	here_label = Label.new()
	here_label.position = Vector2(250, 8)
	here_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(here_label)

func add_box(list, text, hint):
	var box = LineEdit.new()
	box.text = text
	box.placeholder_text = hint
	list.add_child(box)
	return box

func make_button(text, action):
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 34
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	return button

func update_ui():
	var scene = get_tree().current_scene
	var on_menu = scene != null and scene.scene_file_path == MENU_SCENE
	open_button.visible = false     # the login page replaced this
	if not on_menu:
		window.visible = false
	status_label.text = status
	here_label.visible = in_world() and mode != "off" and not social.is_open()
	if here_label.visible:
		here_label.text = "Online: %d here" % (avatars.size() + 1) if online() else status
