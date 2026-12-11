extends RefCounted
## Checks run by CI (godot --headless --path . -- --selftest): every level has one
## solution and needs exactly the techniques its difficulty promises, the hint
## finder can talk a player through whole puzzles in both languages, saving and
## undo work, and every screen builds.

static var _fail := 0


static func check(ok: bool, what: String) -> void:
	if not ok:
		_fail += 1
		printerr("FAIL: " + what)


static func run(main: Node) -> int:
	_fail = 0
	main.set("data", {"settings": main.DEFAULTS.duplicate(), "progress": {}, "games": {}, "stats": {}, "lessons": {}, "intro": true})
	_levels(main)
	_hints(main)
	_texts()
	_game(main)
	_screens(main)
	_play(main)
	print("selftest: %s" % ("ok" if _fail == 0 else "%d failures" % _fail))
	return _fail


static func _levels(main: Node) -> void:
	var seen := {}
	for d in 4:
		check(main.levels[d].size() >= 200, "%s has %d levels" % [main.DIFFS[d], main.levels[d].size()])
		for n in main.levels[d].size():
			var text: String = main.levels[d][n]
			var where := "%s %d" % [main.DIFFS[d], n + 1]
			check(not seen.has(text), where + " is a duplicate")
			seen[text] = true
			var g := Sudoku.parse(text)
			check(Sudoku.solve_count(g, 2) == 1, where + " does not have exactly one solution")
			var gr := Sudoku.grade(g, Sudoku.DIFF_MAX[d])
			check(gr.ok, where + " needs a technique beyond its difficulty")
			check(gr.max >= Sudoku.DIFF_NEED[d], where + " is easier than its difficulty")
	for tech in Sudoku.TECH_COUNT:
		check(main.examples.has(tech), "no lesson example for technique %d" % tech)
		if main.examples.has(tech):
			var g := Sudoku.parse(main.examples[tech])
			var h := Sudoku.find_hint(g, Sudoku.solution_of(g))
			check(h.kind == "steps" and h.steps[0].tech == tech, "the example for technique %d shows another one" % tech)


