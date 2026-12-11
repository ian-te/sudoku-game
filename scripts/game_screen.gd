class_name GameScreen
extends Control
## The game itself: the board, the digit pad, undo / erase / notes / hint, the hint
## sheet, and the cards for a solved level and for three mistakes.

var main: Node
var args := {}
var game: Game
var board: Board

var _notes_mode := false
var _check := "highlight"
var _pages: Array = []
var _page := 0
var _last_tick := 0

var _back: Button
var _title: Label
var _meta: Label
var _tools: Array[Button] = []
var _pad: Array[Button] = []
var _counts: Array[Label] = []
var _sheet: PanelContainer
var _sheet_title: Label
var _sheet_text: Label
var _sheet_close: Button
var _sheet_next: Button
var _toast: Label
var _overlay: Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	game = args.game
	_check = main.setting("check")
	if _check == "strict" and game.mistakes >= 3 and not game.done:
		game.mistakes = 0   # mistakes made before this mode was on do not end the game

	_back = UI.icon_button("back")
	_back.pressed.connect(back)
	add_child(_back)
	_title = UI.label(main.level_name(game.diff, game.level), 19, "text", 900)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_title)
	_meta = UI.label("", 13, "muted", 700)
	_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_meta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_meta)

	board = Board.new()
	board.game = game
	board.show_wrong = _check != "off"
	board.show_same = main.setting("same")
	board.cell_tapped.connect(_on_cell)
	add_child(board)

	for t in [["undo", "tool.undo", _on_undo], ["erase", "tool.erase", _on_erase],
			["pencil", "tool.notes", _on_notes], ["bulb", "tool.hint", _on_hint]]:
		var b := UI.button(T.t(t[1]), "tile", 11)
		b.icon = UI.icon(t[0])
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 22)
		b.clip_text = true
		b.pressed.connect(t[2])
		add_child(b)
		_tools.append(b)
	for d in range(1, 10):
		var b := UI.button(str(d), "tile", 26)
		b.pressed.connect(_on_digit.bind(d))
		add_child(b)
		_pad.append(b)
		var c := UI.label("", 10, "muted", 800)
		c.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		c.position = Vector2(-16, 3)
		c.size = Vector2(12, 12)
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_child(c)
		_counts.append(c)

	_sheet = UI.panel("hint_bg", 18, false)
	_sheet.visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_sheet.add_child(v)
	_sheet_title = UI.label("", 12, "hint_title", 900)
	_sheet_title.uppercase = true
	v.add_child(_sheet_title)
	_sheet_text = UI.wrap(UI.label("", 15, "hint_fg", 700))
	_sheet_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_sheet_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	_sheet_close = UI.button(T.t("btn.close"), "flat", 15)
	_sheet_close.add_theme_color_override("font_color", UI.col("hint_fg"))
	_sheet_close.pressed.connect(_close_hint)
	row.add_child(_sheet_close)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	_sheet_next = UI.button("", "mint", 15)
	_sheet_next.custom_minimum_size = Vector2(130, 44)
	_sheet_next.pressed.connect(_hint_next)
	row.add_child(_sheet_next)
	add_child(_sheet)

	_toast = UI.wrap(UI.label("", 13, "on_pink", 800))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var toast_box := UI.box(UI.col("pink_shadow"), 12)
	toast_box.set_content_margin_all(8)
	_toast.add_theme_stylebox_override("normal", toast_box)
	_toast.visible = false
	add_child(_toast)

	resized.connect(_layout)
	_layout()
	_refresh()
	_last_tick = Time.get_ticks_msec()
	var timer := Timer.new()
	timer.wait_time = 0.5
	timer.timeout.connect(_tick)
	add_child(timer)
	timer.start()
	if game.done:   # the screen was rebuilt (a theme change) after the game ended
		if game.failed:
			_fail_card()
		else:
			_win_card()


# ---------------------------------------------------------------- layout

