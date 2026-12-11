class_name Menus
extends Control
## Every screen that is a column of things: home, the level list, random game,
## lessons, statistics, settings.

var main: Node
var kind := "home"
var args := {}

var _col: VBoxContainer
var _margin: MarginContainer
var _scroll: ScrollContainer
var _top: MarginContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	_top = MarginContainer.new()
	_top.add_theme_constant_override("margin_top", 4)
	root.add_child(_top)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_scroll)
	_margin = MarginContainer.new()
	_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_margin.add_theme_constant_override("margin_top", 6)
	_margin.add_theme_constant_override("margin_bottom", 24)
	_scroll.add_child(_margin)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 12)
	_margin.add_child(_col)
	resized.connect(_fit)
	_fit()
	match kind:
		"levels": _levels()
		"random": _random()
		"lessons": _lessons()
		"stats": _stats()
		"settings": _settings()
		_: _home()


func _fit() -> void:
	var side := maxf(16.0, (size.x - 460.0) / 2.0)
	_margin.add_theme_constant_override("margin_left", int(side))
	_margin.add_theme_constant_override("margin_right", int(side))
	_top.add_theme_constant_override("margin_left", int(side) - 8)
	_top.add_theme_constant_override("margin_right", int(side))


func back() -> void:
	if kind != "home":
		main.go("home")


func _header(title: String, right: Button = null) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var b := UI.icon_button("back")
	b.pressed.connect(back)
	row.add_child(b)
	var l := UI.label(title, 22, "text", 900)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	if right:
		row.add_child(right)
	_top.add_child(row)


func _section(text: String) -> void:
	var l := UI.label(text, 12, "muted", 900)
	l.uppercase = true
	_col.add_child(UI.spacer(2))
	_col.add_child(l)


func _big(text: String, kind_: String, icon: String, action: Callable) -> Button:
	var b := UI.button(text, kind_, 17)
	b.custom_minimum_size = Vector2(0, 56)
	if icon != "":
		b.icon = UI.icon(icon)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 22)
		b.add_theme_constant_override("h_separation", 10)
	b.pressed.connect(func() -> void:
		main.play("tap")
		action.call())
	_col.add_child(b)
	return b


# ---------------------------------------------------------------- home

