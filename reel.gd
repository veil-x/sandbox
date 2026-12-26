extends CanvasLayer
# The full-screen reeling minigame: steer the hook, stay on the fish, dodge hazards.
# fishing.gd starts it. Change the numbers below to tune it.

const Items = preload("res://items.gd")
const UI = preload("res://ui_style.gd")

const INTRO_TIME = 2.5        # "GET READY!"
const WIPE_TIME = 0.4         # water rising over the world
const RESULT_TIME = 1.6       # "CAUGHT!" before the popup
const TIME_LIMIT = 20.0
const GAIN = 0.17             # progress per second on the fish
const LOSS = 0.07             # progress per second off the fish
const COMBO_STEP = 1.5        # seconds on the fish for each +0.1 combo
const MAX_COMBO = 2.0
const ROD_GRIP = 50.0         # extra catch radius = rod bite chance x this
const WILD_AT = 0.5           # progress where jellyfish start and the fish speeds up
const RAIN_AT = 0.75
const RAIN_CHANCE = 0.5
const RAIN_WARNING = 1.8
const RAIN_TIME = 4.0
const JELLY_STUN = 0.8
const JELLY_LOSS = 0.12
const PICKUP_EVERY = [3.0, 5.0]
const PERK_TIME = 5.0
const MAX_GEM_PICKUPS = 2     # gems are paid only if you land the fish
const HOOK_RADIUS = 14.0
const PERKS = {"gem": ["GEMS", Color("5fe0ff")], "slow": ["SLOW FISH", Color("c59bff")],
	"glow": ["BIG NET", Color("ffe45c")]}
const TRAITS = {"calm": "Swims gently.", "skittish": "Spooks easily and turns fast!",
	"slippery": "Dashes out of your net!"}

var world
var fishing
var screen: Control
var give_up_button: Button
var phase = ""                # "", intro, play, result
var clock = 0.0               # time in this phase
var time_left = TIME_LIMIT
var progress = 0.0
var trait_id = "calm"
var hook = Vector2.ZERO
var fish = Vector2.ZERO
var target = Vector2.ZERO
var radius = 36.0
var turn_timer = 0.0
var dash_timer = 0.0
var on_time = 0.0
var combo = 1.0
var best_combo = 1.0
var hits = 0
var stun = 0.0
var slow = 0.0
var glow = 0.0
var gems = 0
var gem_drops = 0
var wild = false
var rain_done = false
var rain_time = 0.0
var bottle_timer = 0.0
var pickup_timer = 0.0
var jelly_timer = 0.0
var things = []               # {"kind", "at", "speed"}
var message = ""
var message_time = 0.0

func _ready():
	layer = 5
	screen = Control.new()
	screen.theme = UI.theme()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.draw.connect(draw_screen)
	add_child(screen)
	give_up_button = Button.new()
	give_up_button.text = "Give up"
	give_up_button.focus_mode = Control.FOCUS_NONE
	give_up_button.position = Vector2(12, 12)
	give_up_button.pressed.connect(func(): fishing.cancel("You let it go"))
	screen.add_child(give_up_button)
	visible = false

# The water you play in
func field():
	var size = screen.get_viewport_rect().size
	return Rect2(30, 110, size.x - 60, size.y - 150)

func random_point():
	var area = field()
	return area.position + Vector2(randf() * area.size.x, randf() * area.size.y)

func start():
	var size = Items.SIZES[fishing.catch.size]
	trait_id = "calm"
	if not fishing.catch.get("material", false) and fishing.catch.size != "small":
		trait_id = ["skittish", "slippery"].pick_random()
	radius = size.radius + fishing.rod_stats().chance * ROD_GRIP
	phase = "intro"
	clock = 0.0
	time_left = TIME_LIMIT
	progress = 0.0
	on_time = 0.0
	combo = 1.0
	best_combo = 1.0
	hits = 0
	stun = 0.0
	slow = 0.0
	glow = 0.0
	gems = 0
	gem_drops = 0
	wild = false
	rain_done = false
	rain_time = 0.0
	message_time = 0.0
	things.clear()
	hook = field().get_center()
	fish = hook + Vector2(150 * [-1, 1].pick_random(), 0)
	target = random_point()
	turn_timer = size.turn
	dash_timer = 2.0
	pickup_timer = randf_range(PICKUP_EVERY[0], PICKUP_EVERY[1])
	jelly_timer = 0.0
	give_up_button.visible = true
	visible = true

