extends RefCounted
# The look of every panel and button. Change colors here.

const DARK = Color("14385c")
const BORDER = Color("0b1f36")
const SLOT = Color("1d4a74")
const BLUE = Color("2f8fe0")
const YELLOW = Color("ffd23f")
const GREEN = Color("5ee06a")

static func box(fill, border = BORDER, radius = 10, width = 3):
	var s = StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s

# A button with a thick bottom edge
static func raised(fill):
	var s = box(fill, fill.darkened(0.45), 9, 2)
	s.border_width_bottom = 5
	s.content_margin_top = 4
	return s

# A window with a title bar, centred in "parent". Returns the list to fill
static func frame(parent, title, on_close: Callable):
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var panel = PanelContainer.new()
	panel.custom_minimum_size.x = 350
	var edge = box(DARK, Color("58b7ff"), 14, 3)
	edge.set_content_margin_all(3)
	edge.shadow_color = Color(0, 0, 0, 0.45)
	edge.shadow_size = 8
	edge.shadow_offset = Vector2(0, 4)
	panel.add_theme_stylebox_override("panel", edge)
	center.add_child(panel)
	var outer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	panel.add_child(outer)
	var bar = PanelContainer.new()
	var top = box(BLUE, YELLOW, 10, 0)
	top.border_width_bottom = 3
	top.corner_radius_bottom_left = 0
	top.corner_radius_bottom_right = 0
	top.content_margin_top = 3
	top.content_margin_bottom = 3
	bar.add_theme_stylebox_override("panel", top)
	outer.add_child(bar)
	var row = HBoxContainer.new()
	bar.add_child(row)
	var label = Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 18)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	if on_close.is_valid():
		var x = Button.new()
		x.text = "X"
		x.focus_mode = Control.FOCUS_NONE
		x.custom_minimum_size = Vector2(32, 30)
		for state in ["normal", "hover", "pressed"]:
			x.add_theme_stylebox_override(state, raised(Color("d9434f")))
		x.pressed.connect(on_close)
		row.add_child(x)
	var body = MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 8)
	outer.add_child(body)
	var list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	body.add_child(list)
	return list

static func theme():
	var t = Theme.new()
	t.default_font_size = 14
	for type in ["Label", "Button", "LineEdit"]:
		t.set_constant("outline_size", type, 4)
		t.set_color("font_outline_color", type, BORDER)
		t.set_color("font_color", type, Color.WHITE)
	t.set_stylebox("normal", "Button", raised(BLUE))
	t.set_stylebox("hover", "Button", raised(BLUE.lightened(0.12)))
	t.set_stylebox("pressed", "Button", raised(BLUE.darkened(0.2)))
	t.set_stylebox("disabled", "Button", raised(Color("4a6078")))
	var panel = box(DARK, Color("3f7fc0"), 12, 2)
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 5
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("normal", "LineEdit", box(BORDER, SLOT, 8, 2))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), YELLOW, 8, 2))
	t.set_stylebox("background", "ProgressBar", box(BORDER, BORDER, 4, 1))
	t.set_stylebox("fill", "ProgressBar", box(GREEN, BORDER, 4, 1))
	return t