func _layout() -> void:
	var w := size.x
	var h := size.y
	if w < 10.0 or h < 10.0:
		return
	var m := 16.0
	var gap := 6.0
	if w > h * 1.15:   # wide: the board on the left, everything else beside it
		var bs := minf(h - 2.0 * m, w * 0.56)
		var pw := minf(w - bs - 3.0 * m - 8.0, 440.0)
		var x0 := (w - bs - pw - 24.0) / 2.0
		board.position = Vector2(x0, (h - bs) / 2.0)
		board.size = Vector2(bs, bs)
		var px := x0 + bs + 24.0
		var cell := minf(minf((pw - 2.0 * gap) / 3.0, (bs - 56.0 - 58.0 - 14.0 - 2.0 * gap) / 3.0), 96.0)
		var block := 56.0 + 58.0 + 14.0 + 3.0 * cell + 2.0 * gap
		var top := board.position.y + (bs - block) / 2.0
		_place_top(px, top, pw)
		var tools_y := top + 56.0
		var tool_w := (pw - 3.0 * gap) / 4.0
		for i in 4:
			_tools[i].position = Vector2(px + i * (tool_w + gap), tools_y)
			_tools[i].size = Vector2(tool_w, 58.0)
		var pad_y := tools_y + 58.0 + 14.0
		var pad_x := px + (pw - 3.0 * cell - 2.0 * gap) / 2.0
		for i in 9:
			@warning_ignore("integer_division")
			_pad[i].position = Vector2(pad_x + (i % 3) * (cell + gap), pad_y + (i / 3) * (cell + gap))
			_pad[i].size = Vector2(cell, cell)
		_sheet.position = Vector2(px, tools_y)
		_sheet.size = Vector2(pw, maxf(block - 56.0, 240.0))
	else:
		var cw := minf(w - 2.0 * m, 560.0)
		var tools_h := 58.0
		var pad_h := clampf((cw - 8.0 * gap) / 9.0 * 1.3, 50.0, 72.0)
		pad_h += clampf((h - 52.0 - tools_h - pad_h - 36.0 - cw) * 0.2, 0.0, 22.0)   # taller keys on a tall screen
		var avail := h - 52.0 - tools_h - pad_h - 3.0 * 12.0
		var bs := minf(cw, avail)
		var extra := maxf(0.0, avail - bs)
		cw = maxf(bs, minf(cw, 420.0))
		var x0 := (w - cw) / 2.0
		_place_top(x0, 4.0, cw)
		board.position = Vector2((w - bs) / 2.0, 52.0 + extra * 0.32)
		board.size = Vector2(bs, bs)
		var tools_y := board.position.y + bs + 12.0 + extra * 0.3
		var tool_w := (cw - 3.0 * gap) / 4.0
		for i in 4:
			_tools[i].position = Vector2(x0 + i * (tool_w + gap), tools_y)
			_tools[i].size = Vector2(tool_w, tools_h)
		var pad_y := tools_y + tools_h + 12.0
		var pw := (cw - 8.0 * gap) / 9.0
		for i in 9:
			_pad[i].position = Vector2(x0 + i * (pw + gap), pad_y)
			_pad[i].size = Vector2(pw, pad_h)
		_sheet.position = Vector2(x0, board.position.y + bs + 10.0)
		_sheet.size = Vector2(cw, h - _sheet.position.y - 10.0)
	_toast.size = Vector2(minf(board.size.x - 24.0, 340.0), 0.0)
	_toast.position = Vector2(board.position.x + (board.size.x - _toast.size.x) / 2.0, board.position.y + 10.0)


func _place_top(x: float, y: float, w: float) -> void:
	_back.position = Vector2(x - 8.0, y)
	_back.size = Vector2(44, 44)
	_title.position = Vector2(x + 36.0, y)
	_title.size = Vector2(w * 0.6, 44)
	_meta.position = Vector2(x + w * 0.45, y)
	_meta.size = Vector2(w * 0.55, 44)


# ---------------------------------------------------------------- state -> widgets

func _refresh() -> void:
	board.queue_redraw()
	UI.style_button(_tools[2], "mint" if _notes_mode else "tile")
	_tools[0].disabled = game.undo.is_empty()
	for d in range(1, 10):
		var left := 9 - game.count_digit(d)
		var b := _pad[d - 1]
		UI.style_button(b, "sel" if board.armed == d else "tile")
		var color := UI.col("note") if _notes_mode else UI.col("user")
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, color)
		b.modulate.a = 0.3 if left <= 0 else 1.0
		_counts[d - 1].text = str(left) if left > 0 else ""
	_update_meta()


func _update_meta() -> void:
	var parts := []
	if _check == "strict":
		parts.append(T.t("meta.strict", {"n": game.mistakes}))
	elif _check == "highlight" and game.mistakes > 0:
		parts.append(T.t("meta.mistakes", {"n": game.mistakes}))
	if main.setting("timer"):
		parts.append(UI.time_text(game.seconds))
	_meta.text = " · ".join(parts)


func _tick() -> void:
	var now := Time.get_ticks_msec()
	var dt := (now - _last_tick) / 1000.0
	_last_tick = now
	if not game.done and _overlay == null and dt < 3.0:
		game.seconds += dt
		_update_meta()