func close():
	phase = ""
	visible = false

# Mouse: the hook follows the cursor. Touch: drag anywhere, the hook moves with your finger
func _input(event):
	if phase == "":
		return
	if event is InputEventKey:
		if event.pressed and event.keycode == KEY_ESCAPE and phase != "result":
			fishing.cancel("You let it go")
		get_viewport().set_input_as_handled()     # no inventory or menu keys meanwhile
		return
	if stun > 0.0:
		return
	var touch = DisplayServer.is_touchscreen_available()
	if touch and event is InputEventScreenDrag:
		hook += event.relative
	elif not touch and event is InputEventMouseMotion:
		hook = event.position
	hook = hook.clamp(field().position, field().end)

func _process(delta):
	if phase == "":
		return
	clock += delta
	if phase == "intro" and clock >= INTRO_TIME:
		phase = "play"
		clock = 0.0
	elif phase == "play":
		step(delta)
	elif phase == "result" and clock >= RESULT_TIME and not fishing.waiting:
		close()
		fishing.show_result()
	screen.queue_redraw()

func say(text):
	message = text
	message_time = 1.6

func on_fish():
	var reach = radius * (1.6 if glow > 0.0 else 1.0)
	return stun <= 0.0 and hook.distance_to(fish) <= reach

func step(delta):
	time_left -= delta
	stun -= delta
	slow -= delta
	glow -= delta
	message_time -= delta
	move_fish(delta)
	if on_fish():
		on_time += delta
		combo = min(1.0 + floor(on_time / COMBO_STEP) * 0.1, MAX_COMBO)
		best_combo = max(best_combo, combo)
		progress += GAIN * combo * delta
	else:
		on_time = 0.0
		combo = 1.0
		progress -= LOSS * delta
	progress = clamp(progress, 0.0, 1.0)
	if not wild and progress >= WILD_AT:
		wild = true
		say("IT'S GETTING WILD!")
	if not rain_done and progress >= RAIN_AT:
		rain_done = true
		if randf() < RAIN_CHANCE:
			rain_time = RAIN_WARNING + RAIN_TIME
			bottle_timer = 0.0
	spawn(delta)
	move_things(delta)
	if phase != "play":       # a bottle ended it
		return
	if progress >= 1.0:
		win()
	elif time_left <= 0.0:
		fishing.cancel("Time's up! The fish escaped")

func move_fish(delta):
	var size = Items.SIZES[fishing.catch.size]
	var speed = size.speed * (1.2 if wild else 1.0) * (0.5 if slow > 0.0 else 1.0)
	turn_timer -= delta
	dash_timer -= delta
	if trait_id == "calm":
		speed *= 0.8
	elif trait_id == "skittish":
		turn_timer -= delta      # changes its mind twice as often
	elif on_time > 0.8 and dash_timer <= -1.0:     # slippery: bolts from the hook
		dash_timer = 0.35
		target = (fish + (fish - hook).normalized().rotated(randf_range(-0.8, 0.8)) * 250.0) \
			.clamp(field().position, field().end)
	if trait_id == "slippery" and dash_timer > 0.0:
		speed *= 2.4
	elif turn_timer <= 0.0 or fish.distance_to(target) < 4.0:
		target = random_point()
		turn_timer = size.turn * randf_range(0.6, 1.4)
	fish = fish.move_toward(target, speed * delta)

func add_thing(kind, at, speed):
	things.append({"kind": kind, "at": at, "speed": speed})

