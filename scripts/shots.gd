extends RefCounted
## Screenshots of the screens with made-up progress, for looking at the design:
## godot --path . --resolution 800x1600 -- --shot=game_hint --out=/tmp/a.png [--dark] [--lang=ru]
## Shots: home levels random lessons stats settings lesson lesson_rules lesson_notes lesson_pointing lesson_xwing
## game game_notes game_hint game_chain win

static func run(main: Node, shot: String, args: Array) -> void:
	var out := "shot.png"
	OS.low_processor_usage_mode = false
	for a: String in args:
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--lang="):
			main.data.settings["lang"] = a.trim_prefix("--lang=")
		elif a == "--dark":
			main.data.settings["theme"] = "dark"
		elif a.begins_with("--board="):
			main.data.settings["board"] = a.trim_prefix("--board=")
		elif a == "--mono":
			main.data.settings["style"] = "mono"
	main.data["intro"] = true
	main.data["progress"] = {"easy": {}, "medium": {}}
	for n in range(1, 24):
		main.data.progress.easy[str(n)] = {"stars": 3 if n % 4 else 2, "time": 300 + n}
	for n in range(1, 6):
		main.data.progress.medium[str(n)] = {"stars": 3 - n % 3, "time": 500 + n}
	main.data["stats"] = {"easy": {"won": 23, "time": 23 * 340, "best": 188, "clean": 9}, "medium": {"won": 5, "time": 5 * 610, "best": 472, "clean": 1}}
	main.data["lessons"] = {"rules": true, "last": true, "place": true}
	main.apply_settings()

	var game := Game.create("easy:24", 0, 24, Sudoku.parse(main.levels[0][23]))
	var empty := []
	for i in 81:
		if game.grid[i] == 0:
			empty.append(i)
	for k in range(0, empty.size(), 3):
		game.grid[empty[k]] = game.solution[empty[k]]
	var cand := Sudoku.basic_candidates(game.grid)
	for k in range(1, empty.size(), 5):
		if game.grid[empty[k]] == 0:
			game.notes[empty[k]] = cand[empty[k]]
	game.seconds = 272
	match shot:
		"home", "random", "lessons", "stats", "settings":
			main.data.games[game.key] = game.to_dict()
			main.data["last"] = game.key
			main.go(shot)
		"levels":
			main.data.games[game.key] = game.to_dict()
			main.go("levels", {"diff": 0})
			for k in 4:
				await main.get_tree().process_frame
			main._screen._scroll.scroll_vertical = 0
		"lesson":
			main.go("lesson", {"id": "place"})
			await main.get_tree().process_frame
			for k in 3:
				main._screen._on_next()
		"lesson_xwing", "lesson_notes", "lesson_rules", "lesson_pointing":
			main.go("lesson", {"id": shot.trim_prefix("lesson_")})
			await main.get_tree().process_frame
			main._screen._on_next()
		_:
			if shot == "game_chain":
				game = Game.create("expert:7", 3, 7, Sudoku.parse(main.examples[5]))
			main.go("game", {"game": game})
			await main.get_tree().process_frame
			var s: GameScreen = main._screen
			if shot == "game":
				game.mistakes = 1
				var wrong: int = game.grid.find(0)
				game.grid[wrong] = game.solution[wrong] % 9 + 1
				s._on_cell(empty[3])
			elif shot == "game_notes":
				main.data["notes_tip"] = true   # no "notes are on" banner over the board
				s._on_notes()
				s._on_digit(game.solution[empty[4]])
			elif shot == "game_hint":
				s._on_hint()
				s._hint_next()
			elif shot == "game_chain":
				s._on_hint()
				s._hint_next()
			elif shot == "win":
				for i in 81:
					game.grid[i] = game.solution[i]
				s._win(40)
				await main.get_tree().create_timer(1.6).timeout
	await main.get_tree().create_timer(0.7).timeout
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(out)
	main.get_tree().quit()
