extends Control
# Staff powers: the STAFF button, the command box and every command.
# OFFLINE ONLY: when the game goes online, the SERVER must decide ranks and check every power.

const Items = preload("res://items.gd")
const Skills = preload("res://skills.gd")
const Blocks = preload("res://block_db.gd")
const UI = preload("res://ui_style.gd")

enum {PLAYER, MODERATOR, ADMIN, DEVELOPER}
const RANKS = ["player", "moderator", "admin", "developer"]
const TEST_RANK = DEVELOPER    # TEMPORARY: your rank. Set to PLAYER before releasing

# command -> [lowest rank, how to type it]
const COMMANDS = {
	"help": [MODERATOR, "help"],
	"fly": [MODERATOR, "fly"],
	"noclip": [MODERATOR, "noclip"],
	"god": [MODERATOR, "god"],
	"pickup": [MODERATOR, "pickup  (on / off)"],
	"invis": [MODERATOR, "invis  (online)"],
	"mod": [MODERATOR, "mod  (online mod tools)"],
	"give": [DEVELOPER, "give dirt_seed 50"],
	"gems": [DEVELOPER, "gems 5000  (negative removes)"],
	"level": [DEVELOPER, "level fishing 20"],
	"skills": [DEVELOPER, "skills max  /  skills reset"],
	"grow": [DEVELOPER, "grow  (trees and boxes ready)"],
	"tp": [DEVELOPER, "tp 50 24  (tile x y)"],
	"break": [DEVELOPER, "break  (1-hit breaking)"],
	"reach": [DEVELOPER, "reach  (unlimited reach)"],
	"catch": [DEVELOPER, "catch carp huge  /  catch river_pearl"],
	"debug": [DEVELOPER, "debug  (FPS and tile info)"],
	"reset": [DEVELOPER, "reset confirm  (new world)"],
	"rank": [DEVELOPER, "rank moderator  (test a rank)"],
}

var world
var rank = TEST_RANK
var applied_rank = TEST_RANK
var open_button: Button
var panel: PanelContainer
var box: LineEdit
var output: Label
var toggles = {}
var debug_label: Label

func _ready():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	open_button = make_button("STAFF", toggle_panel)
	open_button.position = Vector2(8, 8)
	open_button.visible = TEST_RANK >= MODERATOR
	add_child(open_button)

	panel = PanelContainer.new()
	panel.position = Vector2(8, 52)
	panel.custom_minimum_size.x = 340
	panel.visible = false
	add_child(panel)
	var list = VBoxContainer.new()
	panel.add_child(list)
	var row = HBoxContainer.new()
	list.add_child(row)
	for id in ["fly", "noclip", "god", "pickup"]:
		var button = make_button("", run.bind(id))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
		toggles[id] = button
	var extra = HBoxContainer.new()
	list.add_child(extra)
	for id in ["invis", "mod"]:
		var button = make_button("Invisible" if id == "invis" else "Mod Tools", run.bind(id))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		extra.add_child(button)
	box = LineEdit.new()
	box.placeholder_text = "Command (try: help)"
	box.text_submitted.connect(submit)
	list.add_child(box)
	var view = ScrollContainer.new()
	view.custom_minimum_size.y = 120
	view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(view)
	output = Label.new()
	output.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	output.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.add_child(output)

	debug_label = Label.new()
	debug_label.position = Vector2(100, 14)
	debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	debug_label.visible = false
	add_child(debug_label)
	update_toggles()

func make_button(text, action):
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 34
	button.pressed.connect(action)
	return button

func player():
	return world.get_node("Player")

func typing():
	return box.has_focus()

func toggle_panel():
	panel.visible = not panel.visible
	if not panel.visible:
		box.release_focus()

# The / key opens the panel and starts typing
func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_SLASH and rank >= MODERATOR:
		panel.visible = true
		box.grab_focus()
		get_viewport().set_input_as_handled()

func submit(text):
	box.clear()
	box.release_focus()
	run(text)

func say(text):
	output.text = text

func update_toggles():
	for id in toggles:
		var on = not Net.social.pickup_off if id == "pickup" else player().get(id)
		toggles[id].text = "%s: %s" % [id.capitalize(), "ON" if on else "off"]
		toggles[id].disabled = rank < MODERATOR