static func _hints(main: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for d in 4:
		for n in range(0, main.levels[d].size(), 15):
			var g := Sudoku.parse(main.levels[d][n])
			if n % 30 == 0:
				g = Sudoku.scramble(g, rng)
				check(Sudoku.grade(g, Sudoku.DIFF_MAX[d]).ok, "a scrambled %s level got harder" % main.DIFFS[d])
			var game := Game.create("t", d, 0, g)
			var guard := 0
			while not game.is_complete() and guard < 90:
				guard += 1
				var h := Sudoku.find_hint(game.grid, game.solution)
				check(h.kind == "steps", "%s %d: the hint gave up" % [main.DIFFS[d], n + 1])
				if h.kind != "steps":
					break
				for lang in 2:
					T.lang = lang
					var pages := Hints.pages(h)
					var last: Dictionary = pages[-1]
					check(last.action == "place" and game.solution[last.cell] == last.digit, "a hint places a wrong digit")
					for p: Dictionary in pages:
						check(p.text != "" and not p.text.contains("{"), "hint text not filled in: " + p.text)
				var end: Dictionary = h.steps[-1]
				game.apply_hint(end.cell, end.digit, [])
			check(game.is_complete(), "%s %d: hints did not finish the puzzle" % [main.DIFFS[d], n + 1])
	var g2 := Sudoku.parse(main.levels[0][0])
	var sol := Sudoku.solution_of(g2)
	var cell := g2.find(0)
	g2[cell] = sol[cell] % 9 + 1
	check(Sudoku.find_hint(g2, sol).kind == "mistake", "a wrong digit is not reported")


static func _texts() -> void:
	for k: String in T.S:
		var v: Array = T.S[k]
		check(v.size() == 2 and v[0] != "" and v[1] != "", "text %s lacks a language" % k)
	for id: String in LessonScreen.ORDER:
		check(T.S.has("lesson." + id), "lesson %s has no title" % id)
		for n in range(1, LessonScreen.DEFS[id][1] + 1):
			check(T.S.has("lesson.%s.%d" % [id, n]), "lesson %s lacks page %d" % [id, n])
	T.lang = 0


static func _game(main: Node) -> void:
	var game := Game.create("easy:1", 0, 1, Sudoku.parse(main.levels[0][0]))
	var cell := game.grid.find(0)
	var right := game.solution[cell]
	check(game.set_digit(cell, right % 9 + 1) == 2, "a wrong digit is taken as right")
	check(game.set_digit(cell, right) == 1, "the right digit is taken as wrong")
	check(game.set_digit(game.given.find(right), 5) == 0, "a given can be changed")
	var other := game.grid.find(0)
	game.toggle_note(other, 3)
	game.toggle_note(other, 7)
	check(game.notes[other] == (1 << 2 | 1 << 6), "notes are not kept")
	var copy := Game.from_dict(JSON.parse_string(JSON.stringify(game.to_dict())))
	check(copy != null and copy.grid == game.grid and copy.notes == game.notes, "a saved game comes back different")
	game.undo_last()
	game.undo_last()
	game.undo_last()
	game.undo_last()
	check(game.grid == game.given and game.notes[other] == 0, "undo does not get back to the start")
	# a right digit tidies the notes around it, a wrong one does not, undo brings them back
	var peer := -1
	for p in Sudoku.PEERS[cell]:
		if game.grid[p] == 0:
			peer = p
			break
	var wrong := right % 9 + 1
	game.toggle_note(peer, right)
	game.toggle_note(peer, wrong)
	game.set_digit(cell, wrong)
	check(game.notes[peer] == (1 << (right - 1) | 1 << (wrong - 1)), "a wrong digit removes notes")
	game.set_digit(cell, right)
	check(game.notes[peer] == 1 << (wrong - 1), "a right digit does not leave the notes around it")
	game.undo_last()
	check(game.notes[peer] == (1 << (right - 1) | 1 << (wrong - 1)) and game.grid[cell] == wrong, "undo does not restore tidied notes")
	for i in 81:
		game.grid[i] = game.solution[i]
	check(game.is_complete() and game.stars() == 3, "a solved game is not seen as solved")


## Plays a level on the real game screen through its own tap handlers.
static func _play(main: Node) -> void:
	main.data.settings["check"] = "highlight"
	main.start_level(1, 3)
	var s: GameScreen = main.get("_screen")
	var g := s.game
	var empty := []
	for i in 81:
		if g.grid[i] == 0:
			empty.append(i)
	# cell first, a wrong digit, then the right one over it
	var a: int = empty[0]
	s._on_cell(a)
	s._on_digit(g.solution[a] % 9 + 1)
	check(g.mistakes == 1 and g.is_wrong(a), "a wrong digit is not counted")
	s._on_digit(g.solution[a])
	check(g.grid[a] == g.solution[a], "the right digit does not replace a wrong one")
	# notes
	var b: int = empty[1]
	s._on_cell(b)
	s._on_notes()
	s._on_digit(4)
	s._on_digit(6)
	s._on_digit(4)
	check(g.grid[b] == 0 and g.notes[b] == 1 << 5, "notes mode does not toggle notes")
	s._on_notes()
	s._on_erase()
	check(g.notes[b] == 0, "the eraser leaves notes")
	s._on_undo()
	check(g.notes[b] == 1 << 5, "undo does not bring notes back")
	# digit first
	s._on_cell(b)   # deselect
	var d: int = g.solution[b]
	s._on_digit(d)
	check(s.board.armed == d, "a digit with no cell selected is not armed")
	s._on_cell(b)
	check(g.grid[b] == d, "an armed digit is not placed by tapping a cell")
	s._on_digit(d)
	check(s.board.armed == 0, "tapping the armed digit again does not put it down")
	# a hint, to the end
	s._on_hint()
	var guard := 0
	while not s._pages.is_empty() and guard < 10:
		guard += 1
		s._hint_next()
	check(g.hints == 1, "a hint did not place its digit")
	# the saved game comes back
	s.leave()
	var again: Game = main.saved_game(g.key)
	check(again != null and again.grid == g.grid and again.mistakes == 1, "the game is not saved on leaving")
	# the rest
	for i: int in empty:
		if g.grid[i] == 0:
			s._on_cell(i)
			if s.board.sel != i:
				s._on_cell(i)
			s._on_digit(g.solution[i])
	check(g.done and main.progress(1).has("3"), "finishing a level is not recorded")
	check(not main.has_saved(g.key), "a finished game is still saved as in progress")
	# the rating prompt: not after one game, not below three stars, not twice in a row
	check(not main.rating_due(3, 1e9), "a rating is asked for after the first game")
	main.data.stats["easy"] = {"won": 5}
	check(main.rating_due(3, 1e9) and not main.rating_due(2, 1e9), "the rating prompt does not wait for a three-star game")
	main.rating_moment(3)
	check(int(main.data.get("rate_n", 0)) == 1 and not main.rating_due(3, Time.get_unix_time_from_system() + 86400.0), "a rating is asked for again the next day")
	check(main.rating_due(3, Time.get_unix_time_from_system() + 41 * 86400.0), "a rating is never asked for again")
	check(main.next_level(1) == 1, "the next level is not the first unsolved one")
	# three mistakes in strict mode end the game
	main.data.settings["check"] = "strict"
	main.start_level(0, 2)
	s = main.get("_screen")
	g = s.game
	var c: int = g.grid.find(0)
	s._on_cell(c)
	for k in 3:
		s._on_digit((g.solution[c] + k) % 9 + 1 if (g.solution[c] + k) % 9 + 1 != g.solution[c] else (g.solution[c] + 4) % 9 + 1)
		if g.grid[c] == 0:
			s._on_digit((g.solution[c] + 5) % 9 + 1)
	check(g.mistakes >= 3 and g.done, "three mistakes do not end a strict game")
	main.data.settings["check"] = "highlight"


static func _screens(main: Node) -> void:
	for look in 4:
		UI.set_dark(look % 2 == 1, look >= 2)
		Board.layout = ["tiles", "plates", "lines", "plates"][look]
		for k: String in UI.LIGHT:
			check(UI.P.has(k), "a palette lacks the colour " + k)
		for lang in 2:
			T.lang = lang
			for s: Array in [["home", {}], ["levels", {"diff": 2}], ["random", {}], ["lessons", {}], ["stats", {}], ["settings", {}]]:
				main.go(s[0], s[1])
			for id: String in LessonScreen.ORDER:
				main.go("lesson", {"id": id})
			main.go("game", {"game": Game.create("x", 3, 0, Sudoku.parse(main.levels[3][5]))})
	T.lang = 0
	UI.set_dark(false)
