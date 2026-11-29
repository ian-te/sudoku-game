class_name LessonScreen
extends Control
## A lesson: a few pages of text over a real position, then the technique shown on
## it step by step (the same pages the Hint button gives), then the player makes
## the move.

const ORDER := ["rules", "last", "place", "only", "notes", "pointing", "claiming", "pair", "hidden_pair", "triple", "xwing"]
## id -> [technique whose example position is used, number of intro pages]
const DEFS := {
	"rules": [0, 5], "last": [0, 1], "place": [1, 2], "only": [2, 1], "notes": [5, 3],
	"pointing": [3, 1], "claiming": [4, 1], "pair": [5, 1], "hidden_pair": [6, 1], "triple": [7, 1], "xwing": [8, 1],
}

var main: Node
var args := {}
var id := "rules"
var game: Game
var board: Board

var _pages: Array = []
var _page := 0
var _count: Label
var _title: Label
var _text: Label
var _next: Button
var _skip: Button
var _box: AspectRatioContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	id = args.get("id", "rules")
	var tech: int = DEFS[id][0]
	var puzzle := Sudoku.parse(main.examples.get(tech, ""))
	game = Game.create("lesson", 0, 0, puzzle)
	_build_pages(tech)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	margin.add_theme_constant_override("margin_top", 4)
	add_child(margin)
	var center := HBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(center)
	var col := VBoxContainer.new()
	var fit := func() -> void: col.custom_minimum_size = Vector2(minf(560.0, maxf(240.0, size.x - 32.0)), 0)
	resized.connect(fit)
	fit.call()
	col.add_theme_constant_override("separation", 10)
	center.add_child(col)

	var top := HBoxContainer.new()
	var b := UI.icon_button("back")
	b.pressed.connect(back)
	top.add_child(b)
	var name_label := UI.label(T.t("lesson." + id), 19, "text", 900)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	_count = UI.label("", 13, "muted", 700)
	top.add_child(_count)
	col.add_child(top)

	_box = AspectRatioContainer.new()
	_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_box.size_flags_stretch_ratio = 3.0
	board = Board.new()
	board.game = game
	board.cell_tapped.connect(_on_cell)
	_box.add_child(board)
	col.add_child(_box)

	var card := UI.panel("hint_bg", 18, false)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = 1.6
	card.custom_minimum_size = Vector2(0, 190)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	_title = UI.label("", 12, "hint_title", 900)
	_title.uppercase = true
	v.add_child(_title)
	_text = UI.wrap(UI.label("", 15, "hint_fg", 700))
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_skip = UI.button(T.t("btn.skip"), "flat", 15)
	_skip.add_theme_color_override("font_color", UI.col("hint_fg"))
	_skip.pressed.connect(_finish.bind(false))
	row.add_child(_skip)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	_next = UI.button("", "mint", 15)
	_next.custom_minimum_size = Vector2(150, 44)
	_next.pressed.connect(_on_next)
	row.add_child(_next)
	v.add_child(row)
	col.add_child(card)
	_show()


func _build_pages(tech: int) -> void:
	var intro: int = DEFS[id][1]
	for k in range(1, intro + 1):
		var hl := {}
		if id == "rules" and k >= 2 and k <= 4:
			hl = {"house": Array(Sudoku.HOUSES[[4, 13, 22][k - 2]])}
		_pages.append({"title": T.t("lesson." + id), "text": T.t("lesson.%s.%d" % [id, k]), "hl": hl, "action": ""})
	if id == "notes":
		var cand := Sudoku.basic_candidates(game.grid)
		for i in Sudoku.HOUSES[18 + 4]:
			game.notes[i] = cand[i]
		return
	if id == "rules":
		return   # the first move is the next lesson
	var h := Sudoku.find_hint(game.grid, game.solution)
	if h.kind != "steps":
		return
	var shown := Hints.pages(h, false)
	for p: Dictionary in shown:
		var copy := p.duplicate()
		copy.action = ""
		_pages.append(copy)
	var end: Dictionary = shown[-1]
	_pages.append({"title": end.title, "text": T.t("lesson.try", {"d": end.digit}), "hl": {"target": end.cell},
		"action": "try", "cell": end.cell, "digit": end.digit})
	_pages.append({"title": T.t("lesson.done.title"), "text": T.t("lesson.done"), "hl": {}, "action": "done"})


func _show() -> void:
	var p: Dictionary = _pages[_page]
	_count.text = T.t("lesson.page", {"a": _page + 1, "b": _pages.size()})
	_title.text = p.title
	_text.text = p.text
	board.hint = p.hl if not p.hl.is_empty() else {"house": []}
	board.queue_redraw()
	var last := _page == _pages.size() - 1
	_next.visible = p.action != "try"
	_skip.visible = not last
	if last:
		_next.text = T.t("btn.next_lesson") if _following() != "" else T.t("btn.play")
	else:
		_next.text = T.t("btn.next")


func _following() -> String:
	var k := ORDER.find(id)
	if args.get("first", false) and k >= 2:
		return ""   # the first run stops after the three basics and goes to play
	return ORDER[k + 1] if k + 1 < ORDER.size() else ""


func _on_next() -> void:
	main.play("tap")
	if _page == _pages.size() - 1:
		_finish(true)
	else:
		_page += 1
		_show()


func _on_cell(i: int) -> void:
	var p: Dictionary = _pages[_page]
	if p.action != "try":
		return
	if i != p.cell:
		board.shake(i)
		return
	game.grid[i] = p.digit
	game.notes[i] = 0
	board.pop(i)
	main.play("unit")
	main.buzz(10)
	_page += 1
	_show()


func _finish(completed: bool) -> void:
	if completed:
		main.data.lessons[id] = true
	var first: bool = args.get("first", false)
	var nxt := _following() if completed else ""
	if first and nxt == "":
		main.data["intro"] = true
		main.save_data()
		main.start_level(0, 1)
		return
	main.save_data()
	if nxt != "":
		main.go("lesson", {"id": nxt, "first": first})
	else:
		main.go("lessons")


func back() -> void:
	if args.get("first", false):
		_finish(false)
	else:
		main.go("lessons")
