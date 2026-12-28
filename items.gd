extends RefCounted
# Names and facts about rods, baits, fish, boxes and clothing.
# Change fishing numbers here.

const Blocks = preload("res://block_db.gd")

# Water block -> environment, in unlock order
const ENVIRONMENTS = ["normal", "swamp", "frost", "lava", "abyss", "sky"]
const WATER_ENV = {"water": "normal", "swamp_water": "swamp", "frost_water": "frost",
	"lava": "lava", "abyss_water": "abyss", "cloud_water": "sky"}
const WATERS = ["water", "swamp_water", "frost_water", "abyss_water", "cloud_water"]
const ENV_VALUE = {"normal": 1.0, "swamp": 1.5, "frost": 2.0, "lava": 3.0, "abyss": 4.0, "sky": 5.0}
const FISH = {
	"normal": ["minnow", "carp", "catfish"],
	"swamp": ["mudskipper", "bog_eel", "snapping_gar"],
	"frost": ["ice_smelt", "snow_trout", "glacier_pike"],
	"lava": ["ember_guppy", "magma_eel", "obsidian_shark"],
	"abyss": ["lantern_fish", "void_angler", "deep_serpent"],
	"sky": ["puff_fish", "wind_ray", "storm_koi"],
}
# What the Shop sells. currency "gem" = gems, anything else = that item
# count = how many you get for the price
const SHOP = [
	{"item": "world_lock", "currency": "gem", "price": 2000, "count": 1},
	{"item": "diamond_block", "currency": "gem", "price": 3000, "count": 1},
	{"item": "door_mover", "currency": "gem", "price": 10, "count": 1},
	{"item": "basic_box", "currency": "diamond_block", "price": 1, "count": 2},
	{"item": "pro_box", "currency": "diamond_block", "price": 2, "count": 1},
	{"item": "weather_sunset", "currency": "diamond_block", "price": 3, "count": 1},
	{"item": "weather_night", "currency": "diamond_block", "price": 3, "count": 1},
]

static func price_text(entry):
	if entry.currency == "gem":
		return "%d gems" % entry.price
	return "%d %s%s" % [entry.price, title(entry.currency), "" if entry.price == 1 else "s"]

# Every rod works in every water. Better rods bite faster and more often.
# wait = multiplies the bite time (lower is faster), chance = added to the bite chance
const RODS = {
	"bamboo_rod": {"wait": 1.00, "chance": 0.00, "color": "c9a15a"},
	"fiberglass_rod": {"wait": 0.92, "chance": 0.05, "color": "e8e8e8"},
	"carbon_rod": {"wait": 0.84, "chance": 0.08, "color": "4a4f57"},
	"titanium_rod": {"wait": 0.76, "chance": 0.12, "color": "9fb4c7"},
	"mythril_rod": {"wait": 0.68, "chance": 0.16, "color": "5fe0c8"},
	"starforged_rod": {"wait": 0.60, "chance": 0.20, "color": "ffd23f"},
}
# wait = seconds between bite checks, chance = bite chance at each check
# value = multiplies what the catch is worth, sizes = how often each size bites
const WORM = {"wait": [6.0, 10.0], "chance": 0.55, "value": 1.0,
	"sizes": {"small": 60, "medium": 25, "large": 12, "huge": 3}}
const SPECIAL = {"wait": [3.0, 6.0], "chance": 0.80, "value": 2.0,
	"sizes": {"small": 45, "medium": 27, "large": 20, "huge": 8}}

# ---------- WHAT A CATCH IS WORTH ----------
# gems = size base x water x fish x bait x weight x how well you played
# The three fish of each water, in the order they are listed in FISH
const SPECIES = [
	{"chance": 50, "value": 1.0},      # common
	{"chance": 33, "value": 1.25},     # uncommon
	{"chance": 17, "value": 1.6},      # rare
]
const WEIGHT_VALUE = [0.8, 1.2]    # lightest to heaviest fish of a size
const FLAWLESS_BONUS = 0.2         # no jellyfish stings
const COMBO_BONUS = 0.5            # per +1.0 of your best combo (x1.4 gives +20%)
const PICKUP_SHARE = 0.1           # one gem pickup = 10% of the catch
const MATERIAL_GEMS = 10           # gems found with a material, x water x bait