func leave() -> void:
	if game and not game.done:
		main.store_game(game)


func back() -> void:
	leave()
	if game.level > 0:
		main.go("levels", {"diff": game.diff})
	else:
		main.go("home")


func toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast.reset_size()
	_layout()
	var tw := create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.4)
	tw.tween_callback(func() -> void: _toast.visible = false)


# ---------------------------------------------------------------- input

## A keyboard, for the web build on a computer: digits, arrows, Backspace to erase,
## N for notes, H for a hint, Z or Ctrl+Z to undo.
func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or _overlay != null or game.done:
		return
	var k: int = e.keycode
	var d := 0
	if k >= KEY_1 and k <= KEY_9:
		d = k - KEY_0
	elif k >= KEY_KP_1 and k <= KEY_KP_9:
		d = k - KEY_KP_0
	if d > 0:
		if board.sel >= 0 and not game.is_given(board.sel) and _pages.is_empty():
			_put(board.sel, d)
			_refresh()
		return
	match k:
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			if _pages.is_empty():
				var i := maxi(board.sel, 0) if board.sel >= 0 else 40
				if board.sel >= 0:
					var step: int = {KEY_LEFT: -1, KEY_RIGHT: 1, KEY_UP: -9, KEY_DOWN: 9}[k]
					if not ((step == -1 and i % 9 == 0) or (step == 1 and i % 9 == 8) or i + step < 0 or i + step > 80):
						i += step
				board.sel = i
				board.armed = 0
				_refresh()
		KEY_BACKSPACE, KEY_DELETE:
			_on_erase()
		KEY_N:
			_on_notes()
		KEY_H:
			_on_hint()
		KEY_Z:
			_on_undo()
		KEY_ENTER, KEY_SPACE:
			if not _pages.is_empty():
				_hint_next()
		KEY_ESCAPE:
			if not _pages.is_empty():
				_close_hint()


func _on_cell(i: int) -> void:
	if not _pages.is_empty() or game.done:
		return
	if board.armed != 0:
		if game.grid[i] != 0 and (game.is_given(i) or _check == "off" or not game.is_wrong(i)):
			board.armed = game.grid[i]
			main.play("tap")
		else:
			_put(i, board.armed)
	else:
		board.sel = -1 if board.sel == i else i
		main.play("tap")
	_refresh()


func _on_digit(d: int) -> void:
	if not _pages.is_empty() or game.done:
		return
	if board.armed == d:
		board.armed = 0
	elif board.armed != 0 or board.sel < 0 or game.is_given(board.sel):
		board.armed = d
		board.sel = -1
		main.play("tap")
	else:
		_put(board.sel, d)
	_refresh()


func _put(i: int, d: int) -> void:
	if game.is_given(i):
		return
	if _notes_mode:   # the pencil never writes a real digit
		if game.toggle_note(i, d):
			main.play("note")
		return
	match game.set_digit(i, d, _check == "off"):
		3:
			main.play("erase")
		1:
			_placed(i, d)
		2:
			if _check == "off":
				_placed(i, d)
			else:
				game.mistakes += 1
				board.shake(i)
				main.play("wrong")
				main.buzz(40)
				if _check == "strict" and game.mistakes >= 3:
					_show_fail()
	main.store_game(game)


func _placed(i: int, d: int) -> void:
	board.pop(i)
	main.buzz(8)
	if game.is_complete():
		_win(i)
		return
	var done := []
	for h in [Sudoku.row_of(i), 9 + Sudoku.col_of(i), 18 + Sudoku.box_of(i)]:
		if game.house_filled(h) if _check == "off" else game.house_complete(h):
			done.append_array(Array(Sudoku.HOUSES[h]))
	if done.is_empty():
		main.play("place%d" % d)
	else:
		board.wave(done, i)
		main.play("unit")
	if game.empty_count() == 0:
		toast(T.t("toast.full"))


func _on_undo() -> void:
	if not _pages.is_empty() or game.done:
		return
	var cells := game.undo_last()
	if not cells.is_empty():
		board.sel = cells[0] if board.armed == 0 else -1
		main.play("erase")
		main.store_game(game)
	_refresh()


func _on_erase() -> void:
	if not _pages.is_empty() or game.done or board.sel < 0:
		return
	if game.erase(board.sel):
		main.play("erase")
		main.store_game(game)
	_refresh()


func _on_notes() -> void:
	_notes_mode = not _notes_mode
	main.play("tap")
	if _notes_mode and not main.data.get("notes_tip", false):
		main.data["notes_tip"] = true
		toast(T.t("toast.notes_on"))
	_refresh()


