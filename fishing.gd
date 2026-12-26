extends Node2D
# Casting, waiting, the bite and the catch. The minigame itself is in reel.gd

const Items = preload("res://items.gd")
const Skills = preload("res://skills.gd")
const TEST_ALL_SIZES = true     # TEMPORARY: large and huge fish without the skills. Set false to test them
const CAST_REACH = 3
const MAX_BITE_CHANCE = 0.95

var world
var state = "idle"              # idle, wait, game, result, popup
var timer = 0.0
var cell = Vector2i.ZERO
var env = ""
var bait = ""
var start_position = Vector2.ZERO
var start_health = 0
var catch = {}                  # species, size, weight, value (or a material)

var reel                        # reel.gd, filled in by world.gd
var waiting = false             # online: waiting for the server's result

func player():
	return world.get_node("Player")

# True from the cast until the catch window closes: you can't move
func busy():
	return state != "idle"

# True while the line is out: punching stops it
func active():
	return state in ["wait", "game"]

func try_cast(target):
	if busy():
		return
	var water = world.water_at(target)
	if water == "":
		world.hud.toast("Tap water to cast")
		return
	var target_env = Items.WATER_ENV[water]
	var here = world.ground.local_to_map(player().position)
	var gap = (target - here).abs()
	if gap.x > CAST_REACH or gap.y > CAST_REACH:
		world.hud.toast("Too far. Stand within %d tiles" % CAST_REACH)
	elif not world.unlocked_environments().has(target_env):
		world.hud.toast("You have not unlocked this water")
	elif not Items.RODS.has(Save.equipped.get("hand", "")):
		world.hud.toast("Equip a fishing rod first")
	elif world.hud.selected_item() != "worm_bait" and world.hud.selected_item() != target_env + "_bait":
		world.hud.toast("That bait does not work here")
	elif not player().is_on_floor():
		world.hud.toast("Stand still to cast")
	else:
		cell = target
		env = target_env
		bait = world.hud.selected_item()
		timer = bite_time()
		start_position = player().position
		start_health = player().health
		state = "wait"
		player().get_node("Sprite2D").flip_h = world.ground.map_to_local(cell).x < player().position.x

func bait_stats():
	return Items.WORM if bait == "worm_bait" else Items.SPECIAL

func rod_stats():
	return Items.RODS[Save.equipped.get("hand", "")]

# Seconds until the next bite check
func bite_time():
	var wait = bait_stats().wait
	return randf_range(wait[0], wait[1]) * rod_stats().wait

func bite_chance():
	return min(bait_stats().chance + rod_stats().chance, MAX_BITE_CHANCE)

func cancel(message = ""):
	state = "idle"
	reel.close()
	waiting = false
	queue_redraw()
	if message != "":
		world.hud.toast(message)

# Things outside your control that end fishing (getting hurt, respawning)
func interrupted():
	return player().position.distance_to(start_position) > 4.0 \
		or player().health < start_health or player().is_dead \
		or world.water_at(cell) == ""

func _process(delta):
	if state == "idle":
		return
	if state in ["wait", "game"] and interrupted():
		cancel("Fishing interrupted")
		return
	queue_redraw()
	if state == "wait":
		timer -= delta
		if timer <= 0.0:
			if Save.account or randf() < bite_chance():
				bite()
			else:
				timer = bite_time()     # no bite yet, you keep your bait

# The bait is used here, win or lose. The minigame starts right away
func bite():
	if Save.account:
		timer = bite_time()
		Net.bags.send("bite", {"cell": cell, "bait": bait})
		return
	if not Save.remove_item(bait):
		cancel("No bait left")
		return
	world.hud.refresh()
	world.hud.close_menu()
	world.hud.close_window()
	if randf() < Items.MATERIAL_CHANCE:
		catch = make_material(pick_material())
	else:
		var size = pick_size()
		catch = make_fish(env, pick_species(), size)
	state = "game"
	reel.start()

# materials swim like a medium fish
func make_material(id):
	return {"species": id, "size": "medium", "material": true,
		"base": Items.MATERIAL_GEMS * Items.ENV_VALUE[env] * bait_stats().value}

