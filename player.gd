extends CharacterBody2D

const SPEED = 120.0
const JUMP_VELOCITY = -320.0
const GRAVITY = 900.0

# Frame numbers in character_sheet.png (counting from 0)
const IDLE = [0, 1]
const WALK = [2, 3, 4, 5]
const JUMP = [6]
const PUNCH = [7, 8]

const Blocks = preload("res://block_db.gd")
const Items = preload("res://items.gd")
const Wear = preload("res://wear.gd")

var anim_time = 0.0
var air_jumps = 0

# ---------- STAFF POWERS (switched by staff.gd) ----------
const FLY_SPEED = 220.0
var fly = false
var noclip = false      # flies through blocks
var god = false         # nothing can hurt you

func fly_move(delta):
	var world = get_parent()
	var move = Vector2.ZERO
	if not (world.hud.typing() or world.fishing.busy()):
		move.x = Input.get_axis("move_left", "move_right")
		if Input.is_action_pressed("jump"):
			move.y -= 1.0
		if world.aiming_down():
			move.y += 1.0
	velocity = move * FLY_SPEED
	if move.x != 0:
		$Sprite2D.flip_h = move.x < 0
	if noclip:
		position += velocity * delta
	else:
		move_and_slide()
	position = position.clamp(Vector2(8, 8), WORLD_SIZE - Vector2(8, 8))

# True if your body overlaps a block in the ground layer
func inside_block():
	var world = get_parent()
	var area = body_rect().grow(-1.0)
	var first = Vector2i((area.position / world.TILE).floor())
	var last = Vector2i((area.end / world.TILE).floor())
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			if world.ground.get_cell_source_id(Vector2i(x, y)) != -1:
				return true
	return false

# ---------- WATER ----------
const WATER_SPEED = 75.0          # slower sideways
const WATER_GRAVITY = 220.0       # you sink gently
const WATER_SINK_MAX = 55.0       # fastest sinking speed
const SWIM_UP = -100.0            # holding jump
const WATER_EXIT_JUMP = -290.0    # hop out from the surface
var in_water = false

func water_at_point(point):
	var world = get_parent()
	return Blocks.kind(world.block_at(world.decoration, world.ground.local_to_map(point))) == "liquid"

func _ready():
	$Sprite2D.texture = load("res://sprites/character_sheet.png")
	$Sprite2D.hframes = 9
	fit_sprite()
	make_overhead_ui()
	var wear = Wear.new()
	wear.player = self
	$Sprite2D.add_child(wear)

# The art is twice the size it shows in the world (sharp at 2x zoom).
# Puts the bottom of the picture on the bottom of your collision box.
const ART_SCALE = 0.5

func fit_sprite():
	$Sprite2D.scale = Vector2(ART_SCALE, ART_SCALE)
	$Sprite2D.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	$Sprite2D.offset = Vector2.ZERO
	$Sprite2D.centered = true
	$Sprite2D.position = Vector2(0, feet_y() - $Sprite2D.texture.get_height() * ART_SCALE / 2.0)

func _physics_process(delta):
	if is_dead:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			respawn()
		return

	if fly or noclip:
		in_water = false
		knockback_timer = 0.0
		fly_move(delta)
		check_hazards(delta)
		regenerate_health(delta)
		animate(delta)
		return

	in_water = water_at_point(position)

	# Gravity
	if in_water:
		velocity.y = move_toward(velocity.y, WATER_SINK_MAX, GRAVITY * delta) \
			if velocity.y > WATER_SINK_MAX else velocity.y + WATER_GRAVITY * delta
	elif not is_on_floor():
		velocity.y += GRAVITY * delta

	# Jumping
	var world = get_parent()
	var typing = world.hud.typing()    # typing in the inventory search box
	if is_on_floor() or in_water:
		air_jumps = 1 if Items.WINGS.has(Save.equipped.get("back", "")) else 0
	var fishing = world.fishing.busy()    # you stand still while fishing
	var can_jump = not typing and not fishing
	if in_water:
		if Input.is_action_pressed("jump") and can_jump:
			# near the surface you jump out, deeper down you swim up
			var deep = water_at_point(position + Vector2(0, -16))
			if not deep and velocity.y >= SWIM_UP:    # once per hop, not every frame
				Sound.play("jump")
			velocity.y = SWIM_UP if deep else WATER_EXIT_JUMP
	elif Input.is_action_just_pressed("jump") and can_jump:
		if is_on_floor():
			velocity.y = JUMP_VELOCITY
			Sound.play("jump")
		elif air_jumps > 0:            # wings: one extra jump
			air_jumps -= 1
			velocity.y = JUMP_VELOCITY
			Sound.play("jump")

	# Movement
	var direction = 0.0 if typing or fishing else Input.get_axis("move_left", "move_right")

	if knockback_timer > 0.0:
		knockback_timer -= delta
	else:
		velocity.x = direction * (WATER_SPEED if in_water else SPEED)

	if direction != 0:
		$Sprite2D.flip_h = direction < 0

	# Movement and collision detection
	move_and_slide()

	# Lava and other harmful blocks
	check_hazards(delta)

	# Health regeneration
	regenerate_health(delta)

	animate(delta)
