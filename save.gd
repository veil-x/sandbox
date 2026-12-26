extends Node
# Autoload named "Save". The only script that reads or writes save files.
# Later, when the game goes online, this becomes the link to the server.

const VERSION = 1
const AUTOSAVE_SECONDS = 10.0
const PLAYER_FILE = "user://player.json"
const DEVICE_FILE = "user://device.json"   # world lists, this device only
const MAX_RECENT = 8
const BASE_STACK = 200
const STACK_PER_RANK = 50   # Deep Pockets
# Settings menu values. They belong to this device, not to the player
const SETTINGS_DEFAULTS = {
	"music": 1.0, "effects": 1.0,                                   # audio, 0 to 1
	"button_size": 0.7, "button_opacity": 0.6,                      # touch controls
	"swap_sides": false, "pinch_zoom": true,
	"particles": true, "wobble": true, "sky_details": true,         # graphics
	"account": "", "server": "127.0.0.1",           # remembered for the login page
	"fps_limit": 0, "show_fps": false,                              # 0 = no limit
}

signal settings_changed

const RENAMED = {"reed_rod": "fiberglass_rod", "frost_rod": "carbon_rod",
	"magma_rod": "titanium_rod", "abyss_rod": "mythril_rod", "sky_rod": "starforged_rod",
	"plank": "wood", "plank_seed": "wood_seed"}

var world_name = "start"  # the world you are in
var recent = []           # newest first
var favorites = []
var settings = SETTINGS_DEFAULTS.duplicate()
var device_dirty = false  # true when a setting is not saved yet
var gems = 0
var inventory = {}        # item id -> how many you have
var hotbar = []
var locked = []
var equipped = {}         # slot name -> item id
var xp = {}               # track -> total XP
var skills = {}           # skill id -> rank
var kit = 0               # which set of test items you have received
var world                 # filled in by world.gd once the world is built
var dirty = false         # true when something is not saved yet
var online_world = {}     # filled while you are in a world owned by a server
var account = false       # true: your data belongs to the server, not to this device

func _ready():
	load_player()
	load_device()
	var timer = Timer.new()
	timer.wait_time = AUTOSAVE_SECONDS
	timer.autostart = true
	timer.timeout.connect(save_if_changed)
	add_child(timer)

# Save when the window closes, the phone app is paused, or Back is pressed
func _notification(what):
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED,
			NOTIFICATION_WM_GO_BACK_REQUEST]:
		save_now()

# ---------- CHANGES THE GAME ASKS FOR ----------

# The ID an older save's item or block goes by now
func current_id(id):
	return RENAMED.get(id, id)

func changed():
	dirty = true

func max_stack():
	return BASE_STACK + STACK_PER_RANK * int(skills.get("deep_pockets", 0))

# How many more of this item you can carry
func room(id):
	return max(max_stack() - inventory.get(id, 0), 0)

# Returns how many were really added
func add_item(id, amount = 1):
	var added = min(amount, room(id))
	if added > 0:
		inventory[id] = inventory.get(id, 0) + added
		changed()
	return added

# Returns false if you don't have enough
func remove_item(id, amount = 1):
	if inventory.get(id, 0) < amount:
		return false
	inventory[id] -= amount
	changed()
	return true

func add_gems(amount):
	gems += amount
	changed()

# Returns false if you can't afford it
func spend_gems(amount):
	if gems < amount:
		return false
	gems -= amount
	changed()
	return true

# Wearing the same item again takes it off
func toggle_equip(slot, id):
	if equipped.get(slot, "") == id:
		equipped.erase(slot)
	else:
		equipped[slot] = id
	changed()
	tell("equip", {"slot": slot, "id": equipped.get(slot, "")})

func add_xp(track, amount):
	xp[track] = int(xp.get(track, 0)) + amount
	xp["character"] = int(xp.get("character", 0)) + amount
	changed()

# Spent XP is counted apart, so your total XP and level stay the same
func spend_xp(track, amount):
	xp[track + "_spent"] = int(xp.get(track + "_spent", 0)) + amount
	changed()

func raise_skill(id):
	skills[id] = int(skills.get(id, 0)) + 1
	changed()
	tell("skill", {"id": id})

func set_hotbar(items, locks):
	if items != hotbar or locks != locked:
		hotbar = items.duplicate()
		locked = locks.duplicate()
		changed()
		tell("hotbar", {"items": hotbar, "locks": locked})

func tell(kind, info):
	if account and Net.mode == "client":
		Net.bags.send(kind, info)

# ---------- SHOP ----------

