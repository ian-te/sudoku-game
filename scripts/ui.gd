class_name UI
extends RefCounted
## Colours, fonts and the few widget styles the whole game is drawn with.

const LIGHT := {
	"bg": "#fdeef1", "text": "#4b3a55", "muted": "#a58aa9", "card": "#ffffff", "shadow": "#f1cdd8",
	"peer": "#fbdfe8", "same": "#ffd0dc", "sel": "#ffc2d1", "ring": "#ee6d8d",
	"user": "#1f9a80", "note": "#ad8fb6", "err": "#d93a2f", "err_bg": "#ffd9d2",
	"pink": "#ee6d8d", "pink_shadow": "#c9456a", "on_pink": "#ffffff",
	"mint": "#7fd3bd", "mint_shadow": "#58b79f", "on_mint": "#1f4a3e",
	"hint_bg": "#d8f3ea", "hint_cell": "#b5e8d8", "hint_fg": "#2e5a4d", "hint_title": "#2f8f76",
	"scrim": "#4b3a5566", "star_off": "#ecd3dc", "star": "#f6b93b", "given_bg": "#ffffff", "wave": "#7fd3bd", "plate": "#f5d5df",
}
const DARK := {
	"bg": "#241a2b", "text": "#f6e6ee", "muted": "#a488ae", "card": "#33263d", "shadow": "#1a1220",
	"peer": "#47304f", "same": "#643652", "sel": "#7a3655", "ring": "#ff8fab",
	"user": "#c3a6ff", "note": "#b093bb", "err": "#ff6b5e", "err_bg": "#5a2a30",
	"pink": "#e2577b", "pink_shadow": "#a83a5a", "on_pink": "#ffffff",
	"mint": "#7fd3bd", "mint_shadow": "#4d9c88", "on_mint": "#17362e",
	"hint_bg": "#1f4a41", "hint_cell": "#2c6a5c", "hint_fg": "#d5f3ea", "hint_title": "#7fd3bd",
	"scrim": "#0d081299", "star_off": "#4a3854", "star": "#f6b93b", "given_bg": "#33263d", "wave": "#7fd3bd", "plate": "#170f1c",
}
## The plain style: soft off-black, off-white and warm greys; red is kept for mistakes and nothing else.
## Given digits sit on shaded cells, the player's on plain ones.
const MONO_LIGHT := {
	"bg": "#f3f2ef", "text": "#2a2927", "muted": "#7b7873", "card": "#fdfcfa", "shadow": "#d8d6d1",
	"peer": "#f3f2ef", "same": "#cbc8c2", "sel": "#d9d6d0", "ring": "#33312e",
	"user": "#2a2927", "note": "#716e69", "err": "#c8372d", "err_bg": "#fbe1dc",
	"pink": "#33312e", "pink_shadow": "#1f1e1c", "on_pink": "#fdfcfa",
	"mint": "#33312e", "mint_shadow": "#1f1e1c", "on_mint": "#fdfcfa",
	"hint_bg": "#dedbd5", "hint_cell": "#c0bcb5", "hint_fg": "#2a2927", "hint_title": "#5f5c57",
	"scrim": "#2a292766", "star_off": "#dedbd5", "star": "#33312e", "given_bg": "#eae8e3", "wave": "#a09c96", "plate": "#d2cfc9",
}
const MONO_DARK := {
	"bg": "#171716", "text": "#e8e6e1", "muted": "#9a9792", "card": "#232321", "shadow": "#0f0f0e",
	"peer": "#2a2a28", "same": "#605e5a", "sel": "#4f4d4a", "ring": "#e8e6e1",
	"user": "#e8e6e1", "note": "#aaa7a1", "err": "#f0776b", "err_bg": "#4a2622",
	"pink": "#dedbd5", "pink_shadow": "#b5b2ac", "on_pink": "#1c1c1a",
	"mint": "#dedbd5", "mint_shadow": "#b5b2ac", "on_mint": "#1c1c1a",
	"hint_bg": "#403f3c", "hint_cell": "#625f5b", "hint_fg": "#e8e6e1", "hint_title": "#bdbab4",
	"scrim": "#0a0a09aa", "star_off": "#3d3c39", "star": "#dedbd5", "given_bg": "#343431", "wave": "#8d8a85", "plate": "#0c0c0b",
}

static var P := {}
static var dark := false
static var mono := false
static var _fonts := {}


static func set_dark(on: bool, plain: bool = false) -> void:
	dark = on
	mono = plain
	P = {}
	var src := (MONO_DARK if on else MONO_LIGHT) if plain else (DARK if on else LIGHT)
	for k in src:
		P[k] = Color(src[k])


static func col(k: String) -> Color:
	if P.is_empty():
		set_dark(false)
	return P[k]


static func font(weight: int = 700) -> Font:
	if not _fonts.has(weight):
		var f := FontVariation.new()
		f.base_font = load("res://assets/fonts/Nunito.ttf")
		f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = f
	return _fonts[weight]


static func box(bg: Color, radius: int = 14, shadow: Variant = null, shadow_h: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	if shadow != null:
		sb.border_width_bottom = shadow_h
		sb.border_color = shadow
	return sb


static func label(text: String, size: int = 16, color: String = "text", weight: int = 700) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col(color))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## kind: tile (white card), pink (main action), mint, flat (no background).
static func button(text: String, kind: String = "tile", size: int = 16, radius: int = 14) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font(800))
	b.add_theme_font_size_override("font_size", size)
	style_button(b, kind, radius)
	return b


static func style_button(b: Button, kind: String, radius: int = 14) -> void:
	var bg := col("card")
	var fg := col("text")
	var sh: Variant = col("shadow")
	match kind:
		"pink":
			bg = col("pink"); fg = col("on_pink"); sh = col("pink_shadow")
		"mint":
			bg = col("mint"); fg = col("on_mint"); sh = col("mint_shadow")
		"sel":
			bg = col("sel"); fg = col("text"); sh = col("ring")
		"flat":
			bg = Color(0, 0, 0, 0); sh = null
	var normal := box(bg, radius, sh, 3)
	var pressed := box(bg.darkened(0.06) if kind != "flat" else Color(col("text"), 0.08), radius, sh, 1)
	pressed.expand_margin_top = -2.0 if sh != null else 0.0
	for sb: StyleBoxFlat in [normal, pressed]:
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 8
		sb.content_margin_bottom = 10
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", normal)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(c, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.35))
	b.add_theme_color_override("icon_disabled_color", Color(fg, 0.35))


static func icon(name: String) -> Texture2D:
	return load("res://assets/ui/%s.svg" % name)


static func icon_button(name: String, kind: String = "flat", px: int = 24) -> Button:
	var b := button("", kind)
	b.icon = icon(name)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", px)
	b.custom_minimum_size = Vector2(44, 44)
	return b


static func panel(color: String = "card", radius: int = 18, shadow: bool = true) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(col(color), radius, col("shadow") if shadow else null, 3)
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	return p


static func spacer(h: float = 8.0, expand: bool = false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func time_text(seconds: float) -> String:
	var s := int(seconds)
	@warning_ignore("integer_division")
	return "%d:%02d" % [s / 60, s % 60]