func spawn(delta):
	var area = field()
	pickup_timer -= delta
	if pickup_timer <= 0.0:
		pickup_timer = randf_range(PICKUP_EVERY[0], PICKUP_EVERY[1])
		var kind = PERKS.keys().pick_random()
		if kind == "gem":
			if gem_drops >= MAX_GEM_PICKUPS:
				kind = "slow"
			else:
				gem_drops += 1
		add_thing(kind, random_point(), Vector2(0, -12))
	jelly_timer -= delta
	if wild and jelly_timer <= 0.0:
		jelly_timer = 1.8
		var side = [-1, 1].pick_random()
		var x = area.position.x if side > 0 else area.end.x
		add_thing("jelly", Vector2(x, random_point().y), Vector2(70 * side, 0))
	if rain_time > 0.0:
		rain_time -= delta
		bottle_timer -= delta
		if rain_time < RAIN_TIME and bottle_timer <= 0.0:
			bottle_timer = 0.35
			add_thing("bottle", Vector2(random_point().x, area.position.y), Vector2(0, 230))

func move_things(delta):
	var keep = []
	for thing in things:
		thing.at += thing.speed * delta
		if not field().grow(20).has_point(thing.at):
			continue
		if thing.at.distance_to(hook) > HOOK_RADIUS + 14.0:
			keep.append(thing)
		elif thing.kind == "bottle":
			fishing.cancel("You hit a bottle! The fish escaped")
			return
		elif thing.kind == "jelly":
			hits += 1
			stun = JELLY_STUN
			on_time = 0.0
			progress = max(progress - JELLY_LOSS, 0.0)
			say("STUNG!")
		else:
			say(PERKS[thing.kind][0])
			if thing.kind == "gem":
				gems += fishing.pickup_gems()
				say("+%d GEMS" % fishing.pickup_gems())
			elif thing.kind == "slow":
				slow = PERK_TIME
			else:
				glow = PERK_TIME
	things = keep

# The catch is saved right away, so closing the game during "CAUGHT!" can't lose it
func win():
	phase = "result"
	clock = 0.0
	give_up_button.visible = false
	fishing.secure(gems, best_combo, hits)

# ---------- DRAWING ----------

func text(value, y, size, color, x = 0.0, width = -1.0):
	var font = ThemeDB.fallback_font
	if width < 0:
		width = screen.size.x
	screen.draw_string_outline(font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_CENTER, width, size, 6, UI.BORDER)
	screen.draw_string(font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_CENTER, width, size, color)

func draw_screen():
	var size = screen.size
	var top = Color("5fc4ee")
	var bottom = Color("08245a")
	if phase == "intro" and clock < WIPE_TIME:
		var y = size.y * (1.0 - clock / WIPE_TIME)
		screen.draw_rect(Rect2(0, y, size.x, size.y - y), Color("2f8fe0"))
		return
	screen.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		PackedColorArray([top, top, bottom, bottom]))
	var seconds = Time.get_ticks_msec() / 1000.0
	for i in 30:      # bubbles
		var at = Vector2(fmod(i * 197.0, size.x), size.y - fmod(seconds * (20 + i % 5 * 8) + i * 83.0, size.y))
		screen.draw_arc(at, 2 + i % 4, 0, TAU, 12, Color(1, 1, 1, 0.35), 1.5)
	draw_things()
	draw_fish_and_hook()
	draw_bars()
	var middle = size.y / 2.0
	if phase == "intro":
		text("GET READY!", middle - 60, 36, Color.WHITE)
		text("You have %d seconds. Keep the hook on the fish. Hit a bottle and it's over!" % TIME_LIMIT,
			middle + 60, 16, UI.YELLOW)
		text("This one is %s: %s" % [trait_id.to_upper(), TRAITS[trait_id]], middle + 88, 15, Color("9fe3f5"))
	elif phase == "result":
		text("CAUGHT!", middle - 50, 48, UI.GREEN)
		text(Items.title(fishing.catch.species), middle, 20, UI.YELLOW)
		text("Best combo x%.1f%s" % [best_combo, "  -  FLAWLESS, no hits!" if hits == 0 else ""],
			middle + 30, 16, Color.WHITE)
	else:
		if rain_time > RAIN_TIME:
			text("BOTTLE RAIN! DODGE THE BOTTLES!", 150, 22, Color("ff7a5c"))
		elif message_time > 0.0:
			text(message, 150, 20, UI.YELLOW)
		var how = "Drag anywhere to steer" if DisplayServer.is_touchscreen_available() else "Move the mouse to steer  -  Esc to give up"
		text(how + "  -  avoid jellyfish and bottles", size.y - 14, 13, Color.WHITE)