# Buys one shop entry. Returns "" when it worked, or why it didn't
func buy(entry):
	var item = entry.item
	tell("buy", {"item": entry.item})
	if room(item) < entry.count:
		return "You can't carry more of these"
	if entry.currency == "gem":
		if not spend_gems(entry.price):
			return "Not enough gems"
	elif not remove_item(entry.currency, entry.price):
		return "Not enough Diamond Cubes"
	add_item(item, entry.count)
	save_now()
	return ""

func can_afford(entry):
	var have = gems if entry.currency == "gem" else int(inventory.get(entry.currency, 0))
	return have >= entry.price

# ---------- SETTINGS ----------

func setting(id):
	return settings[id]

func set_setting(id, value):
	if settings[id] == value:
		return
	settings[id] = value
	device_dirty = true
	Engine.max_fps = int(settings.fps_limit)
	settings_changed.emit()

func save_settings():
	if device_dirty:
		save_device()

# ---------- WORLDS ----------

func join(id):
	world_name = id
	recent.erase(id)
	recent.push_front(id)
	if recent.size() > MAX_RECENT:
		recent.resize(MAX_RECENT)
	save_device()

func toggle_favorite(id):
	if favorites.has(id):
		favorites.erase(id)
	else:
		favorites.append(id)
	save_device()

# Saves and lets go of the world. Returns false if saving failed
func leave_world():
	save_now()
	if dirty:
		return false
	world = null
	online_world = {}
	return true

# Erases the current world so a new one is generated (staff "reset")
func delete_world():
	if not online_world.is_empty():
		return false
	save_now()
	if dirty:
		return false
	world = null
	for path in [world_file(), world_file() + ".bak"]:
		if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
			return false
	return true

# ---------- SAVING AND LOADING ----------

func load_device():
	var data = read_file(DEVICE_FILE)
	recent = data.get("recent", [])
	favorites = data.get("favorites", [])
	var saved_settings = data.get("settings", {})
	for id in SETTINGS_DEFAULTS:
		settings[id] = saved_settings.get(id, SETTINGS_DEFAULTS[id])
	Engine.max_fps = int(settings.fps_limit)
	settings_changed.emit()
	# keeps the world you built before the main screen existed
	if data.is_empty() and FileAccess.file_exists("user://world_start.json"):
		recent = ["start"]

func save_device():
	device_dirty = not write_file(DEVICE_FILE,
		{"recent": recent, "favorites": favorites, "settings": settings})

func world_file():
	return "user://world_" + world_name + ".json"

func load_player():
	var data = read_file(PLAYER_FILE)
	if data.is_empty():
		return
	gems = int(data.get("gems", 0))
	var saved = data.get("inventory", {})
	for id in saved:
		var new_id = RENAMED.get(id, id)   # items that were renamed
		inventory[new_id] = inventory.get(new_id, 0) + int(saved[id])   # JSON uses decimals
	hotbar = data.get("hotbar", []).map(current_id)
	locked = data.get("locked", [])
	equipped = data.get("equipped", {})
	for slot in equipped:
		equipped[slot] = RENAMED.get(equipped[slot], equipped[slot])
	xp = data.get("xp", {})
	skills = data.get("skills", {})
	kit = int(data.get("kit", 0))

# Returns {} when there is no saved world yet
func load_world():
	if not online_world.is_empty():
		return online_world
	return read_file(world_file())

func save_if_changed():
	save_settings()
	if dirty:
		save_now()

func save_now():
	save_settings()
	var player_saved = account or write_file(PLAYER_FILE, {
		"gems": gems, "inventory": inventory, "hotbar": hotbar, "locked": locked,
		"equipped": equipped, "xp": xp, "skills": skills, "kit": kit})
	# no world to write on the main screen
	var world_saved = world == null or not online_world.is_empty() or write_file(world_file(), world.world_data())
	dirty = not (player_saved and world_saved)

# Writes a temporary file first, so a crash can't destroy the old save
func write_file(path, data):
	data["version"] = VERSION
	var file = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		push_warning("Could not save " + path)
		return false
	file.store_string(JSON.stringify(data, "", false, true))
	var error = file.get_error()
	file.close()
	if error != OK:
		return false
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(path + ".tmp", path) == OK

# Tries the save file, then the backup
func read_file(path):
	for candidate in [path, path + ".bak"]:
		if not FileAccess.file_exists(candidate):
			continue
		var data = JSON.parse_string(FileAccess.get_file_as_string(candidate))
		if data is Dictionary:
			return data
		# keep the damaged file so it isn't lost
		DirAccess.copy_absolute(candidate, candidate + ".broken")
	return {}
