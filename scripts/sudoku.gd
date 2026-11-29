class_name Sudoku
extends RefCounted
## Sudoku logic with no UI: a brute-force solver (uniqueness), a solver that works
## the way a person does (named techniques, easiest first), the generator and grader
## built on it, and the hint finder. Grids are PackedInt32Array(81) of digits, 0 for
## empty; candidates are 9-bit masks (bit d-1 for digit d).

const T_FULL_HOUSE := 0
const T_HIDDEN_SINGLE := 1
const T_NAKED_SINGLE := 2
const T_POINTING := 3
const T_CLAIMING := 4
const T_NAKED_PAIR := 5
const T_HIDDEN_PAIR := 6
const T_NAKED_TRIPLE := 7
const T_XWING := 8
const TECH_COUNT := 9
const TECH_WEIGHT := [1, 2, 4, 30, 35, 60, 90, 110, 150]
const ALL := 511

## Difficulty: the hardest technique a puzzle may need, the easiest of the hard ones
## it must need at least once, and how many givens to stop digging at.
const DIFFS := ["easy", "medium", "hard", "expert"]
const DIFF_MAX := [T_HIDDEN_SINGLE, T_NAKED_SINGLE, T_CLAIMING, T_XWING]
const DIFF_NEED := [0, 0, T_POINTING, T_NAKED_PAIR]
const DIFF_GIVENS := [[36, 45], [28, 33], [22, 28], [22, 27]]

static var HOUSES: Array[PackedInt32Array] = []   # 0-8 rows, 9-17 columns, 18-26 boxes
static var PEERS: Array[PackedInt32Array] = []
static var POP := PackedInt32Array()
static var LOW := PackedInt32Array()               # digit of the lowest set bit


static func _static_init() -> void:
	POP.resize(512)
	LOW.resize(512)
	for m in 512:
		var n := 0
		var low := 0
		for b in 9:
			if m & (1 << b):
				n += 1
				if low == 0:
					low = b + 1
		POP[m] = n
		LOW[m] = low
	for h in 27:
		HOUSES.append(PackedInt32Array())
	for i in 81:
		@warning_ignore("integer_division")
		var r := i / 9
		var c := i % 9
		HOUSES[r].append(i)
		HOUSES[9 + c].append(i)
		HOUSES[18 + box_of(i)].append(i)
	for i in 81:
		var p := PackedInt32Array()
		for h: int in [row_of(i), 9 + col_of(i), 18 + box_of(i)]:
			for j in HOUSES[h]:
				if j != i and not p.has(j):
					p.append(j)
		PEERS.append(p)


static func row_of(i: int) -> int:
	@warning_ignore("integer_division")
	return i / 9


static func col_of(i: int) -> int:
	return i % 9


static func box_of(i: int) -> int:
	@warning_ignore("integer_division")
	return (i / 27) * 3 + (i % 9) / 3


static func parse(s: String) -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(81)
	for i in mini(81, s.length()):
		var ch := s.unicode_at(i)
		g[i] = ch - 48 if ch >= 49 and ch <= 57 else 0
	return g


static func to_text(g: PackedInt32Array) -> String:
	var s := ""
	for v in g:
		s += str(v)
	return s


static func digits_of(mask: int) -> Array:
	var a := []
	for d in range(1, 10):
		if mask & (1 << (d - 1)):
			a.append(d)
	return a


# ---------------------------------------------------------------- brute force

## Counts solutions up to `limit`. The first one found is written to `out` (81 long)
## if given. With `rng` the digits are tried in random order (for random full grids).
static func solve_count(grid: PackedInt32Array, limit: int, out: PackedInt32Array = PackedInt32Array(),
		rng: RandomNumberGenerator = null) -> int:
	var g := grid.duplicate()
	var used := PackedInt32Array()
	used.resize(27)
	for i in 81:
		var v := g[i]
		if v:
			var bit := 1 << (v - 1)
			var r := row_of(i)
			var c := 9 + col_of(i)
			var b := 18 + box_of(i)
			if (used[r] | used[c] | used[b]) & bit:
				return 0
			used[r] |= bit
			used[c] |= bit
			used[b] |= bit
	return _bt(g, used, limit, out, rng)