func _home() -> void:
	var top := HBoxContainer.new()
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", -2)
	titles.add_child(UI.label(T.t("app"), 38, "text", 900))
	titles.add_child(UI.label(T.t("app.sub"), 14, "muted", 700))
	top.add_child(titles)
	var gear := UI.icon_button("gear", "tile")
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear.pressed.connect(func() -> void: main.go("settings"))
	top.add_child(gear)
	_col.add_child(UI.spacer(10))
	_col.add_child(top)
	_col.add_child(UI.spacer(6))

	var last: String = main.data.get("last", "")
	var g: Game = main.saved_game(last) if last != "" else null
	if g != null:
		_big(T.t("home.continue", {"name": main.level_name(g.diff, g.level)}), "pink", "play", func() -> void: main.resume_last())
	else:
		var d: int = main.last_diff()
		var n: int = main.next_level(d)
		if n == 0:
			n = 1
		_big(T.t("home.play", {"name": main.level_name(d, n)}), "pink", "play", func() -> void: main.start_level(d, n))

	_section(T.t("home.levels"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_col.add_child(grid)
	for d in 4:
		var b := UI.button("", "tile")
		b.custom_minimum_size = Vector2(0, 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			main.play("tap")
			main.go("levels", {"diff": d}))
		var v := VBoxContainer.new()
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 14
		v.offset_right = -14
		v.offset_top = 10
		v.offset_bottom = -14
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 2)
		v.add_child(UI.label(T.t("diff.%d" % d), 18, "text", 900))
		var solved: int = main.solved_count(d)
		var total: int = main.level_count(d)
		v.add_child(UI.label(T.t("home.count", {"a": solved, "b": total}), 13, "muted", 700))
		v.add_child(UI.spacer(0, true))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		bar.max_value = total
		bar.value = solved
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_theme_stylebox_override("background", UI.box(UI.col("peer"), 3))
		bar.add_theme_stylebox_override("fill", UI.box(UI.col("mint"), 3))
		v.add_child(bar)
		b.add_child(v)
		grid.add_child(b)

	_col.add_child(UI.spacer(2))
	_big(T.t("random.title"), "tile", "dice", func() -> void: main.go("random"))
	_big(T.t("home.learn"), "tile", "book", func() -> void: main.go("lessons"))
	_big(T.t("home.stats"), "tile", "chart", func() -> void: main.go("stats"))


# ---------------------------------------------------------------- levels

func _segment(labels: Array, current: int, pick: Callable, font_size: int = 14) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for i in labels.size():
		var b := UI.button(labels[i], "pink" if i == current else "tile", font_size, 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 42)
		b.clip_text = true
		for sb_name in ["normal", "hover", "pressed", "disabled"]:
			var sb: StyleBoxFlat = b.get_theme_stylebox(sb_name)
			sb.content_margin_left = 2
			sb.content_margin_right = 2
		b.pressed.connect(func() -> void:
			main.play("tap")
			pick.call(i))
		row.add_child(b)
	return row


func _levels() -> void:
	var diff: int = clampi(int(args.get("diff", 0)), 0, 3)
	_header(T.t("home.levels"))
	_col.add_child(_segment([T.t("diff.0"), T.t("diff.1"), T.t("diff.2"), T.t("diff.3")], diff,
		func(i: int) -> void: main.go("levels", {"diff": i}), 13))
	var total: int = main.level_count(diff)
	var nxt: int = main.next_level(diff)
	if nxt > 0:
		_big(T.t("levels.next", {"n": nxt}), "pink", "play", func() -> void: main.start_level(diff, nxt))
	else:
		_col.add_child(UI.label(T.t("levels.all", {"n": total}), 15, "hint_title", 800))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_col.add_child(grid)
	var p: Dictionary = main.progress(diff)
	var target: Control = null
	for n in range(1, total + 1):
		var done := p.has(str(n))
		var started: bool = main.has_saved("%s:%d" % [main.DIFFS[diff], n])
		var b := UI.button(str(n), "mint" if done else ("sel" if started else "tile"), 16, 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 56)
		b.pressed.connect(func() -> void:
			main.play("tap")
			main.start_level(diff, n))
		if done:
			var stars := HBoxContainer.new()
			stars.alignment = BoxContainer.ALIGNMENT_CENTER
			stars.add_theme_constant_override("separation", 1)
			stars.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
			stars.offset_top = -19
			stars.offset_bottom = -8
			stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for k in 3:
				var s := TextureRect.new()
				s.texture = UI.icon("star")
				s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				s.custom_minimum_size = Vector2(10, 10)
				s.modulate = UI.col("on_mint") if k < int(p[str(n)].get("stars", 1)) else Color(UI.col("on_mint"), 0.2)
				stars.add_child(s)
			b.add_child(stars)
			var sb: StyleBoxFlat = b.get_theme_stylebox("normal")
			sb.content_margin_bottom = 18
			sb.content_margin_top = 2
		if n == nxt:
			target = b
		grid.add_child(b)
	if target:
		await get_tree().process_frame
		await get_tree().process_frame
		if is_instance_valid(target):
			_scroll.scroll_vertical = int(maxf(0.0, target.global_position.y - _scroll.global_position.y - _scroll.size.y * 0.4))


func _random() -> void:
	_header(T.t("random.title"))
	_col.add_child(UI.wrap(UI.label(T.t("random.sub"), 15, "muted", 700)))
	for d in 4:
		if main.has_saved(main.random_key(d)):
			_big(T.t("home.continue", {"name": main.level_name(d, 0)}), "pink", "play", func() -> void: main.start_random(d, false))
	_section(T.t("random.new"))
	for d in 4:
		_big(T.t("diff.%d" % d), "tile", "dice", func() -> void: main.start_random(d))


# ---------------------------------------------------------------- lessons, statistics

func _lessons() -> void:
	_header(T.t("lessons"))
	for id: String in LessonScreen.ORDER:
		var b := _big(T.t("lesson." + id), "tile", "check" if main.data.lessons.has(id) else "book",
			func() -> void: main.go("lesson", {"id": id}))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if main.data.lessons.has(id):
			b.add_theme_color_override("icon_normal_color", UI.col("mint_shadow"))


func _stats() -> void:
	_header(T.t("home.stats"))
	for d in 4:
		var st: Dictionary = main.data.stats.get(main.DIFFS[d], {})
		var card := UI.panel()
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		v.add_child(UI.label(T.t("diff.%d" % d), 18, "text", 900))
		var won := int(st.get("won", 0))
		var rows := [
			[T.t("stats.solved"), "%d" % won],
			[T.t("stats.best"), UI.time_text(float(st.get("best", 0))) if won > 0 else "–"],
			[T.t("stats.avg"), UI.time_text(float(st.get("time", 0)) / won) if won > 0 else "–"],
			[T.t("stats.clean"), "%d" % int(st.get("clean", 0))],
		]
		for r: Array in rows:
			var row := HBoxContainer.new()
			var a := UI.label(r[0], 14, "muted", 700)
			a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(a)
			row.add_child(UI.label(r[1], 15, "text", 800))
			v.add_child(row)
		_col.add_child(card)


# ---------------------------------------------------------------- settings

func _toggle(key: String, label: String) -> void:
	var row := HBoxContainer.new()
	var l := UI.label(label, 16, "text", 700)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var on: bool = main.setting(key)
	var b := UI.button(T.t("on") if on else T.t("off"), "mint" if on else "tile", 14, 12)
	b.custom_minimum_size = Vector2(72, 40)
	b.pressed.connect(func() -> void:
		main.set_setting(key, not on)
		main.play("tap"))
	row.add_child(b)
	_col.add_child(row)


func _settings() -> void:
	_header(T.t("settings"))
	_section(T.t("set.style"))
	var styles := ["marmalade", "mono"]
	_col.add_child(_segment([T.t("set.style.marmalade"), T.t("set.style.mono")], styles.find(main.setting("style")),
		func(i: int) -> void: main.set_setting("style", styles[i])))
	_section(T.t("set.theme"))
	var themes := ["auto", "light", "dark"]
	_col.add_child(_segment([T.t("set.auto"), T.t("set.light"), T.t("set.dark")], themes.find(main.setting("theme")),
		func(i: int) -> void: main.set_setting("theme", themes[i])))
	_section(T.t("set.board"))
	var boards := ["auto", "tiles", "plates", "lines"]
	_col.add_child(_segment([T.t("set.auto"), T.t("set.board.tiles"), T.t("set.board.plates"), T.t("set.board.lines")],
		boards.find(main.setting("board")), func(i: int) -> void: main.set_setting("board", boards[i]), 13))
	_section(T.t("set.lang"))
	var langs := ["auto", "ru", "en"]
	_col.add_child(_segment([T.t("set.auto"), "Русский", "English"], langs.find(main.setting("lang")),
		func(i: int) -> void: main.set_setting("lang", langs[i])))
	_section(T.t("set.check"))
	var checks := ["highlight", "strict", "off"]
	var check: String = main.setting("check")
	_col.add_child(_segment([T.t("set.check.highlight"), T.t("set.check.strict"), T.t("set.check.off")], checks.find(check),
		func(i: int) -> void: main.set_setting("check", checks[i]), 13))
	_col.add_child(UI.wrap(UI.label(T.t("set.check.%s.d" % check), 13, "muted", 700)))
	_col.add_child(UI.spacer(4))
	_toggle("sound", T.t("set.sound"))
	_toggle("haptics", T.t("set.haptics"))
	_toggle("timer", T.t("set.timer"))
	_toggle("same", T.t("set.same"))
	_col.add_child(UI.spacer(10))
	var reset := UI.button(T.t("set.reset"), "tile", 15)
	reset.custom_minimum_size = Vector2(0, 48)
	var armed := [false]
	reset.pressed.connect(func() -> void:
		if armed[0]:
			main.reset_progress()
			main.go("home")
		else:
			armed[0] = true
			reset.text = T.t("set.reset.sure")
			reset.add_theme_color_override("font_color", UI.col("err")))
	_col.add_child(reset)
	if main.APP_STORE_ID != "" and OS.has_feature("ios"):
		_col.add_child(UI.spacer(6))
		_col.add_child(UI.wrap(UI.label(T.t("rate.note"), 13, "muted", 700)))
		_big(T.t("rate.btn"), "tile", "star", func() -> void: OS.shell_open(main.rate_url()))
	var ver := UI.label(T.t("set.version", {"v": ProjectSettings.get_setting("application/config/version")}), 12, "muted", 700)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_col.add_child(ver)
