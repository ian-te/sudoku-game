extends SceneTree
## Picks, for every technique, a position from the level packs where that technique
## is the next step (for the lessons), and prints "<technique> <grid>" lines.
## godot --headless --path . -s tools/levels/examples.gd > assets/levels/examples.txt
const S := preload("res://scripts/sudoku.gd")
const PACK := ["easy", "easy", "medium", "hard", "hard", "expert", "expert", "expert", "expert"]


func _init() -> void:
	for tech in S.TECH_COUNT:
		var best := ""
		var best_score := -1.0
		var lines := FileAccess.get_file_as_string("res://assets/levels/%s.txt" % PACK[tech]).split("\n", false)
		for n in lines.size() if tech >= S.T_NAKED_TRIPLE else mini(lines.size(), 120):
			var g := S.parse(lines[n])
			var sol := S.solution_of(g)
			var c := S.basic_candidates(g)
			var filled := S.count_givens(g)
			while filled < 81:
				var h := S.find_hint(g, sol)
				if h.kind != "steps":
					break
				var steps: Array = h.steps
				var first: Dictionary = steps[0]
				var fits: bool = first.tech == tech and (steps.size() == 1 if tech <= S.T_NAKED_SINGLE else steps.size() >= 2)
				if fits and tech == S.T_HIDDEN_SINGLE:
					fits = first.house >= 18   # a box, with a few open cells to rule out
					var open := 0
					for i in S.HOUSES[first.house]:
						if g[i] == 0:
							open += 1
					fits = fits and open >= 4
				if fits and tech > S.T_NAKED_SINGLE:
					fits = steps[1].tech != tech and first.elim.size() <= 6
				if fits:
					# a board about two thirds full reads best
					var score := 100.0 - absf(filled - (52.0 if tech > 0 else 60.0)) - 40.0 * (steps.size() - 2 if tech > S.T_NAKED_SINGLE else 0)
					if score > best_score:
						best_score = score
						best = S.to_text(g)
				var s := S.find_step(g, c, S.T_XWING)
				if s.is_empty():
					break
				S.apply_step(g, c, s)
				if s.cell >= 0:
					filled += 1
		if best == "":
			push_error("no example for technique %d" % tech)
		print("%d %s" % [tech, best])
	quit()