# Caught instead of a fish. Used for crafting rods later. Can't be sold.
const MATERIAL_CHANCE = 0.2
const MATERIALS = {"driftwood": 50, "fish_scale": 30, "rusty_gear": 15, "river_pearl": 5}  # weights
const BOXES = {
	"basic_box": {"seconds": 600, "amount": 1},       # 10 minutes
	"pro_box": {"seconds": 43200, "amount": 3},       # 12 hours
}

# gems = base value, xp = fishing XP, weight in kg
# radius = how close (pixels) the hook must be, speed = fish pixels per second
# turn = seconds before the fish picks a new spot
const SIZES = {
	"small": {"gems": 12, "xp": 10, "weight": [0.2, 0.9], "radius": 42.0, "speed": 120.0, "turn": 1.8},
	"medium": {"gems": 25, "xp": 20, "weight": [1.0, 3.9], "radius": 38.0, "speed": 150.0, "turn": 1.4},
	"large": {"gems": 60, "xp": 45, "weight": [4.0, 9.9], "radius": 34.0, "speed": 180.0, "turn": 1.0},
	"huge": {"gems": 160, "xp": 100, "weight": [10.0, 30.0], "radius": 30.0, "speed": 210.0, "turn": 0.8},
}

# Things you wear: item -> slot
const WEARABLE = {"bamboo_rod": "hand", "fiberglass_rod": "hand", "carbon_rod": "hand",
	"titanium_rod": "hand", "mythril_rod": "hand", "starforged_rod": "hand", "test_wings": "back",
	"brown_hair": "hair", "gold_hair": "hair", "straw_hat": "head", "red_cap": "head", "eye_mask": "mask",
	"white_shirt": "body", "teal_shirt": "body", "blue_jacket": "jacket", "black_pants": "pants", "red_shoes": "shoes",
	"gold_necklace": "necklace", "angel_wings": "back", "cat_pet": "pet",
	"seraph_wings": "back"}
# Slots: hair, head, mask, body, jacket, pants, shoes, hand, necklace, back, pet
const DEV_ONLY = ["seraph_wings"]     # can't be dropped; only a Developer can wear them
const WINGS = ["test_wings", "angel_wings", "seraph_wings"]   # back items that give a double jump

const NAMES = {"punch": "Fist", "wrench": "Wrench", "door_mover": "Door Mover",
	"basic_box": "Basic Tackle Box", "pro_box": "Professional Tackle Box",
	"normal_bait": "River Bait", "weather_sunset": "Sunset Machine",
	"weather_night": "Night Machine", "cloud_water": "Cloud Water",
	"diamond_block": "Diamond Cube", "seraph_wings": "Seraph Wings"}

static func title(id):
	if id.begins_with("world_key_"):
		return "World Key: " + id.trim_prefix("world_key_").to_upper()
	if NAMES.has(id):
		return NAMES[id]
	if id.ends_with("_seed"):
		return title(id.trim_suffix("_seed")) + " Seed"
	if Blocks.has(id):
		return Blocks.info(id).name
	return id.capitalize()

static func is_bait(id):
	return id == "worm_bait" or (id.ends_with("_bait") and ENVIRONMENTS.has(id.trim_suffix("_bait")))

static func is_fish(id):
	for env in FISH:
		if FISH[env].has(id):
			return true
	return false