func animate(delta):
	anim_time += delta
	var world = get_parent()
	if world.mouse_held:   # face where you click or place
		$Sprite2D.flip_h = get_global_mouse_position().x < global_position.x

	if animate_fishing(delta):
		return
	if Input.is_action_pressed("punch") or world.click_punching:
		play(PUNCH, 8.0)
	elif fly or noclip or (not is_on_floor() and not in_water):
		play(JUMP, 1.0)
	elif velocity.x != 0:
		play(WALK, 9.0)
	else:
		play(IDLE, 2.0)

# ---------- FISHING ANIMATION ----------
# sprites/fishing_sheet.png: 6 equal frames in one row
# 0 wind-up, 1 cast, 2-3 waiting, 4-5 pulling. Without the file nothing changes.
const FISHING_SHEET = "res://sprites/fishing_sheet.png"
var fishing_time = 0.0
var showing_fishing = false

func animate_fishing(delta):
	var state = get_parent().fishing.state
	var active = state in ["wait", "game", "result"] and ResourceLoader.exists(FISHING_SHEET)
	if active != showing_fishing:
		showing_fishing = active
		fishing_time = 0.0
		use_sheet(active)
	if not active:
		return false
	fishing_time += delta
	if state == "wait":
		if fishing_time < 0.4:
			$Sprite2D.frame = 0 if fishing_time < 0.2 else 1
		else:
			$Sprite2D.frame = 2 + int(fishing_time * 2.0) % 2
	else:
		$Sprite2D.frame = 4 + int(fishing_time * 8.0) % 2
	return true

# Rod tip in each fishing frame, in picture pixels from the bottom middle
const ROD_TIPS = [Vector2(-42, -65), Vector2(48, -46), Vector2(42, -53),
	Vector2(42, -52), Vector2(32, -72), Vector2(32, -76)]

# Swaps between the normal and fishing pictures, keeping your feet in place
func use_sheet(fishing):
	$Sprite2D.frame = 0
	$Sprite2D.texture = load(FISHING_SHEET if fishing else "res://sprites/character_sheet.png")
	$Sprite2D.hframes = 6 if fishing else 9
	$Sprite2D.position.y = feet_y() - $Sprite2D.texture.get_height() * ART_SCALE / 2.0

func feet_y():
	return body_rect().end.y - position.y

# Where the fishing line starts
func rod_tip(side):
	if not showing_fishing:
		return position + Vector2(18 * side, -14)
	var tip = ROD_TIPS[$Sprite2D.frame] * ART_SCALE
	return position + Vector2(tip.x * side, feet_y() + tip.y)

# speed = pictures per second
func play(frames, speed):
	$Sprite2D.frame = frames[int(anim_time * speed) % frames.size()]

# ---------- ZOOM ----------

const MAX_ZOOM = 3.0
const ZOOM_FACTOR = 1.15
const WORLD_SIZE = Vector2(3200, 1920)

func _unhandled_input(event):
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			change_zoom(ZOOM_FACTOR)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			change_zoom(1.0 / ZOOM_FACTOR)

	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_EQUAL:
			change_zoom(ZOOM_FACTOR)
		elif event.keycode == KEY_MINUS:
			change_zoom(1.0 / ZOOM_FACTOR)

func change_zoom(factor):
	var view = get_viewport_rect().size
	var min_zoom = min(view.x / WORLD_SIZE.x, view.y / WORLD_SIZE.y)
	var level = clamp($Camera2D.zoom.x * factor, min_zoom, MAX_ZOOM)
	$Camera2D.zoom = Vector2(level, level)

# ---------- NAME TAG (IGN) AND HEALTH BAR ----------

var ign = "Myth"
var name_tag: Label
var health_bar: ProgressBar

