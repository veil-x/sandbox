extends RefCounted
# The server's database (SQLite). The ONLY script that reads or writes it.
# Needs the "Godot SQLite" add-on. To use another database later, change only this file.

const SCHEMA = 1
const HASH_ROUNDS = 20000
const KEEP_BACKUPS = 24

var sql
var folder = ""

# Returns "" when it worked, or what went wrong
func open(data_folder):
	folder = data_folder
	if not ClassDB.class_exists("SQLite"):
		return "The Godot SQLite add-on is not installed (see SERVER.md)"
	DirAccess.make_dir_recursive_absolute(folder.path_join("backups"))
	sql = ClassDB.instantiate("SQLite")
	sql.path = folder.path_join("novaria.db")
	sql.verbosity_level = 0
	if not sql.open_db():
		return "Could not open " + sql.path
	sql.query("PRAGMA journal_mode=WAL")
	sql.query("PRAGMA synchronous=NORMAL")
	for statement in [
			"CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT)",
			"CREATE TABLE IF NOT EXISTS accounts (name TEXT PRIMARY KEY, salt TEXT, hash TEXT, created INTEGER, last_seen INTEGER)",
			"CREATE TABLE IF NOT EXISTS worlds (name TEXT PRIMARY KEY, data TEXT, updated INTEGER)"]:
		if not sql.query(statement):
			return "Database error: " + sql.error_message
	sql.query_with_bindings("INSERT OR IGNORE INTO meta VALUES ('schema', ?)", [str(SCHEMA)])
	return ""

func now():
	return int(Time.get_unix_time_from_system())

func rows(statement, values = []):
	if not sql.query_with_bindings(statement, values):
		push_error("Database: " + sql.error_message)
		return []
	return sql.query_result.duplicate()

# ---------- ACCOUNTS (passwords are never stored, only a salted hash) ----------

func scramble(password, salt):
	var result = password
	for i in HASH_ROUNDS:
		result = (salt + result).sha256_text()
	return result

func has_account(name):
	return not rows("SELECT name FROM accounts WHERE name = ?", [name.to_lower()]).is_empty()

func create_account(name, password):
	var salt = Crypto.new().generate_random_bytes(16).hex_encode()
	rows("INSERT INTO accounts VALUES (?, ?, ?, ?, ?)",
		[name.to_lower(), salt, scramble(password, salt), now(), now()])

func check_password(name, password):
	var found = rows("SELECT salt, hash FROM accounts WHERE name = ?", [name.to_lower()])
	if found.is_empty() or scramble(password, found[0].salt) != found[0].hash:
		return false
	rows("UPDATE accounts SET last_seen = ? WHERE name = ?", [now(), name.to_lower()])
	return true

# ---------- WORLDS ----------

# Returns {} when this world does not exist yet
func load_world(name):
	var found = rows("SELECT data FROM worlds WHERE name = ?", [name])
	return {} if found.is_empty() else JSON.parse_string(found[0].data)

func save_world(name, data):
	rows("INSERT OR REPLACE INTO worlds VALUES (?, ?, ?)", [name, JSON.stringify(data), now()])

func world_count():
	return rows("SELECT COUNT(*) AS total FROM worlds")[0].total

# ---------- SAVED LISTS (friends, bans, reports) ----------

func load_value(key, fallback):
	var found = rows("SELECT value FROM meta WHERE key = ?", [key])
	return fallback if found.is_empty() else JSON.parse_string(found[0].value)

func store_value(key, value):
	rows("INSERT OR REPLACE INTO meta VALUES (?, ?)", [key, JSON.stringify(value)])

# ---------- BACKUPS ----------

func backup():
	var stamp = Time.get_datetime_string_from_system().replace(":", "-")
	var target = folder.path_join("backups").path_join("novaria_%s.db" % stamp)
	if FileAccess.file_exists(target):
		return
	rows("VACUUM INTO ?", [target])
	var files = Array(DirAccess.get_files_at(folder.path_join("backups")))
	files.sort()
	while files.size() > KEEP_BACKUPS:
		DirAccess.remove_absolute(folder.path_join("backups").path_join(files.pop_front()))