# base = what it is worth before how well you play (see fish_value)
func make_fish(place, species, size):
	var info = Items.SIZES[size]
	var weight = snappedf(randf_range(info.weight[0], info.weight[1]), 0.1)
	var heaviness = inverse_lerp(info.weight[0], info.weight[1], weight)
	var tier = Items.SPECIES[Items.FISH[place].find(species)]
	var base = info.gems * Items.ENV_VALUE[place] * tier.value * bait_stats().value \
		* lerpf(Items.WEIGHT_VALUE[0], Items.WEIGHT_VALUE[1], heaviness)
	return {"species": species, "size": size, "weight": weight, "base": base, "value": 0}

func pick_species():
	var total = 0
	for tier in Items.SPECIES:
		total += tier.chance
	var roll = randi() % total
	for i in Items.SPECIES.size():
		roll -= Items.SPECIES[i].chance
		if roll < 0:
			return Items.FISH[env][i]
	return Items.FISH[env][0]

# Extra value for playing well: 0.2 = +20%
func play_bonus(best_combo, hits):
	return (Items.FLAWLESS_BONUS if hits == 0 else 0.0) + (best_combo - 1.0) * Items.COMBO_BONUS

# Gems from one pickup in the minigame
func pickup_gems():
	return max(2, ceili(catch.base * Items.PICKUP_SHARE))

func pick_material():
	var total = 0
	for id in Items.MATERIALS:
		total += Items.MATERIALS[id]
	var roll = randi() % total
	for id in Items.MATERIALS:
		roll -= Items.MATERIALS[id]
		if roll < 0:
			return id
	return Items.MATERIALS.keys()[0]

func pick_size():
	var sizes = ["small", "medium"]
	for size in ["large", "huge"]:
		if TEST_ALL_SIZES or Skills.rank(size + "_" + env) > 0:
			sizes.append(size)
	var chances = bait_stats().sizes
	var total = 0
	for size in sizes:
		total += chances[size]
	var roll = randi() % total
	for size in sizes:
		roll -= chances[size]
		if roll < 0:
			return size
	return "small"

# The fish goes straight into your inventory, so closing the game can't lose it
func secure(bonus_gems = 0, best_combo = 1.0, hits = 1):
	state = "result"
	if Save.account:
		waiting = true
		catch.merge({"stored": true, "xp": 0, "bonus": 0.0, "value": 0, "bonus_gems": 0}, true)
		Net.bags.send("land", {"gems": bonus_gems, "combo": best_combo, "hits": hits})
		return
	settle(bonus_gems, best_combo, hits)
	world.gain_xp("fishing", catch.xp)
	world.hud.refresh()

# What the catch gives. Also used by the server
func settle(bonus_gems, best_combo, hits):
	catch.stored = Save.add_item(catch.species) > 0     # fish or material
	catch.xp = ceili(Items.SIZES[catch.size].xp * Items.ENV_VALUE[env])
	if catch.get("material", false):
		bonus_gems += ceili(catch.base)     # materials can't be sold, so they come with gems
	else:
		catch.bonus = play_bonus(best_combo, hits)
		catch.value = max(1, Skills.sale_value(catch.base * (1.0 + catch.bonus), env))
	catch.bonus_gems = bonus_gems
	Save.add_gems(bonus_gems)

func show_result():
	state = "popup"
	world.hud.show_catch(catch)
	queue_redraw()

func land():
	secure()
	show_result()

func keep():
	state = "idle"

func sell():
	if state == "popup" and not catch.get("material", false) \
			and (not catch.stored or Save.remove_item(catch.species)):
		Save.tell("sell", {})
		Save.add_gems(catch.value)
		world.hud.refresh()
	state = "idle"

# The fishing line and bobber
func _draw():
	if state not in ["wait", "game"]:
		return
	var side = -1.0 if player().get_node("Sprite2D").flip_h else 1.0
	var tip = player().rod_tip(side)
	var bobber = world.ground.map_to_local(cell) + Vector2(0, -12)
	if state == "wait":
		bobber.y += sin(Time.get_ticks_msec() / 250.0) * 2.0
	else:
		bobber.y += 5.0
	if not player().showing_fishing:    # the fishing art has its own rod
		draw_line(player().position + Vector2(5 * side, 2), tip, Color("c9a15a"), 2.0)
	draw_line(tip, bobber, Color(1, 1, 1, 0.9), 1.0)
	draw_circle(bobber, 3.0, Color("e5484d"))