func make_overhead_ui():
	name_tag = Label.new()
	name_tag.size = Vector2(240, 28)
	name_tag.scale = Vector2(0.5, 0.5)
	name_tag.position = Vector2(-60, -36)
	name_tag.z_index = 10
	name_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_tag.add_theme_font_size_override("font_size", 20)
	name_tag.add_theme_constant_override("outline_size", 6)
	name_tag.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(name_tag)
	set_ign(ign)
	health_bar = ProgressBar.new()
	health_bar.show_percentage = false
	health_bar.max_value = MAX_HEALTH
	health_bar.size = Vector2(56, 10)
	health_bar.scale = Vector2(0.5, 0.5)
	health_bar.position = Vector2(-14, -22)
	health_bar.z_index = 10
	for part in [["background", Color(0, 0, 0, 0.7)], ["fill", Color("e5484d")]]:
		var box = StyleBoxFlat.new()
		box.bg_color = part[1]
		health_bar.add_theme_stylebox_override(part[0], box)
	add_child(health_bar)
	update_health_bar()

func set_ign(value):
	ign = value
	name_tag.text = value

func update_health_bar():
	health_bar.value = health
	health_bar.visible = health < MAX_HEALTH

# ---------- HEALTH AND DAMAGE ----------

const MAX_HEALTH = 4                  # the 4th hit kills
const DAMAGE_BLOCKS = {"lava": 1, "spikes": 1}     # block -> health it takes
const DEADLY_BLOCKS = []              # touching these kills at once
const HURT_COOLDOWN = 0.5             # shortest time between two hits
const REGEN_DELAY = 3.0               # safe time before healing starts
const REGEN_INTERVAL = 0.75           # then 1 health this often
const RESPAWN_DELAY = 1.0

const KNOCKBACK_FORCE = 180.0
const KNOCKBACK_UPWARD = -220.0
const KNOCKBACK_DURATION = 0.18

var health = MAX_HEALTH
var hurt_timer = 0.0
var regen_timer = 0.0
var respawn_timer = 0.0
var knockback_timer = 0.0
var is_dead = false

# The space your collision shape covers in the world
func body_rect():
	for child in get_children():
		if child is CollisionShape2D:
			var rect = child.shape.get_rect()
			rect.position += position + child.position
			return rect
	return Rect2(position + Vector2(-10, -14), Vector2(20, 30))

func check_hazards(delta):
	hurt_timer -= delta
	if god:
		return
	var world = get_parent()
	var size = world.TILE
	var touch = body_rect().grow(1.5)
	var first = Vector2i((touch.position / size).floor())
	var last = Vector2i((touch.end / size).floor())
	var damage = 0
	var source = Vector2.ZERO
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			var cell = Vector2i(x, y)
			for layer in [world.ground, world.decoration]:
				var block = world.block_at(layer, cell)
				if DEADLY_BLOCKS.has(block):
					die()
					return
				if DAMAGE_BLOCKS.has(block):
					damage = max(damage, DAMAGE_BLOCKS[block])
					source = world.ground.map_to_local(cell)
	if damage > 0 and hurt_timer <= 0.0:
		take_damage(damage, source)

func take_damage(amount, source):
	Sound.play("hurt")
	health = max(health - amount, 0)
	hurt_timer = HURT_COOLDOWN
	regen_timer = REGEN_DELAY
	update_health_bar()
	if health == 0:
		die()
		return
	var away = sign(position.x - source.x)
	if abs(position.x - source.x) < 4.0:     # right on top: bounce backwards
		away = 1.0 if $Sprite2D.flip_h else -1.0
	var from_above = source.y < position.y - 16
	velocity = Vector2(away * KNOCKBACK_FORCE, -KNOCKBACK_UPWARD if from_above else KNOCKBACK_UPWARD)
	knockback_timer = KNOCKBACK_DURATION
	$Sprite2D.modulate = Color(1, 0.4, 0.4)
	create_tween().tween_property($Sprite2D, "modulate", Color.WHITE, 0.3)

func regenerate_health(delta):
	if health >= MAX_HEALTH:
		return
	regen_timer -= delta
	if regen_timer <= 0.0:
		health += 1
		regen_timer = REGEN_INTERVAL
		update_health_bar()

func die():
	is_dead = true
	respawn_timer = RESPAWN_DELAY
	velocity = Vector2.ZERO
	visible = false

func respawn():
	position = get_parent().spawn_point()
	velocity = Vector2.ZERO
	health = MAX_HEALTH
	hurt_timer = 0.0
	knockback_timer = 0.0
	is_dead = false
	visible = true
	update_health_bar()
	$Camera2D.reset_smoothing()