static func _bt(g: PackedInt32Array, used: PackedInt32Array, limit: int, out: PackedInt32Array,
		rng: RandomNumberGenerator) -> int:
	var best := -1
	var best_mask := 0
	var best_n := 10
	for i in 81:
		if g[i] == 0:
			var m := ALL & ~(used[row_of(i)] | used[9 + col_of(i)] | used[18 + box_of(i)])
			var n := POP[m]
			if n < best_n:
				best_n = n
				best = i
				best_mask = m
				if n <= 1:
					break
	if best < 0:
		if out.size() == 81:
			for i in 81:
				out[i] = g[i]
		return 1
	if best_n == 0:
		return 0
	var r := row_of(best)
	var c := 9 + col_of(best)
	var b := 18 + box_of(best)
	var ds := digits_of(best_mask)
	if rng:
		for k in range(ds.size() - 1, 0, -1):
			var j := rng.randi_range(0, k)
			var t = ds[k]
			ds[k] = ds[j]
			ds[j] = t
	var found := 0
	for d: int in ds:
		var bit := 1 << (d - 1)
		g[best] = d
		used[r] |= bit
		used[c] |= bit
		used[b] |= bit
		found += _bt(g, used, limit - found, PackedInt32Array() if found > 0 else out, rng)
		used[r] &= ~bit
		used[c] &= ~bit
		used[b] &= ~bit
		g[best] = 0
		if found >= limit:
			break
	return found


