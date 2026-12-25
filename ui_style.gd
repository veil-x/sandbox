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

static func theme():
	var t = Theme.new()
	t.default_font_size = 14
	for type in ["Label", "Button", "LineEdit"]:
		t.set_constant("outline_size", type, 4)
		t.set_color("font_outline_color", type, BORDER)
		t.set_color("font_color", type, Color.WHITE)
	t.set_stylebox("normal", "Button", box(BLUE))
	t.set_stylebox("hover", "Button", box(BLUE.lightened(0.12)))
	t.set_stylebox("pressed", "Button", box(BLUE.darkened(0.2)))
	t.set_stylebox("disabled", "Button", box(Color("4a6078")))
	t.set_stylebox("panel", "PanelContainer", box(DARK))
	t.set_stylebox("panel", "Panel", box(DARK))
	t.set_stylebox("normal", "LineEdit", box(BORDER, SLOT, 8, 2))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), BLUE, 8, 2))
	t.set_stylebox("background", "ProgressBar", box(BORDER, BORDER, 4, 1))
	t.set_stylebox("fill", "ProgressBar", box(GREEN, BORDER, 4, 1))
	return t