# TEMPORARY wearables: item -> color of the stand-in art
const LOOKS = {"brown_hair": "7a4a22", "gold_hair": "f2c94c", "straw_hat": "d9b45a", "red_cap": "d8433f",
	"eye_mask": "3b2f5c", "white_shirt": "eeeeee", "teal_shirt": "26aaa5", "blue_jacket": "2f6fd0", "black_pants": "3a3a46",
	"red_shoes": "c93a3a", "gold_necklace": "ffd23f", "angel_wings": "f4f8ff", "cat_pet": "f09a45"}
# Icon shapes per slot, as [x, y, width, height]
const SHAPES = {
	"hair": [[8, 7, 16, 7], [6, 11, 6, 15], [20, 11, 5, 9]],
	"head": [[9, 16, 14, 10], [4, 25, 24, 4]],
	"mask": [[5, 12, 22, 8]],
	"body": [[9, 8, 14, 20], [4, 8, 5, 9], [23, 8, 5, 9]],
	"jacket": [[7, 8, 7, 20], [18, 8, 7, 20], [3, 8, 4, 16], [25, 8, 4, 16]],
	"pants": [[9, 6, 14, 7], [9, 13, 6, 15], [17, 13, 6, 15]],
	"shoes": [[3, 18, 11, 8], [18, 18, 11, 8]],
	"necklace": [[9, 8, 2, 10], [21, 8, 2, 10], [11, 17, 10, 2], [14, 19, 4, 6]],
	"back": [[2, 6, 4, 18], [6, 8, 4, 17], [10, 11, 4, 13], [26, 6, 4, 18], [22, 8, 4, 17], [18, 11, 4, 13]],
	"pet": [[6, 13, 20, 15], [7, 7, 6, 6], [19, 7, 6, 6]],
}

static func wear_icon(id):
	var image = Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	for r in SHAPES[WEARABLE[id]]:
		image.fill_rect(Rect2i(r[0], r[1], r[2], r[3]), Color(LOOKS[id]))
	if WEARABLE[id] in ["mask", "pet"]:     # eyes
		for x in [10, 19]:
			image.fill_rect(Rect2i(x, 15 if WEARABLE[id] == "mask" else 17, 3, 3), Color("101018"))
	return ImageTexture.create_from_image(image)