# ---------------------------------------------------------------- hints

func _on_hint() -> void:
	if game.done or not _pages.is_empty():
		return
	_pages = Hints.pages(Sudoku.find_hint(game.grid, game.solution))
	_page = 0
	board.armed = 0
	main.play("hint")
	_show_page()


func _show_page() -> void:
	var p: Dictionary = _pages[_page]
	_sheet.visible = true
	_sheet_title.text = p.title
	_sheet_text.text = p.text
	match p.action:
		"place":
			_sheet_next.text = T.t("btn.place", {"d": p.digit})
		"fix":
			_sheet_next.text = T.t("btn.fix")
		_:
			_sheet_next.text = T.t("btn.next")
	for b in _tools:
		b.visible = false
	for b in _pad:
		b.visible = false
	board.hint = p.hl
	_refresh()


func _hint_next() -> void:
	var p: Dictionary = _pages[_page]
	if p.action == "":
		_page += 1
		main.play("tap")
		_show_page()
		return
	_close_hint()
	if p.action == "fix":
		for i: int in game.remove_wrong():
			board.shake(i)
		main.play("erase")
	else:
		game.apply_hint(p.cell, p.digit, p.elim)
		board.sel = p.cell
		_placed(p.cell, p.digit)
	main.store_game(game)
	_refresh()


func _close_hint() -> void:
	_pages = []
	_sheet.visible = false
	for b in _tools:
		b.visible = true
	for b in _pad:
		b.visible = true
	board.hint = {}
	_refresh()


# ---------------------------------------------------------------- endings

func _card(title: String, lines: Array, stars: int, buttons: Array) -> void:
	_overlay = ColorRect.new()
	_overlay.color = UI.col("scrim")
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var card := UI.panel("card", 24)
	card.custom_minimum_size = Vector2(minf(size.x - 48.0, 320.0), 0)
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var t := UI.label(title, 26, "text", 900)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if stars > 0:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 6)
		for k in 3:
			var s := TextureRect.new()
			s.texture = UI.icon("star")
			s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			s.custom_minimum_size = Vector2(44, 44)
			s.modulate = UI.col("star") if k < stars else UI.col("star_off")
			s.pivot_offset = Vector2(22, 22)
			row.add_child(s)
			if k < stars:
				s.scale = Vector2.ZERO
				var tw := create_tween()
				tw.tween_interval(0.15 + 0.18 * k)
				tw.tween_property(s, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		v.add_child(row)
	for line: String in lines:
		var l := UI.wrap(UI.label(line, 14, "muted", 700))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	v.add_child(UI.spacer(4))
	for b: Array in buttons:
		var btn := UI.button(b[0], b[1], 16)
		btn.custom_minimum_size = Vector2(0, 48)
		btn.pressed.connect(b[2])
		v.add_child(btn)
	_overlay.modulate.a = 0.0
	create_tween().tween_property(_overlay, "modulate:a", 1.0, 0.2)


func _win(last_cell: int) -> void:
	game.result = main.finish(game)
	board.sel = -1
	board.armed = 0
	board.wave(range(81), last_cell)
	main.play("win")
	main.buzz(60)
	_refresh()
	await get_tree().create_timer(0.95).timeout
	if _overlay == null:
		_win_card()


func _win_card() -> void:
	var result := game.result
	var lines := [T.t("win.line", {"t": UI.time_text(game.seconds), "m": game.mistakes, "h": game.hints})]
	if result.get("best", false):
		lines.push_front(T.t("win.best"))
	var buttons := []
	if game.level > 0:
		var nxt: int = main.next_level(game.diff)
		if nxt > 0:
			buttons.append([T.t("btn.next_level"), "pink", func() -> void: main.start_level(game.diff, nxt)])
	else:
		buttons.append([T.t("btn.another"), "pink", func() -> void: main.start_random(game.diff)])
	buttons.append([T.t("btn.menu"), "tile", func() -> void: main.go("home")])
	_card(T.t("win.title"), lines, int(result.get("stars", game.stars())), buttons)
	main.rating_moment(int(result.get("stars", 0)))


func _show_fail() -> void:
	main.drop_game(game.key)
	game.done = true
	game.failed = true
	_fail_card()


func _fail_card() -> void:
	_card(T.t("fail.title"), [T.t("fail.text")], 0, [
		[T.t("btn.again"), "pink", func() -> void: main.restart_game(game)],
		[T.t("btn.menu"), "tile", func() -> void: main.go("home")]])
