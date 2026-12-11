extends SceneTree
## The App Store app preview: about 25 seconds of the game played by this script the
## way a player would, recorded with Godot's movie writer (the picture and the game's
## own sounds). tools/store/video.sh turns the recording into Apple's format.
##
##   xvfb-run godot --rendering-driver opengl3 --path . --resolution 886x1920 \
##       --fixed-fps 30 --write-movie <out.avi> -s tools/store/video.gd -- en|ru
##
## Every awaited frame is one frame of the film. A soft dot shows where the "finger"
## taps. The story: a few digits and a finished box, notes, a hint that explains its
## move, the dark and the plain look, then the rest of the board and three stars.

var g: Node
var dots: Control
var taps: Array = []   # [position, frames left]


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for k in n:
		for t in taps:
			t[1] -= 1
		taps = taps.filter(func(t: Array) -> bool: return t[1] > 0)
		dots.queue_redraw()
		await process_frame


func _tap(at: Vector2, then: int = 7) -> void:
	taps.append([at, 12])
	await _frames(then)


func _centre(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _find(n: Node, test: Callable) -> Node:
	if test.call(n):
		return n
	for c in n.get_children():
		var r := _find(c, test)
		if r:
			return r
	return null


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var lang: String = args[0] if args.size() > 0 else "en"
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	OS.low_processor_usage_mode = false
	g.no_save = true
	g.data = {"settings": g.DEFAULTS.duplicate(), "progress": {"easy": {}}, "games": {}, "stats": {"easy": {"won": 23, "time": 23 * 340, "best": 60, "clean": 9}},
		"lessons": {}, "intro": true, "notes_tip": true, "rate_n": 99}
	for n in range(1, 24):
		g.data.progress.easy[str(n)] = {"stars": 3, "time": 300}
	g.data.settings["lang"] = lang
	g.data.settings["theme"] = "light"
	g.apply_settings()
	dots = Control.new()
	dots.set_anchors_preset(Control.PRESET_FULL_RECT)
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dots.z_index = 100
	dots.draw.connect(func() -> void:
		for t in taps:
			var k: float = t[1] / 12.0
			dots.draw_circle(t[0], 26.0 - 8.0 * k, Color(0.3, 0.2, 0.35, 0.28 * k)))
	g.add_child(dots)

	# the game to play: level Easy 24, part of the way in
	var game := Game.create("easy:24", 0, 24, Sudoku.parse(g.levels[0][23]))
	var empty := []
	for i in 81:
		if game.grid[i] == 0:
			empty.append(i)
	for k in range(0, empty.size(), 4):
		game.grid[empty[k]] = game.solution[empty[k]]
	game.seconds = 95
	g.data.games[game.key] = game.to_dict()
	g.data["last"] = game.key

	# home, then into the game
	g.go("home")
	await _frames(30)
	var play := _find(g._screen, func(n: Node) -> bool: return n is Button and n.text.contains("24"))
	if play:
		await _tap(_centre(play), 9)
	g.go("game", {"game": game})
	await _frames(22)
	var s: GameScreen = g._screen

	# a box with two or three cells left: fill it, the last digit sends a wave over it
	var box: Array = []
	for h in range(18, 27):
		var open := []
		for i in Sudoku.HOUSES[h]:
			if game.grid[i] == 0:
				open.append(i)
		if open.size() >= 2 and open.size() <= 3 and open.size() > box.size():
			box = open
	for i: int in box:
		await _tap(_centre_cell(s, i), 9)
		s._on_cell(i)
		await _frames(8)
		await _tap(_centre(s._pad[game.solution[i] - 1]), 4)
		s._on_digit(game.solution[i])
		await _frames(16)
	await _frames(22)

	# notes: two pencil marks in a cell
	var cand := Sudoku.basic_candidates(game.grid)
	var noted := -1
	for i in 81:
		if game.grid[i] == 0 and Sudoku.POP[cand[i]] == 2:
			noted = i
			break
	if noted >= 0:
		await _tap(_centre(s._tools[2]), 5)
		s._on_notes()
		await _frames(12)
		await _tap(_centre_cell(s, noted), 5)
		s._on_cell(noted)
		await _frames(9)
		for d: int in Sudoku.digits_of(cand[noted]):
			await _tap(_centre(s._pad[d - 1]), 4)
			s._on_digit(d)
			await _frames(12)
		await _frames(10)
		await _tap(_centre(s._tools[2]), 5)
		s._on_notes()
		s._on_cell(noted)   # nothing selected
		await _frames(12)

	# a hint: where to look, why, and the digit
	await _tap(_centre(s._tools[3]), 5)
	s._on_hint()
	await _frames(48)
	while not s._pages.is_empty():
		var last: bool = s._pages[s._page].action != ""
		await _tap(_centre(s._sheet_next), 5)
		s._hint_next()
		await _frames(26 if last else 84)

	# the same board in the dark theme and in the plain look
	g.set_setting("theme", "dark")
	await _frames(40)
	g.set_setting("style", "mono")
	g.set_setting("theme", "light")
	await _frames(40)
	g.set_setting("style", "marmalade")
	await _frames(16)
	s = g._screen

	# the rest of the board, quickly, to the end
	for i in 81:
		if game.grid[i] == 0:
			s._on_cell(i)
			if s.board.sel != i:
				s._on_cell(i)
			s._on_digit(game.solution[i])
			await _frames(3)
	await _frames(120)
	quit()


func _centre_cell(s: GameScreen, i: int) -> Vector2:
	return s.board.global_position + s.board.cell_rect(i).get_center()
