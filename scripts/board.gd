class_name Board
extends Control
## The 9x9 grid: draws the cells, digits, notes and highlights of a Game, reports
## taps, and plays the small animations (a digit popping in, a wrong one shaking,
## a wave over a finished row, column, box or the whole board).

signal cell_tapped(i: int)

const DUR := {"pop": 0.2, "shake": 0.35, "wave": 0.5}

## Each 3x3 box lies on a plate of its own, a little wider than its cells: the plate
## shows between the cells as fine lines and the page shows between the plates, so
## both the cells and the boxes read without hard contrast.
const PLATE_PAD := 0.007
## How the grid is drawn: plates (a plate under each box), tiles (separate tiles, wider
## gaps between boxes), lines (thin lines between cells, thicker between boxes).
static var layout := "plates"

var game: Game
var sel := -1
var armed := 0             # the digit being placed cell after cell; 0 for none
var show_wrong := true     # wrong digits are marked (off in "no checking" mode)
var show_same := true      # highlight digits equal to the selected one
var interactive := true
## While a hint or a lesson page is up: {house, cells, target, digit, cand, elim}.
var hint := {}

var _anims := {}           # cell -> [kind, start msec, delay sec]
var _boxes := {}


func _ready() -> void:
	set_process(false)
	mouse_filter = Control.MOUSE_FILTER_STOP


func side() -> float:
	return minf(size.x, size.y)


func cell_rect(i: int) -> Rect2:
	var pad := side() * PLATE_PAD
	var s := side() - 2.0 * pad
	var off := (size - Vector2(s, s)) / 2.0
	var bgap := s * 0.03
	var cgap := s * 0.0055
	if layout == "tiles":
		bgap = s * 0.019
	elif layout == "lines":
		bgap = 0.0
		cgap = 0.0
	var cs := (s - 2.0 * bgap - 6.0 * cgap) / 9.0
	var c := i % 9
	@warning_ignore("integer_division")
	var r := i / 9
	@warning_ignore("integer_division")
	var x := c * (cs + cgap) + (c / 3) * (bgap - cgap)
	@warning_ignore("integer_division")
	var y := r * (cs + cgap) + (r / 3) * (bgap - cgap)
	return Rect2(off + Vector2(x, y), Vector2(cs, cs))


func cell_at(p: Vector2) -> int:
	for i in 81:
		if cell_rect(i).grow(side() * 0.004).has_point(p):
			return i
	return -1


func _gui_input(e: InputEvent) -> void:
	if not interactive:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var i := cell_at(e.position)
		if i >= 0:
			accept_event()
			cell_tapped.emit(i)


# ---------------------------------------------------------------- animations

func _start(i: int, kind: String, delay: float = 0.0) -> void:
	_anims[i] = [kind, Time.get_ticks_msec(), delay]
	set_process(true)
	queue_redraw()


func pop(i: int) -> void:
	_start(i, "pop")


func shake(i: int) -> void:
	_start(i, "shake")


func wave(cells: Array, origin: int) -> void:
	for i: int in cells:
		@warning_ignore("integer_division")
		var d := absi(i % 9 - origin % 9) + absi(i / 9 - origin / 9)
		_start(i, "wave", d * 0.045)


func animating() -> bool:
	return not _anims.is_empty()


func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	for i: int in _anims.keys():
		var a: Array = _anims[i]
		if (now - a[1]) / 1000.0 - a[2] >= DUR[a[0]]:
			_anims.erase(i)
	if _anims.is_empty():
		set_process(false)
	queue_redraw()


func _phase(i: int, kind: String) -> float:
	if not _anims.has(i) or _anims[i][0] != kind:
		return -1.0
	var a: Array = _anims[i]
	return clampf(((Time.get_ticks_msec() - a[1]) / 1000.0 - a[2]) / DUR[kind], 0.0, 1.0)


# ---------------------------------------------------------------- drawing

func _box(bg: Color, radius: float, shadow_h: float) -> StyleBoxFlat:
	var key := "%s %d" % [bg.to_html(), int(radius)]
	if not _boxes.has(key):
		_boxes[key] = UI.box(bg, int(radius), UI.col("shadow"), maxi(1, int(round(shadow_h))))
	return _boxes[key]