# Simple drawn pictures, used until you add a PNG with the same name
static func stand_in(id):
	if LOOKS.has(id):
		return wear_icon(id)
	var image = Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	var colors = {"normal": Color("3f8fd8"), "swamp": Color("5f7a35"), "frost": Color("9fe3f5"),
		"lava": Color("e8622c"), "abyss": Color("352a6b"), "sky": Color("cfe4ff")}
	if id == "diamond_block":
		for x in 32:
			for y in 32:
				var d = absi(x - 16) + absi(y - 16)
				if d <= 14:
					var shade = Color("9ff3ff") if x < 16 and y < 16 else Color("4fd0f0")
					image.set_pixel(x, y, Color("1f7fa8") if d >= 12 else shade)
		image.fill_rect(Rect2i(11, 9, 3, 3), Color.WHITE)
	elif id.begins_with("weather_"):
		image.fill_rect(Rect2i(4, 12, 24, 20), Color("6b7788"))
		image.fill_rect(Rect2i(10, 17, 12, 9), Color("ffa45c") if id == "weather_sunset" else Color("24386b"))
		image.fill_rect(Rect2i(15, 3, 2, 9), Color.WHITE)
		image.fill_rect(Rect2i(13, 1, 6, 4), Color.GOLD)
	elif WATERS.has(id):
		var color = colors[WATER_ENV[id]]
		color.a = 0.8
		image.fill(color)
		for at in [Vector2i(3, 8), Vector2i(17, 20)]:
			image.fill_rect(Rect2i(at, Vector2i(10, 2)), color.lightened(0.35))
	elif id.ends_with("_rod"):
		var color = Color(RODS.get(id, RODS.bamboo_rod).color)
		for i in 24:
			image.fill_rect(Rect2i(4 + i, 26 - i, 3, 3), color)
		image.fill_rect(Rect2i(28, 4, 1, 18), Color.WHITE)
	elif id.ends_with("_bait"):
		var color = Color("e57f9b") if id == "worm_bait" else colors[id.trim_suffix("_bait")]
		for i in 20:
			image.fill_rect(Rect2i(6 + i, 14 + int(sin(i * 0.6) * 5), 5, 5), color)
		image.fill_rect(Rect2i(23, 11, 2, 2), Color.BLACK)
	elif BOXES.has(id.trim_suffix("_open")):
		var color = Color("b9803f") if id.begins_with("basic") else Color("8a4fd0")
		image.fill_rect(Rect2i(3, 14, 26, 18), color)
		image.fill_rect(Rect2i(3, 4 if id.ends_with("_open") else 10, 26, 6), color.lightened(0.25))
		image.fill_rect(Rect2i(13, 18, 6, 6), Color.GOLD)
		if id.ends_with("_open"):
			image.fill_rect(Rect2i(6, 11, 20, 4), Color("fff2a8"))
	elif id == "driftwood":
		image.fill_rect(Rect2i(3, 14, 26, 7), Color("8a6a48"))
		image.fill_rect(Rect2i(18, 8, 5, 7), Color("8a6a48"))
		image.fill_rect(Rect2i(6, 16, 14, 2), Color("b89a74"))
	elif id in ["fish_scale", "river_pearl"]:
		var color = Color("5fc9d8") if id == "fish_scale" else Color("f4ecff")
		for x in 32:
			for y in 32:
				if Vector2(x - 16, y - 16).length() <= 10.0:
					image.set_pixel(x, y, color)
		image.fill_rect(Rect2i(11, 11, 4, 4), Color.WHITE)
	elif id == "rusty_gear":
		image.fill_rect(Rect2i(8, 8, 16, 16), Color("a85a32"))
		for at in [Vector2i(13, 3), Vector2i(13, 24), Vector2i(3, 13), Vector2i(24, 13)]:
			image.fill_rect(Rect2i(at, Vector2i(6, 5)), Color("a85a32"))
		image.fill_rect(Rect2i(13, 13, 6, 6), Color("4a2410"))
	elif id == "test_wings":
		for i in 13:
			image.fill_rect(Rect2i(2 + i, 6 + i / 2, 1, 20 - i), Color.WHITE)
			image.fill_rect(Rect2i(29 - i, 6 + i / 2, 1, 20 - i), Color.WHITE)
	elif id == "world_lock":
		image.fill_rect(Rect2i(10, 4, 12, 4), Color("c9d2dc"))
		image.fill_rect(Rect2i(10, 8, 4, 7), Color("c9d2dc"))
		image.fill_rect(Rect2i(18, 8, 4, 7), Color("c9d2dc"))
		image.fill_rect(Rect2i(6, 14, 20, 15), Color("ffd23f"))
		image.fill_rect(Rect2i(14, 18, 4, 7), Color("5a3418"))
	elif id.begins_with("world_key_"):
		image.fill_rect(Rect2i(5, 9, 11, 11), Color("ffd23f"))
		image.fill_rect(Rect2i(8, 12, 5, 5), Color("5a3418"))
		image.fill_rect(Rect2i(15, 13, 14, 4), Color("ffd23f"))
		image.fill_rect(Rect2i(23, 17, 3, 5), Color("ffd23f"))
	elif is_fish(id):
		var color = Color.SILVER
		for env in FISH:
			if FISH[env].has(id):
				color = colors[env].lightened(0.2 * FISH[env].find(id))
		for x in 32:
			for y in 32:
				var body = Vector2((x - 18) / 11.0, (y - 16) / 7.0).length() <= 1.0
				var tail = x >= 2 and x <= 9 and absi(y - 16) <= 9 - x + 1
				if body or tail:
					image.set_pixel(x, y, color)
		image.fill_rect(Rect2i(23, 13, 3, 3), Color.BLACK)
	else:
		return null
	return ImageTexture.create_from_image(image)