func draw_bars():
	var width = min(520.0, screen.size.x - 240.0)
	var x = (screen.size.x - width) / 2.0
	var label = "Reeling in: %s (%s)" % [Items.title(fishing.catch.species), trait_id.capitalize()]
	text(label, 30, 16, Color.WHITE)
	screen.draw_style_box(UI.box(UI.BORDER, UI.SLOT, 8), Rect2(x, 40, width, 24))
	if progress > 0.0:
		screen.draw_rect(Rect2(x + 4, 44, (width - 8) * progress, 16), UI.GREEN)
	screen.draw_rect(Rect2(x, 72, width * clamp(time_left / TIME_LIMIT, 0.0, 1.0), 5), UI.YELLOW)
	text("%ds" % ceili(time_left), 80, 15, UI.YELLOW, x + width + 8, 50)
	var active = []
	if slow > 0.0:
		active.append("SLOW %ds" % ceili(slow))
	if glow > 0.0:
		active.append("BIG NET %ds" % ceili(glow))
	text("   ".join(active), 98, 13, Color("9fe3f5"))

func draw_fish_and_hook():
	var picture = world.hud.sprite(fishing.catch.species)
	var width = 48.0 if target.x >= fish.x else -48.0     # face where it swims
	screen.draw_set_transform(fish, 0.0, Vector2(sign(width), 1))
	screen.draw_texture_rect(picture, Rect2(-24, -24, 48, 48), false)
	screen.draw_set_transform(Vector2.ZERO)
	var reach = radius * (1.6 if glow > 0.0 else 1.0)
	var color = UI.GREEN if on_fish() else Color.WHITE
	if stun > 0.0:
		color = Color("ff5c5c")
	screen.draw_circle(hook, reach, Color(color, 0.18))
	screen.draw_arc(hook, reach, 0, TAU, 40, Color(color, 0.6), 2.0)
	screen.draw_line(hook + Vector2(-14, -18), hook + Vector2(2, -4), Color("c9d2dc"), 4.0)
	screen.draw_arc(hook + Vector2(2, 7), 11.0, -PI / 2, PI, 24, Color("c9d2dc"), 4.0)
	screen.draw_arc(hook + Vector2(-17, -21), 4.0, 0, TAU, 12, Color("c9d2dc"), 2.0)
	if combo > 1.0:
		text("x%.1f" % combo, hook.y - reach - 4, 15, UI.YELLOW, hook.x - 40, 80)

func draw_things():
	for thing in things:
		var at = thing.at
		if thing.kind == "jelly":
			screen.draw_circle(at, 13, Color(1, 0.85, 0.95, 0.9))
			for i in 3:
				screen.draw_line(at + Vector2(-8 + i * 8, 8), at + Vector2(-8 + i * 8, 24), Color(1, 0.85, 0.95, 0.8), 2.0)
		elif thing.kind == "bottle":
			screen.draw_rect(Rect2(at.x - 7, at.y - 8, 14, 22), Color("7ddc8a"))
			screen.draw_rect(Rect2(at.x - 3, at.y - 17, 6, 9), Color("7ddc8a"))
			screen.draw_rect(Rect2(at.x - 3, at.y - 20, 6, 4), Color("a85a32"))
		else:
			var perk = PERKS[thing.kind]
			screen.draw_circle(at, 11, perk[1])
			screen.draw_arc(at, 11, 0, TAU, 20, Color.WHITE, 2.0)
			text(perk[0], at.y + 26, 11, Color.WHITE, at.x - 50, 100)
