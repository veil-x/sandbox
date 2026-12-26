extends CanvasLayer
# On-screen buttons for phones. They press the same input actions as the keyboard.

const UI = preload("res://ui_style.gd")
const BASE_SIZE = 96           # size at 100% in Settings (default is 70%)

var world                  # filled in by world.gd
var buttons = {}           # action -> Panel
var fingers = {}           # finger number -> action under it
var held = []              # actions pressed right now
var jump_action = "ui_up"

func _ready():
	for action in ["jump", "move_up"]:     # uses whichever your Input Map has
		if InputMap.has_action(action):
			jump_action = action
			break
	for action in ["move_left", "move_right", jump_action, "punch", "touch_down"]:
		var text = {"move_left": "◀", "move_right": "▶", "punch": "PUNCH", "touch_down": "▼"}
		make_button(action, text.get(action, "JUMP"))
	layout()
	Save.settings_changed.connect(layout)

func make_button(action, text):
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var panel = Panel.new()
	# STOP (the default) keeps a press on a button from also hitting the world
	panel.add_theme_stylebox_override("panel", UI.box(UI.DARK, UI.BORDER, 18))
	var label = Label.new()
	label.name = "text"
	label.text = text
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(label)
	add_child(panel)
	buttons[action] = panel

# Sizes and places the buttons from the Controls settings
func layout():
	var size = BASE_SIZE * float(Save.setting("button_size"))
	var edge = 12.0
	var gap = 10.0
	var near = edge                    # distance from the screen's side: outer column
	var far = edge + size + gap        # next column inwards
	var swap = Save.setting("swap_sides")
	# action: distance from the side, row from the bottom, true = right side
	var spots = {
		"move_left": [far if swap else near, 0, swap],
		"move_right": [near if swap else far, 0, swap],
		jump_action: [near, 0, not swap],
		"punch": [far, 0, not swap],
		"touch_down": [far, 1, not swap],
	}
	for action in spots:
		var spot = spots[action]
		var panel = buttons[action]
		var side = 1.0 if spot[2] else 0.0
		panel.anchor_left = side
		panel.anchor_right = side
		panel.anchor_top = 1.0
		panel.anchor_bottom = 1.0
		panel.offset_left = -spot[0] - size if spot[2] else spot[0]
		panel.offset_right = panel.offset_left + size
		panel.offset_top = -edge - size - spot[1] * (size + gap)
		panel.offset_bottom = panel.offset_top + size
		panel.get_node("text").add_theme_font_size_override("font_size", max(int(size * 0.23), 11))
		panel.modulate.a = Save.setting("button_opacity")

func action_at(point):
	for action in buttons:
		var panel = buttons[action]
		if panel.visible and panel.get_global_rect().has_point(point):
			return action
	return ""

# Every finger is tracked, so you can walk, jump and punch at once
func _input(event):
	if event is InputEventScreenTouch:
		if event.pressed:
			fingers[event.index] = action_at(event.position)
		else:
			fingers.erase(event.index)
		update_actions()
	elif event is InputEventScreenDrag and fingers.has(event.index):
		fingers[event.index] = action_at(event.position)    # slide between buttons
		update_actions()

func update_actions():
	var wanted = fingers.values().filter(func(action): return action != "")
	for action in buttons:
		var down = wanted.has(action)
		if down == held.has(action):
			continue
		if down:
			held.append(action)
			Input.action_press(action)
		else:
			held.erase(action)
			Input.action_release(action)
		buttons[action].modulate.a = 1.0 if down else Save.setting("button_opacity")

func release_all():
	fingers.clear()
	update_actions()

# Hide the buttons while a window, menu, the inventory or the reeling screen is open
func _process(_delta):
	var hud = world.hud
	var shown = not (hud.window or hud.catch_popup or hud.menu_open() or Net.chat.is_open() or Net.social.is_open() or hud.target_lift > 0 \
		or world.fishing.state in ["game", "result"])
	if shown != visible:
		visible = shown
		for action in buttons:
			buttons[action].visible = shown
		if not shown:
			release_all()

func _notification(what):
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_all()

func _exit_tree():
	release_all()
