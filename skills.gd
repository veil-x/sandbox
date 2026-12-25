extends RefCounted
# Levels, XP costs and skill trees. Change level and skill numbers here.

const Items = preload("res://items.gd")

const MAX_LEVEL = {"character": 125, "farming": 60, "fishing": 60}
# Farming XP for breaking a block, by rarity: [lowest rarity, least XP, most XP]
# Checked from the top down, so keep the highest rarity first
const BLOCK_XP = [
	[20, 13, 16],     # high rarity
	[10, 9, 11],      # mid rarity
	[1, 5, 7],        # low rarity
]
const HARVEST_XP = 5
const PER_LEVEL = 0.02          # the "+2%" skills

const FARMING = {
	"seed_saver": {"name": "Seed Drop", "max": 5, "text": "+2% seed chance on harvest"},
	"extra_harvest": {"name": "Block Drop", "max": 5, "text": "+2% extra block chance on harvest"},
	"grow_time": {"name": "Grow Time", "max": 5, "text": "Your new trees grow 2% sooner"},
	"deep_pockets": {"name": "Deep Pockets", "max": 6, "text": "+50 max stack"},
	"exp_boost": {"name": "EXP Boost", "max": 5, "text": "+2% farming XP"},
}
# Farming XP to learn level 1, 2, 3, 4, 5, 6 of any farming skill
const FARMING_COSTS = [500, 1500, 3000, 6000, 10000, 15000]

static func block_xp(rarity):
	for band in BLOCK_XP:
		if rarity >= band[0]:
			return randi_range(band[1], band[2])
	return 0

static func level_info(track):
	var left = int(Save.xp.get(track, 0))
	var level = 1
	while level < MAX_LEVEL[track] and left >= 50 + 10 * level:
		left -= 50 + 10 * level
		level += 1
	var full = level >= MAX_LEVEL[track]
	return {"level": level, "xp": left, "need": 0 if full else 50 + 10 * level}

# Gives XP (also to the character level). Returns the level up message, or ""
static func gain(track, amount):
	var before = [level_info(track).level, level_info("character").level]
	if track == "farming":      # EXP Boost. The part below 1 XP becomes a chance
		var exact = amount * (1.0 + bonus("exp_boost"))
		amount = int(exact) + (1 if randf() < exact - int(exact) else 0)
	Save.add_xp(track, amount)
	var messages = []
	var after = level_info(track).level
	if after > before[0]:
		var point = " +%d skill point" % (after - before[0]) if track == "fishing" else ""
		messages.append("%s level %d!%s" % [track.capitalize(), after, point])
	var character = level_info("character").level
	if character > before[1]:
		messages.append("Character level %d!" % character)
	return "  ".join(messages)

static func rank(id):
	var saved = int(Save.skills.get(id, 0))
	# farming skills used to go to 10: anything above the new max counts as max
	return min(saved, FARMING[id].max) if FARMING.has(id) else saved

# Farming XP for the next level of a skill (0 = already maxed, or a fishing skill)
static func xp_cost(id):
	if not FARMING.has(id) or rank(id) >= FARMING[id].max:
		return 0
	return FARMING_COSTS[rank(id)]

# Farming XP you can still spend. Spending it never lowers your level
static func spendable_xp():
	return max(int(Save.xp.get("farming", 0)) - int(Save.xp.get("farming_spent", 0)), 0)

static func bonus(id):
	return rank(id) * PER_LEVEL

# The fishing tree in the order it must be bought
static func fishing_list():
	var list = []
	for env in Items.ENVIRONMENTS:
		var place = env.capitalize()
		if env != "normal":
			list.append({"id": "water_" + env, "name": place + " Water", "max": 1, "text": "Fish in this water"})
		list.append({"id": "large_" + env, "name": place + " Large Catch", "max": 1, "text": "Large fish appear"})
		list.append({"id": "bonus_" + env, "name": place + " Gem Bonus", "max": 5, "text": "+2% sale value"})
		list.append({"id": "huge_" + env, "name": place + " Huge Catch", "max": 1, "text": "Huge fish appear"})
	return list

# Fishing skills still use skill points (on hold)
static func fishing_points():
	var spent = 0
	for skill in fishing_list():
		spent += rank(skill.id)
	return level_info("fishing").level - 1 - spent

# False while an earlier fishing skill is not maxed
static func is_open(id):
	if FARMING.has(id):
		return true
	for skill in fishing_list():
		if skill.id == id:
			return true
		if rank(skill.id) < skill.max:
			return false
	return false

static func can_afford(id):
	if FARMING.has(id):
		return spendable_xp() >= xp_cost(id)
	return fishing_points() > 0

static func buy(id, max_rank):
	if rank(id) >= max_rank or not is_open(id) or not can_afford(id):
		return false
	if FARMING.has(id):
		Save.spend_xp("farming", xp_cost(id))
	Save.raise_skill(id)
	return true

static func environments():
	return Items.ENVIRONMENTS.filter(func(env): return env == "normal" or rank("water_" + env) > 0)

# Gem Bonus. The part below 1 gem becomes a chance, so +2% stays +2% on cheap fish
static func sale_value(base, env):
	var exact = base * (1.0 + bonus("bonus_" + env))
	return int(exact) + (1 if randf() < exact - int(exact) else 0)