func run(text):
	var args = Array(text.strip_edges().trim_prefix("/").to_lower().split(" ", false))
	if args.is_empty():
		return
	var command = args.pop_front()
	if not COMMANDS.has(command):
		say("Unknown command. Try: help")
		return
	# "rank" checks your real rank, so you can always switch back
	var allowed = TEST_RANK if command == "rank" and Save.online_world.is_empty() else rank
	if allowed < COMMANDS[command][0]:
		say("Your rank can't use this")
		return
	if Save.account:
		if command in ["give", "gems", "level", "skills"]:
			Net.bags.send("dev", {"command": command, "args": args})
			say("Sent to the server")
			return
		if command in ["catch", "grow", "reset"]:
			say("Offline only")
			return
	print("STAFF %s: %s" % [RANKS[rank], text])
	call("do_" + command, args)
	update_toggles()

# ---------- MODERATOR AND UP ----------

func do_help(_args):
	var lines = []
	for command in COMMANDS:
		if rank >= COMMANDS[command][0]:
			lines.append(COMMANDS[command][1])
	say("\n".join(lines))

func do_fly(_args):
	if player().noclip:
		say("Turn noclip off first")
		return
	player().fly = not player().fly
	player().velocity = Vector2.ZERO
	say("Fly " + ("on: jump = up, S / Down = down" if player().fly else "off"))

func do_noclip(_args):
	if player().noclip and player().inside_block():
		say("Move out of the block first")
		return
	player().noclip = not player().noclip
	player().velocity = Vector2.ZERO
	say("Noclip " + ("on" if player().noclip else "off"))

func do_god(_args):
	player().god = not player().god
	if player().god:
		player().health = player().MAX_HEALTH
		player().update_health_bar()
	say("God mode " + ("on" if player().god else "off"))

func do_invis(_args):
	if Save.online_world.is_empty():
		say("Invisibility works online")
		return
	Net.social.send("invis")

func do_mod(_args):
	if Save.online_world.is_empty():
		say("Mod tools work online")
		return
	panel.visible = false
	Net.social.send("tools")

# Offline you keep the test rank. Online only server.cfg counts
func sync_rank():
	var wanted = TEST_RANK if Save.online_world.is_empty() else Net.social.my_rank
	if wanted == applied_rank:
		return
	applied_rank = wanted
	rank = wanted
	open_button.visible = rank >= MODERATOR
	if rank < DEVELOPER:
		world.instant_break = false
		world.far_reach = false
		debug_label.visible = false
	if rank < MODERATOR:
		panel.visible = false
		Net.social.pickup_off = false
		player().fly = false
		player().noclip = false
		player().god = false
	update_toggles()

func do_pickup(_args):
	Net.social.pickup_off = not Net.social.pickup_off
	say("Item pickup " + ("off: drops stay on the ground" if Net.social.pickup_off else "on"))

# ---------- DEVELOPER ----------

func can_give(id):
	if id.ends_with("_seed"):
		return Blocks.farmable(id.trim_suffix("_seed"))
	if Blocks.has(id):
		return id not in ["bedrock", "door"]
	return Items.is_bait(id) or Items.is_fish(id) or Items.MATERIALS.has(id) \
		or Items.WEARABLE.has(id) or Items.BOXES.has(id) or id in ["door_mover", "diamond_block"] \
		or world.weather.WEATHERS.has(id)

func do_give(args):
	var amount = 1
	if args.size() > 1 and args[-1].is_valid_int():
		amount = int(args.pop_back())
	var id = "_".join(PackedStringArray(args))     # "dirt seed" works too
	if not can_give(id) or amount <= 0:
		say("Example: give dirt_seed 50")
		return
	var added = Save.add_item(id, amount)
	world.hud.refresh()
	say("Added %d %s" % [added, Items.title(id)])

func do_gems(args):
	if args.size() != 1 or not args[0].is_valid_int():
		say("Example: gems 5000")
		return
	Save.add_gems(max(int(args[0]), -Save.gems))
	world.hud.refresh()
	say("Gems: %d" % Save.gems)

func do_level(args):
	if args.size() != 2 or args[0] not in ["farming", "fishing"] or not args[1].is_valid_int():
		say("Example: level fishing 20")
		return
	var level = clampi(int(args[1]), 1, Skills.MAX_LEVEL[args[0]])
	var total = 0
	for n in range(1, level):
		total += 50 + 10 * n
	Save.add_xp(args[0], total - int(Save.xp.get(args[0], 0)))
	say("%s level is now %d" % [args[0].capitalize(), level])