func refresh() -> void:
	_boxes.clear()
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	var cs := cell_rect(0).size.x
	if cs < 4.0:
		return
	var radius := cs * 0.18
	var shadow_h := cs * 0.04
	var f_digit := UI.font(800)
	var fs := int(cs * 0.58)
	var fs_note := int(cs * 0.27)
	var hinting := not hint.is_empty()
	var plate := StyleBoxFlat.new()
	plate.bg_color = UI.col("plate")
	plate.set_corner_radius_all(int(cs * 0.3))
	plate.anti_aliasing = true
	var flat := layout == "lines"
	if flat:
		radius = 0.0
		shadow_h = 0.0
	for b in (9 if layout == "plates" else 0):
		@warning_ignore("integer_division")
		var first := cell_rect((b / 3) * 27 + (b % 3) * 3)
		@warning_ignore("integer_division")
		var last := cell_rect((b / 3) * 27 + (b % 3) * 3 + 20)
		draw_style_box(plate, Rect2(first.position, last.end - first.position).grow(side() * PLATE_PAD))
	var focus := armed
	if focus == 0 and sel >= 0:
		focus = game.grid[sel]
	if hinting:
		focus = int(hint.get("digit", 0))
	var h_house: Array = hint.get("house", [])
	var h_cells: Array = hint.get("cells", [])
	var h_target: int = hint.get("target", -1)
	var h_cand: PackedInt32Array = hint.get("cand", PackedInt32Array())
	var h_elim: Array = hint.get("elim", [])
	var elim_cells := {}
	for e: int in h_elim:
		@warning_ignore("integer_division")
		elim_cells[e / 10] = int(elim_cells.get(e / 10, 0)) | (1 << (e % 10 - 1))

	for i in 81:
		var rect := cell_rect(i)
		var v := game.grid[i]
		var wrong := v != 0 and not game.is_given(i) and (game.is_wrong(i) if show_wrong else game.has_conflict(i))
		var bg := UI.col("given_bg") if game.is_given(i) else UI.col("card")
		var ring := false
		if hinting:
			if i == h_target or h_cells.has(i):
				bg = UI.col("hint_cell")
			elif h_house.has(i):
				bg = UI.col("hint_bg")
			elif focus != 0 and v == focus:
				bg = UI.col("same")
			ring = i == h_target
		else:
			if sel >= 0 and armed == 0 and i != sel and (Sudoku.row_of(i) == Sudoku.row_of(sel)
					or Sudoku.col_of(i) == Sudoku.col_of(sel) or Sudoku.box_of(i) == Sudoku.box_of(sel)):
				if not (UI.mono and game.is_given(i)):   # the plain style keeps givens shaded
					bg = UI.col("peer")
			if show_same and focus != 0 and v == focus:
				bg = UI.col("same")
			if i == sel:
				bg = UI.col("sel")
				ring = true
		if wrong:
			bg = UI.col("err_bg")
		var scale := 1.0
		var dx := 0.0
		var t := _phase(i, "wave")
		if t >= 0.0:
			var k := sin(PI * t)
			bg = bg.lerp(UI.col("wave"), k * 0.85)
			scale = 1.0 + 0.16 * k
		t = _phase(i, "pop")
		if t >= 0.0:
			scale = 1.0 + 0.45 * (1.0 - t) * (1.0 - t)
		t = _phase(i, "shake")
		if t >= 0.0:
			dx = sin(t * PI * 5.0) * cs * 0.09 * (1.0 - t)
		rect.position.x += dx
		if flat:
			draw_rect(rect.grow(0.5), bg)
		else:
			draw_style_box(_box(bg, radius, shadow_h), rect)
		if ring:
			var rb := StyleBoxFlat.new()
			rb.draw_center = false
			rb.set_corner_radius_all(int(radius))
			rb.set_border_width_all(maxi(2, int(cs * 0.06)))
			rb.border_color = UI.col("mint_shadow") if hinting else UI.col("ring")
			rb.anti_aliasing = true
			draw_style_box(rb, rect)
		var inner := Rect2(rect.position, Vector2(cs, cs - shadow_h))
		if v != 0:
			var color := UI.col("text") if game.is_given(i) else UI.col("user")
			if wrong:
				color = UI.col("err")
			var base := (f_digit.get_ascent(fs) - f_digit.get_descent(fs)) / 2.0
			draw_set_transform(inner.get_center(), 0.0, Vector2(scale, scale))
			draw_string(f_digit, Vector2(-cs / 2.0, base), str(v), HORIZONTAL_ALIGNMENT_CENTER, cs, fs, color)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			var mask := game.notes[i]
			var from_hint := hinting and h_cand.size() == 81 and (h_cells.has(i) or elim_cells.has(i))
			if from_hint:
				mask = h_cand[i]
			if mask != 0:
				var f_note := UI.font(700)
				var sub := inner.size / 3.0
				var nbase := (f_note.get_ascent(fs_note) - f_note.get_descent(fs_note)) / 2.0
				for d in range(1, 10):
					if mask & (1 << (d - 1)) == 0:
						continue
					@warning_ignore("integer_division")
					var c := inner.position + Vector2(((d - 1) % 3 + 0.5) * sub.x, ((d - 1) / 3 + 0.5) * sub.y)
					c += (inner.get_center() - c) * 0.1
					var ncol := UI.col("hint_fg") if from_hint else UI.col("note")
					var struck := from_hint and int(elim_cells.get(i, 0)) & (1 << (d - 1)) != 0
					if struck:
						ncol = UI.col("err")
					elif d == focus and not from_hint:
						ncol = UI.col("user")
					var nfs := int(fs_note * 1.2) if from_hint else fs_note
					if from_hint and Sudoku.POP[mask] == 1:   # one candidate shown: large, in the middle
						c = inner.get_center()
						nfs = int(cs * 0.44)
						nbase = (f_note.get_ascent(nfs) - f_note.get_descent(nfs)) / 2.4
					draw_string(UI.font(900) if d == focus or from_hint else f_note, Vector2(c.x - cs / 2.0, c.y + nbase * (1.2 if from_hint else 1.0)),
						str(d), HORIZONTAL_ALIGNMENT_CENTER, cs, nfs, ncol)
					if struck:
						draw_line(c + Vector2(-sub.x * 0.42, sub.y * 0.4), c + Vector2(sub.x * 0.42, -sub.y * 0.4),
							Color(ncol, 0.75), maxf(1.0, cs * 0.02), true)
	if flat:
		var a := cell_rect(0).position
		var e := cell_rect(80).end
		var thin := Color(UI.col("text"), 0.16)
		var thick := Color(UI.col("text"), 0.55)
		for k in 10:
			var t := a.lerp(e, k / 9.0)
			var heavy := k % 3 == 0
			var w := maxf(1.0, cs * 0.045) if heavy else maxf(1.0, cs * 0.02)
			draw_line(Vector2(t.x, a.y), Vector2(t.x, e.y), thick if heavy else thin, w, true)
			draw_line(Vector2(a.x, t.y), Vector2(e.x, t.y), thick if heavy else thin, w, true)
