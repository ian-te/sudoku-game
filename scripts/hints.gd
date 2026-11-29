class_name Hints
extends RefCounted
## Turns what Sudoku.find_hint returns into pages for the hint sheet: a title, a
## text, what to highlight on the board, and what the main button does.

static func kind(h: int) -> String:
	return "row" if h < 9 else ("col" if h < 18 else "box")


static func _page(title: String, text: String, hl: Dictionary, action: String = "") -> Dictionary:
	return {"title": title, "text": text, "hl": hl, "action": action, "cell": -1, "digit": 0, "elim": []}


static func _masked(cand: PackedInt32Array, digits: Array) -> PackedInt32Array:
	var m := 0
	for d: int in digits:
		m |= 1 << (d - 1)
	var out := cand.duplicate()
	for i in 81:
		out[i] &= m
	return out


## `nudge`: start with a page that only says where to look.
static func pages(h: Dictionary, nudge: bool = true) -> Array:
	var out := []
	match h.kind:
		"mistake":
			var p := _page(T.t("hint.mistake.title"), T.t("hint.mistake.one" if h.cells.size() == 1 else "hint.mistake.many"),
				{"cells": h.cells}, "fix")
			out.append(p)
		"reveal":
			var p := _page(T.t("hint.reveal.title"), T.t("hint.reveal", {"d": h.digit}), {"target": h.cell}, "place")
			p.cell = h.cell
			p.digit = h.digit
			out.append(p)
		"steps":
			var steps: Array = h.steps
			var first: Dictionary = steps[0]
			var last: Dictionary = steps[-1]
			if nudge:
				if steps.size() == 1:
					var area: Array = Array(Sudoku.HOUSES[last.house]) if last.house >= 0 else Array(Sudoku.HOUSES[18 + Sudoku.box_of(last.cell)])
					out.append(_page(T.t("hint.nudge.title"), T.t("hint.nudge." + (kind(last.house) if last.house >= 0 else "cell")), {"house": area}))
				else:
					out.append(_page(T.t("tech.%d" % first.tech), T.t("hint.nudge.tech", {"name": T.t("tech.%d" % first.tech)}),
						{"house": _area(first)}))
			var elim := []
			for k in steps.size():
				var s: Dictionary = steps[k]
				elim.append_array(s.elim)
				out.append(_explain(s, k > 0))
			var end: Dictionary = out[-1]
			end.action = "place"
			end.cell = last.cell
			end.digit = last.digit
			end.elim = elim
	return out


static func _area(s: Dictionary) -> Array:
	if s.tech == Sudoku.T_XWING:
		return Array(Sudoku.HOUSES[s.houses[0]]) + Array(Sudoku.HOUSES[s.houses[1]])
	return Array(Sudoku.HOUSES[s.house]) if s.house >= 0 else []


static func _explain(s: Dictionary, after: bool) -> Dictionary:
	var title := T.t("tech.%d" % s.tech)
	var pre := T.t("hint.now") + " " if after and s.cell >= 0 else ""
	var a := {"d": s.digit}
	if s.digits.size() > 0:
		a["d"] = s.digits[0] if s.cell < 0 else s.digit
		a["a"] = s.digits[0]
	if s.digits.size() > 1:
		a["b"] = s.digits[1]
	if s.digits.size() > 2:
		a["c"] = s.digits[2]
	match s.tech:
		Sudoku.T_FULL_HOUSE:
			return _page(title, pre + T.t("hint.0." + kind(s.house), a), {"house": Array(Sudoku.HOUSES[s.house]), "target": s.cell})
		Sudoku.T_HIDDEN_SINGLE:
			var hl := {"house": Array(Sudoku.HOUSES[s.house]), "target": s.cell, "digit": s.digit}
			if after:
				hl["cand"] = _masked(s.cand, [s.digit])
				hl["cells"] = Array(Sudoku.HOUSES[s.house]).filter(func(i: int) -> bool: return i != s.cell and s.cand[i] != 0)
			return _page(title, pre + (T.t("hint.1.after", a) if after else T.t("hint.1." + kind(s.house), a)), hl)
		Sudoku.T_NAKED_SINGLE:
			var hl := {"house": Array(Sudoku.PEERS[s.cell]), "target": s.cell}
			return _page(title, pre + T.t("hint.2.after" if after else "hint.2", a), hl)
		Sudoku.T_POINTING:
			return _page(title, T.t("hint.3." + kind(s.house2), a), {"house": Array(Sudoku.HOUSES[s.house]) + Array(Sudoku.HOUSES[s.house2]),
				"cells": s.cells, "digit": a.d, "cand": _masked(s.cand, s.digits), "elim": s.elim})
		Sudoku.T_CLAIMING:
			return _page(title, T.t("hint.4." + kind(s.house), a), {"house": Array(Sudoku.HOUSES[s.house]) + Array(Sudoku.HOUSES[s.house2]),
				"cells": s.cells, "digit": a.d, "cand": _masked(s.cand, s.digits), "elim": s.elim})
		Sudoku.T_NAKED_PAIR, Sudoku.T_HIDDEN_PAIR, Sudoku.T_NAKED_TRIPLE:
			return _page(title, T.t("hint.%d.%s" % [s.tech, kind(s.house)], a), {"house": Array(Sudoku.HOUSES[s.house]),
				"cells": s.cells, "cand": s.cand, "elim": s.elim})
		_:
			return _page(title, T.t("hint.8." + kind(s.houses[0]), a), {"house": _area(s) + Array(Sudoku.HOUSES[s.houses[2]]) + Array(Sudoku.HOUSES[s.houses[3]]),
				"cells": s.cells, "digit": a.d, "cand": _masked(s.cand, s.digits), "elim": s.elim})
