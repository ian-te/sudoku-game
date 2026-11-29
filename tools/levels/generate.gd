extends SceneTree
## Generates level candidates for one difficulty and prints them, one per line:
##   <score> <givens> <puzzle>
## godot --headless --path . -s tools/levels/generate.gd -- <difficulty 0-3> <count> <seed>
## tools/levels/build.sh runs it in parallel and writes assets/levels/*.txt.
const S := preload("res://scripts/sudoku.gd")


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var diff := int(a[0])
	var want := int(a[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(a[2])
	var made := 0
	var tries := 0
	while made < want:
		tries += 1
		var lo: int = S.DIFF_GIVENS[diff][0]
		var hi: int = S.DIFF_GIVENS[diff][1]
		var p := S.generate(rng, S.DIFF_MAX[diff], rng.randi_range(lo, hi), diff >= 2)
		var n := S.count_givens(p)
		if n > hi:
			continue
		var gr := S.grade(p, S.DIFF_MAX[diff])
		if not gr.ok or gr.max < S.DIFF_NEED[diff]:
			continue
		if S.solve_count(p, 2) != 1:
			push_error("not unique: " + S.to_text(p))
			continue
		print("%d %d %s" % [gr.score, n, S.to_text(p)])
		made += 1
	printerr("difficulty %d: %d puzzles in %d tries" % [diff, made, tries])
	quit()
