extends RefCounted
# Loads blocks.json: every block's numbers and the splice recipes.
# To rename or retune a block, edit blocks.json, not the code.

const PATH = "res://blocks.json"

static var _data = {}

static func data():
	if _data.is_empty():
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		assert(parsed is Dictionary, "blocks.json is missing or has a typo: " + PATH)
		_data = {"blocks": parsed.blocks, "recipes": {}}
		for r in parsed.recipes:
			_data.recipes[pair(r[0], r[1])] = r[2]
	return _data

static func pair(a, b):
	return a + "+" + b if a < b else b + "+" + a

static func ids():
	return data().blocks.keys()

static func has(id):
	return data().blocks.has(id)

static func info(id):
	return data().blocks.get(id, {})

static func kind(id):
	return info(id).get("kind", "")

# Only blocks with a grow time can be planted
static func farmable(id):
	return info(id).has("grow")

static func recipes():
	return data().recipes

# The result of splicing two seeds, or "" if they don't mix
static func splice(a, b):
	return data().recipes.get(pair(a, b), "")

# Blocks that no splice makes
static func base_blocks():
	var made = data().recipes.values()
	return ids().filter(func(id): return farmable(id) and not made.has(id))
