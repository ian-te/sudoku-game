class_name Game
extends RefCounted
## One game in progress: the puzzle, the player's digits and notes, undo, counters.

var key := ""                      # "easy:12", or "random:easy" for a random game
var diff := 0
var level := 0                     # 1-based; 0 for a random game
var given := PackedInt32Array()
var grid := PackedInt32Array()
var notes := PackedInt32Array()    # 9-bit masks
var solution := PackedInt32Array()
var undo: Array = []               # each entry: [cell, old digit, old notes, cell, ...]
var mistakes := 0
var hints := 0
var seconds := 0.0
var done := false
var failed := false                # ended by three mistakes
var result := {}                   # what main.finish returned, once solved


static func create(k: String, d: int, lv: int, puzzle: PackedInt32Array) -> Game:
	var g := Game.new()
	g.key = k
	g.diff = d
	g.level = lv
	g.given = puzzle.duplicate()
	g.grid = puzzle.duplicate()
	g.notes.resize(81)
	g.solution = Sudoku.solution_of(puzzle)
	return g


func to_dict() -> Dictionary:
	return {"key": key, "diff": diff, "level": level, "given": Sudoku.to_text(given),
		"grid": Sudoku.to_text(grid), "notes": Array(notes), "mistakes": mistakes,
		"hints": hints, "seconds": int(seconds)}


static func from_dict(d: Dictionary) -> Game:
	var puzzle := Sudoku.parse(str(d.get("given", "")))
	var g := create(str(d.get("key", "")), int(d.get("diff", 0)), int(d.get("level", 0)), puzzle)
	if g.solution.size() != 81:
		return null
	var saved := Sudoku.parse(str(d.get("grid", "")))
	var n: Array = d.get("notes", [])
	for i in 81:
		if puzzle[i] == 0:
			g.grid[i] = saved[i]
			if i < n.size():
				g.notes[i] = int(n[i]) & Sudoku.ALL
	g.mistakes = int(d.get("mistakes", 0))
	g.hints = int(d.get("hints", 0))
	g.seconds = float(d.get("seconds", 0))
	return g


func is_given(i: int) -> bool:
	return given[i] != 0


func is_wrong(i: int) -> bool:
	return grid[i] != 0 and grid[i] != solution[i]


## Same digit elsewhere in the cell's row, column or box.
func has_conflict(i: int) -> bool:
	if grid[i] == 0:
		return false
	for p in Sudoku.PEERS[i]:
		if grid[p] == grid[i]:
			return true
	return false


func count_digit(d: int) -> int:
	var n := 0
	for v in grid:
		if v == d:
			n += 1
	return n


func empty_count() -> int:
	var n := 0
	for v in grid:
		if v == 0:
			n += 1
	return n


func is_complete() -> bool:
	return grid == solution


## Full, with no digit twice (what "done" looks like when mistakes are not checked).
func house_filled(h: int) -> bool:
	var seen := 0
	for i in Sudoku.HOUSES[h]:
		if grid[i] == 0 or seen & (1 << grid[i]):
			return false
		seen |= 1 << grid[i]
	return true


func house_complete(h: int) -> bool:
	for i in Sudoku.HOUSES[h]:
		if grid[i] != solution[i]:
			return false
	return true


func _remember(cells: Array) -> void:
	var e := []
	for i: int in cells:
		e.append_array([i, grid[i], notes[i]])
	undo.append(e)
	if undo.size() > 400:
		undo.pop_front()


## The cells in i's row, column and box whose notes hold d.
func _noted(i: int, d: int) -> Array:
	var cells := []
	for p in Sudoku.PEERS[i]:
		if grid[p] == 0 and notes[p] & (1 << (d - 1)):
			cells.append(p)
	return cells


## 0: nothing (a given), 1: placed and right, 2: placed and wrong, 3: erased (same digit again).
## A right digit also leaves the notes of its row, column and box; with `tidy_any`
## (mistakes are not checked) any digit does, so that notes give nothing away.
func set_digit(i: int, d: int, tidy_any: bool = false) -> int:
	if is_given(i):
		return 0
	if grid[i] == d:
		_remember([i])
		grid[i] = 0
		return 3
	var tidy := _noted(i, d) if (tidy_any or d == solution[i]) else []
	_remember([i] + tidy)
	grid[i] = d
	notes[i] = 0
	for p: int in tidy:
		notes[p] &= ~(1 << (d - 1))
	return 1 if d == solution[i] else 2


func toggle_note(i: int, d: int) -> bool:
	if is_given(i) or grid[i] != 0:
		return false
	_remember([i])
	notes[i] ^= 1 << (d - 1)
	return true


func erase(i: int) -> bool:
	if is_given(i) or (grid[i] == 0 and notes[i] == 0):
		return false
	_remember([i])
	grid[i] = 0
	notes[i] = 0
	return true


## A hint's placement: the digit goes in and the notes its eliminations rule out go away.
func apply_hint(cell: int, digit: int, elim: Array) -> void:
	var cells := [cell] + _noted(cell, digit)
	for e: int in elim:
		@warning_ignore("integer_division")
		var c := e / 10
		if not cells.has(c):
			cells.append(c)
	_remember(cells)
	for e: int in elim:
		@warning_ignore("integer_division")
		notes[e / 10] &= ~(1 << (e % 10 - 1))
	for p: int in _noted(cell, digit):
		notes[p] &= ~(1 << (digit - 1))
	grid[cell] = digit
	notes[cell] = 0
	hints += 1


func remove_wrong() -> Array:
	var cells := []
	for i in 81:
		if is_wrong(i):
			cells.append(i)
	if not cells.is_empty():
		_remember(cells)
		for i: int in cells:
			grid[i] = 0
	return cells


## Returns the cells that changed.
func undo_last() -> Array:
	if undo.is_empty():
		return []
	var e: Array = undo.pop_back()
	var cells := []
	for k in range(0, e.size(), 3):
		grid[e[k]] = e[k + 1]
		notes[e[k]] = e[k + 2]
		cells.append(e[k])
	return cells


func stars() -> int:
	var slips := mistakes + hints
	return 3 if slips <= 1 else (2 if slips <= 4 else 1)