func do_skills(args):
	if args == ["reset"]:
		Save.skills.clear()
		Save.xp.erase("farming_spent")     # gives the spent XP back
		Save.changed()
	elif args == ["max"]:
		var all = Skills.fishing_list()
		for id in Skills.FARMING:
			all.append(Skills.FARMING[id].merged({"id": id}))
		for skill in all:
			while Skills.rank(skill.id) < skill.max:
				Save.raise_skill(skill.id)
	else:
		say("Use: skills max  or  skills reset")
		return
	world.hud.refresh()
	say("Skills " + args[0] + " done")

func do_grow(_args):
	for cell in world.farm.trees:
		world.farm.trees[cell].start = 0
	for cell in world.boxes.placed:
		world.boxes.placed[cell].ready_at = 0
	Save.changed()
	say("All trees and tackle boxes are ready")

func do_tp(args):
	if args.size() != 2 or not args[0].is_valid_int() or not args[1].is_valid_int():
		say("Example: tp 50 24")
		return
	if world.fishing.busy():
		say("Stop fishing first")
		return
	var cell = Vector2i(clampi(int(args[0]), 0, world.WIDTH - 1), clampi(int(args[1]), 0, world.HEIGHT - 1))
	var before = player().position
	player().position = world.ground.map_to_local(cell)
	if not player().noclip and player().inside_block():
		player().position = before
		say("That spot is inside a block")
		return
	player().velocity = Vector2.ZERO
	player().get_node("Camera2D").reset_smoothing()
	say("Teleported to %d %d" % [cell.x, cell.y])

func do_break(_args):
	world.instant_break = not world.instant_break
	say("1-hit breaking " + ("on" if world.instant_break else "off"))

func do_reach(_args):
	world.far_reach = not world.far_reach
	say("Unlimited reach " + ("on" if world.far_reach else "off"))

func do_catch(args):
	if world.fishing.busy():
		say("Stop fishing first")
		return
	var id = args[0] if args.size() > 0 else ""
	var size = args[1] if args.size() > 1 else "medium"
	world.fishing.bait = "worm_bait"
	if Items.MATERIALS.has(id):
		world.fishing.env = "normal"
		world.fishing.catch = world.fishing.make_material(id)
	else:
		var env = ""
		for place in Items.FISH:
			if Items.FISH[place].has(id):
				env = place
		if env == "" or not Items.SIZES.has(size):
			say("Example: catch carp huge")
			return
		world.fishing.env = env
		world.fishing.catch = world.fishing.make_fish(env, id, size)
	world.fishing.land()
	say("Caught " + Items.title(id))

func do_debug(_args):
	debug_label.visible = not debug_label.visible
	say("Debug overlay " + ("on" if debug_label.visible else "off"))

func do_reset(args):
	if args != ["confirm"]:
		say("This erases the world, its trees, drops and placed boxes. Type: reset confirm")
		return
	if not Save.delete_world():
		say("Could not reset the world")
		return
	get_tree().reload_current_scene.call_deferred()

func do_rank(args):
	if args.size() != 1 or not RANKS.has(args[0]):
		say("Ranks: " + ", ".join(RANKS))
		return
	rank = RANKS.find(args[0])
	if rank < DEVELOPER:
		world.instant_break = false
		world.far_reach = false
		debug_label.visible = false
	if rank < MODERATOR:
		if player().noclip and player().inside_block():
			player().position = world.spawn_point()
		player().fly = false
		player().noclip = false
		player().god = false
		Net.social.pickup_off = false
	say("Now acting as " + args[0])

func _process(_delta):
	sync_rank()
	if panel.visible:     # pickup can also be switched from chat or Mod Tools
		update_toggles()
	if Save.online_world.is_empty():      # offline: preview your title ("rank moderator")
		player().set_title(player().ign, rank)
	if debug_label.visible:
		var cell = world.ground.local_to_map(world.get_global_mouse_position())
		var found = []
		for layer in [world.ground, world.decoration, world.background]:
			var block = world.block_at(layer, cell)
			if block != "":
				found.append(block)
		debug_label.text = "FPS %d   tile %d %d   %s" % [Engine.get_frames_per_second(),
			cell.x, cell.y, ", ".join(found)]