static func solution_of(grid: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(81)
	if solve_count(grid, 1, out) == 0:
		return PackedInt32Array()
	return out


# ---------------------------------------------------------------- candidates

static func basic_candidates(g: PackedInt32Array) -> PackedInt32Array:
	var used := PackedInt32Array()
	used.resize(27)
	for i in 81:
		if g[i]:
			var bit := 1 << (g[i] - 1)
			used[row_of(i)] |= bit
			used[9 + col_of(i)] |= bit
			used[18 + box_of(i)] |= bit
	var c := PackedInt32Array()
	c.resize(81)
	for i in 81:
		if g[i] == 0:
			c[i] = ALL & ~(used[row_of(i)] | used[9 + col_of(i)] | used[18 + box_of(i)])
	return c


static func place(g: PackedInt32Array, c: PackedInt32Array, cell: int, d: int) -> void:
	g[cell] = d
	c[cell] = 0
	var nbit := ~(1 << (d - 1))
	for p in PEERS[cell]:
		c[p] &= nbit


static func apply_step(g: PackedInt32Array, c: PackedInt32Array, s: Dictionary) -> void:
	if s.cell >= 0:
		place(g, c, s.cell, s.digit)
	else:
		for e: int in s.elim:
			@warning_ignore("integer_division")
			c[e / 10] &= ~(1 << (e % 10 - 1))


# ---------------------------------------------------------------- techniques

static func _step(tech: int) -> Dictionary:
	return {"tech": tech, "cell": -1, "digit": 0, "house": -1, "house2": -1,
		"cells": [], "digits": [], "elim": [], "houses": []}


## The easiest next step no harder than `max_tech`, or {} if there is none.
static func find_step(g: PackedInt32Array, c: PackedInt32Array, max_tech: int) -> Dictionary:
	var s := _full_house(g, c)
	if s.is_empty() and max_tech >= T_HIDDEN_SINGLE: s = _hidden_single(c)
	if s.is_empty() and max_tech >= T_NAKED_SINGLE: s = _naked_single(g, c)
	if s.is_empty() and max_tech >= T_POINTING: s = _pointing(c)
	if s.is_empty() and max_tech >= T_CLAIMING: s = _claiming(c)
	if s.is_empty() and max_tech >= T_NAKED_PAIR: s = _naked_pair(c)
	if s.is_empty() and max_tech >= T_HIDDEN_PAIR: s = _hidden_pair(c)
	if s.is_empty() and max_tech >= T_NAKED_TRIPLE: s = _naked_triple(c)
	if s.is_empty() and max_tech >= T_XWING: s = _xwing(c)
	return s


static func _full_house(g: PackedInt32Array, c: PackedInt32Array) -> Dictionary:
	for h in 27:
		var n := 0
		var last := -1
		for i in HOUSES[h]:
			if g[i] == 0:
				n += 1
				last = i
				if n > 1:
					break
		if n == 1 and POP[c[last]] == 1:
			var s := _step(T_FULL_HOUSE)
			s.cell = last
			s.digit = LOW[c[last]]
			s.house = h
			return s
	return {}


static func _hidden_single(c: PackedInt32Array) -> Dictionary:
	for k in 27:
		var h := (k + 18) % 27   # boxes first: the easiest to see
		for d in range(1, 10):
			var bit := 1 << (d - 1)
			var n := 0
			var last := -1
			for i in HOUSES[h]:
				if c[i] & bit:
					n += 1
					last = i
					if n > 1:
						break
			if n == 1:
				var s := _step(T_HIDDEN_SINGLE)
				s.cell = last
				s.digit = d
				s.house = h
				return s
	return {}


static func _naked_single(g: PackedInt32Array, c: PackedInt32Array) -> Dictionary:
	for i in 81:
		if g[i] == 0 and POP[c[i]] == 1:
			var s := _step(T_NAKED_SINGLE)
			s.cell = i
			s.digit = LOW[c[i]]
			return s
	return {}


static func _pointing(c: PackedInt32Array) -> Dictionary:
	for b in 9:
		for d in range(1, 10):
			var bit := 1 << (d - 1)
			var cells := []
			var rows := 0
			var cols := 0
			for i in HOUSES[18 + b]:
				if c[i] & bit:
					cells.append(i)
					rows |= 1 << row_of(i)
					cols |= 1 << col_of(i)
			if cells.size() < 2:
				continue
			var line := -1
			if POP[rows] == 1:
				line = LOW[rows] - 1
			elif POP[cols] == 1:
				line = 9 + LOW[cols] - 1
			if line < 0:
				continue
			var elim := []
			for i in HOUSES[line]:
				if (c[i] & bit) and box_of(i) != b:
					elim.append(i * 10 + d)
			if not elim.is_empty():
				var s := _step(T_POINTING)
				s.digit = 0
				s.digits = [d]
				s.house = 18 + b
				s.house2 = line
				s.cells = cells
				s.elim = elim
				return s
	return {}


static func _claiming(c: PackedInt32Array) -> Dictionary:
	for h in 18:
		for d in range(1, 10):
			var bit := 1 << (d - 1)
			var cells := []
			var boxes := 0
			for i in HOUSES[h]:
				if c[i] & bit:
					cells.append(i)
					boxes |= 1 << box_of(i)
			if cells.size() < 2 or POP[boxes] != 1:
				continue
			var b := LOW[boxes] - 1
			var elim := []
			for i in HOUSES[18 + b]:
				if (c[i] & bit) and not cells.has(i):
					elim.append(i * 10 + d)
			if not elim.is_empty():
				var s := _step(T_CLAIMING)
				s.digits = [d]
				s.house = h
				s.house2 = 18 + b
				s.cells = cells
				s.elim = elim
				return s
	return {}


static func _elim_others(c: PackedInt32Array, h: int, keep: Array, mask: int) -> Array:
	var elim := []
	for i in HOUSES[h]:
		if not keep.has(i) and (c[i] & mask):
			for d: int in digits_of(c[i] & mask):
				elim.append(i * 10 + d)
	return elim


static func _naked_pair(c: PackedInt32Array) -> Dictionary:
	for k in 27:
		var h := (k + 18) % 27
		var hc := HOUSES[h]
		for a in 8:
			var m := c[hc[a]]
			if POP[m] != 2:
				continue
			for b in range(a + 1, 9):
				if c[hc[b]] == m:
					var cells := [hc[a], hc[b]]
					var elim := _elim_others(c, h, cells, m)
					if not elim.is_empty():
						var s := _step(T_NAKED_PAIR)
						s.house = h
						s.cells = cells
						s.digits = digits_of(m)
						s.elim = elim
						return s
	return {}


static func _hidden_pair(c: PackedInt32Array) -> Dictionary:
	for k in 27:
		var h := (k + 18) % 27
		var hc := HOUSES[h]
		var pos := PackedInt32Array()
		pos.resize(10)
		for idx in 9:
			var m := c[hc[idx]]
			for d in range(1, 10):
				if m & (1 << (d - 1)):
					pos[d] |= 1 << idx
		for d1 in range(1, 9):
			if POP[pos[d1]] != 2:
				continue
			for d2 in range(d1 + 1, 10):
				if pos[d2] != pos[d1]:
					continue
				var cells := []
				for idx in 9:
					if pos[d1] & (1 << idx):
						cells.append(hc[idx])
				var keep := (1 << (d1 - 1)) | (1 << (d2 - 1))
				var elim := []
				for i: int in cells:
					for d: int in digits_of(c[i] & ~keep):
						elim.append(i * 10 + d)
				if not elim.is_empty():
					var s := _step(T_HIDDEN_PAIR)
					s.house = h
					s.cells = cells
					s.digits = [d1, d2]
					s.elim = elim
					return s
	return {}


static func _naked_triple(c: PackedInt32Array) -> Dictionary:
	for k in 27:
		var h := (k + 18) % 27
		var hc := HOUSES[h]
		var open := []
		for i in hc:
			if c[i] != 0:
				open.append(i)
		if open.size() < 5:   # with four or fewer open cells a triple removes nothing new
			continue
		for a in open.size() - 2:
			if POP[c[open[a]]] > 3:
				continue
			for b in range(a + 1, open.size() - 1):
				var mab: int = c[open[a]] | c[open[b]]
				if POP[mab] > 3:
					continue
				for e in range(b + 1, open.size()):
					var m: int = mab | c[open[e]]
					if POP[m] != 3:
						continue
					var cells := [open[a], open[b], open[e]]
					var elim := _elim_others(c, h, cells, m)
					if not elim.is_empty():
						var s := _step(T_NAKED_TRIPLE)
						s.house = h
						s.cells = cells
						s.digits = digits_of(m)
						s.elim = elim
						return s
	return {}


static func _xwing(c: PackedInt32Array) -> Dictionary:
	for d in range(1, 10):
		var bit := 1 << (d - 1)
		for o in 2:   # 0: base rows, cover columns; 1: the other way round
			var pos := PackedInt32Array()
			pos.resize(9)
			for l in 9:
				var hc := HOUSES[o * 9 + l]
				for idx in 9:
					if c[hc[idx]] & bit:
						pos[l] |= 1 << idx
			for l1 in 8:
				if POP[pos[l1]] != 2:
					continue
				for l2 in range(l1 + 1, 9):
					if pos[l2] != pos[l1]:
						continue
					var cells := []
					var elim := []
					var covers := []
					for idx in 9:
						if pos[l1] & (1 << idx):
							var cover := (1 - o) * 9 + idx
							covers.append(cover)
							for i in HOUSES[cover]:
								var line := row_of(i) if o == 0 else col_of(i)
								if line == l1 or line == l2:
									cells.append(i)
								elif c[i] & bit:
									elim.append(i * 10 + d)
					if not elim.is_empty():
						var s := _step(T_XWING)
						s.digits = [d]
						s.cells = cells
						s.houses = [o * 9 + l1, o * 9 + l2, covers[0], covers[1]]
						s.elim = elim
						return s
	return {}


# ---------------------------------------------------------------- grading, generating

## Solves by technique. ok: solved with techniques up to max_tech; max: hardest used;
## counts: uses per technique; score: for ordering puzzles within a difficulty.
static func grade(puzzle: PackedInt32Array, max_tech: int) -> Dictionary:
	var g := puzzle.duplicate()
	var c := basic_candidates(g)
	var counts := PackedInt32Array()
	counts.resize(TECH_COUNT)
	var left := 0
	for v in g:
		if v == 0:
			left += 1
	var hardest := 0
	var score := 0
	while left > 0:
		var s := find_step(g, c, max_tech)
		if s.is_empty():
			return {"ok": false, "max": hardest, "counts": counts, "score": score}
		counts[s.tech] += 1
		score += TECH_WEIGHT[s.tech]
		hardest = maxi(hardest, s.tech)
		apply_step(g, c, s)
		if s.cell >= 0:
			left -= 1
	return {"ok": true, "max": hardest, "counts": counts, "score": score}


static func random_full(rng: RandomNumberGenerator) -> PackedInt32Array:
	var empty := PackedInt32Array()
	empty.resize(81)
	var out := PackedInt32Array()
	out.resize(81)
	solve_count(empty, 1, out, rng)
	return out


static func _shuffled(n: int, rng: RandomNumberGenerator) -> Array:
	var a := range(n)
	for k in range(n - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var t = a[k]
		a[k] = a[j]
		a[j] = t
	return a


## A puzzle that the techniques up to max_tech solve (so its solution is unique), dug
## down to `givens` clues or as far as it goes. Clues go in pairs mirrored through the
## centre; `deepen` then tries single cells too, which makes it harder and less tidy.
static func generate(rng: RandomNumberGenerator, max_tech: int, givens: int, deepen: bool) -> PackedInt32Array:
	var g := random_full(rng)
	var n := 81
	for i: int in _shuffled(41, rng):
		if n <= givens:
			break
		var j := 80 - i
		var vi := g[i]
		var vj := g[j]
		g[i] = 0
		g[j] = 0
		if grade(g, max_tech).ok:
			n -= 1 if i == j else 2
		else:
			g[i] = vi
			g[j] = vj
	if deepen:
		for i: int in _shuffled(81, rng):
			if n <= givens:
				break
			if g[i] == 0:
				continue
			var v := g[i]
			g[i] = 0
			if grade(g, max_tech).ok:
				n -= 1
			else:
				g[i] = v
	return g


static func count_givens(g: PackedInt32Array) -> int:
	var n := 0
	for v in g:
		if v:
			n += 1
	return n


## The same puzzle in disguise: digits renamed, rows and columns shuffled within
## their bands, bands shuffled, maybe mirrored. As hard as the original, cell for cell.
static func scramble(g: PackedInt32Array, rng: RandomNumberGenerator) -> PackedInt32Array:
	var dmap := [0]
	for d: int in _shuffled(9, rng):
		dmap.append(d + 1)
	var rows := []
	var cols := []
	for band: int in _shuffled(3, rng):
		for r: int in _shuffled(3, rng):
			rows.append(band * 3 + r)
	for stack: int in _shuffled(3, rng):
		for cc: int in _shuffled(3, rng):
			cols.append(stack * 3 + cc)
	var flip := rng.randi_range(0, 1) == 1
	var out := PackedInt32Array()
	out.resize(81)
	for r in 9:
		for cc in 9:
			var src: int = rows[r] * 9 + cols[cc]
			var dst := cc * 9 + r if flip else r * 9 + cc
			out[dst] = dmap[g[src]]
	return out


# ---------------------------------------------------------------- hints

## What to tell a player who asks for help on `grid` (their digits and the givens):
##   {kind = "mistake", cells}             some digits differ from the solution
##   {kind = "steps", steps}               eliminations (if needed) ending in a placement
##   {kind = "reveal", cell, digit}        nothing in the technique list applies
static func find_hint(grid: PackedInt32Array, solution: PackedInt32Array) -> Dictionary:
	var wrong := []
	for i in 81:
		if grid[i] != 0 and grid[i] != solution[i]:
			wrong.append(i)
	if not wrong.is_empty():
		return {"kind": "mistake", "cells": wrong}
	var g := grid.duplicate()
	var c := basic_candidates(g)
	var chain: Array[Dictionary] = []
	while true:
		var s := find_step(g, c, T_XWING)
		if s.is_empty():
			break
		s["cand"] = c.duplicate()   # the candidates as they were before this step
		chain.append(s)
		if s.cell >= 0:
			return {"kind": "steps", "steps": _relevant(chain)}
		apply_step(g, c, s)
	var best := -1
	for i in 81:
		if grid[i] == 0 and (best < 0 or POP[c[i]] < POP[c[best]]):
			best = i
	return {"kind": "reveal", "cell": best, "digit": solution[best] if best >= 0 else 0}


## Of the eliminations made before the placement, only those it rests on.
static func _relevant(chain: Array[Dictionary]) -> Array[Dictionary]:
	var need := PackedInt32Array()
	need.resize(81)
	var kept: Array[Dictionary] = []
	for k in range(chain.size() - 1, -1, -1):
		var s := chain[k]
		var use := k == chain.size() - 1
		if not use:
			for e: int in s.elim:
				@warning_ignore("integer_division")
				if need[e / 10] & (1 << (e % 10 - 1)):
					use = true
					break
		if not use:
			continue
		kept.push_front(s)
		var mask := 0
		for d: int in s.digits:
			mask |= 1 << (d - 1)
		match s.tech:
			T_FULL_HOUSE, T_NAKED_SINGLE:
				need[s.cell] |= ALL
			T_HIDDEN_SINGLE:
				for i in HOUSES[s.house]:
					need[i] |= 1 << (s.digit - 1)
			T_POINTING, T_CLAIMING, T_HIDDEN_PAIR:
				for i in HOUSES[s.house]:
					need[i] |= mask
			T_NAKED_PAIR, T_NAKED_TRIPLE:
				for i: int in s.cells:
					need[i] |= ALL
			T_XWING:
				for h: int in [s.houses[0], s.houses[1]]:
					for i in HOUSES[h]:
						need[i] |= mask
	return kept
