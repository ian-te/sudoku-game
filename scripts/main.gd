extends Control
## The app: saved data, settings, the level packs, and which screen is showing.

const SAVE_PATH := "user://save.json"
const DIFFS := ["easy", "medium", "hard", "expert"]
## The game's number on the App Store: the link to its page and to "write a review".
const APP_STORE_ID := "6840770881"
## iOS's own rating prompt is asked for after a three-star game, from the third solved
## game on, at most every RATE_GAP_DAYS and RATE_MAX_ASKS times in all. iOS itself shows
## it three times a year at most, and never in TestFlight. The prompt is the plugin in
## ios/plugins/sudoku_review, reached through a URL of its own.
const RATE_ASK_URL := "sudoku-review://request"
const RATE_MIN_WINS := 3
const RATE_GAP_DAYS := 40
const RATE_MAX_ASKS := 6
const DEFAULTS := {"style": "marmalade", "board": "auto", "theme": "auto", "lang": "auto", "check": "highlight", "sound": true,
	"haptics": true, "timer": true, "same": true}

var data := {}
var levels: Array = []            # per difficulty: Array of puzzle strings
var examples := {}                # technique -> a position where it is the next step
var sfx: Sfx
var rng := RandomNumberGenerator.new()

var _bg: ColorRect
var _safe: MarginContainer
var _screen: Control
var _name := ""
var _args := {}
var _system_dark := false
var no_save := false


func _ready() -> void:
	# Redraw only when something changes, to spare the battery, but not on phones and
	# tablets: there the first frame could be skipped, leaving a black screen at launch.
	OS.low_processor_usage_mode = not OS.has_feature("mobile")
	rng.randomize()
	for d in DIFFS:
		var rows := []
		for line in FileAccess.get_file_as_string("res://assets/levels/%s.txt" % d).split("\n", false):
			if line.strip_edges().length() == 81:
				rows.append(line.strip_edges())
		levels.append(rows)
	for line in FileAccess.get_file_as_string("res://assets/levels/examples.txt").split("\n", false):
		var parts := line.split(" ", false)
		if parts.size() == 2:
			examples[int(parts[0])] = parts[1]
	load_data()
	sfx = Sfx.new()
	add_child(sfx)
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_safe = MarginContainer.new()
	_safe.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_safe)
	get_viewport().size_changed.connect(_update_safe)
	_update_safe()
	_system_dark = system_dark()
	apply_settings()

	var args := OS.get_cmdline_user_args()
	if args.has("--selftest"):
		no_save = true
		var failures: int = load("res://scripts/selftest.gd").run(self)
		get_tree().quit(1 if failures > 0 else 0)
		return
	for a in args:
		if a.begins_with("--shot="):
			no_save = true
			load("res://scripts/shots.gd").run(self, a.trim_prefix("--shot="), args)
			return
	if not data.get("intro", false):
		go("lesson", {"id": "rules", "first": true})
	else:
		go("home")
	var watch := Timer.new()
	watch.wait_time = 2.0
	watch.timeout.connect(_check_system_theme)
	add_child(watch)
	watch.start()


# ---------------------------------------------------------------- saved data

func load_data() -> void:
	data = {}
	if FileAccess.file_exists(SAVE_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		if parsed is Dictionary:
			data = parsed
	for k in ["settings", "progress", "games", "stats", "lessons"]:
		if not data.get(k) is Dictionary:
			data[k] = {}
	for k in DEFAULTS:
		if not data.settings.has(k):
			data.settings[k] = DEFAULTS[k]


func save_data() -> void:
	if no_save:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()


func setting(k: String) -> Variant:
	return data.settings.get(k, DEFAULTS[k])


func set_setting(k: String, v: Variant) -> void:
	data.settings[k] = v
	save_data()
	apply_settings()
	go(_name, _args)


func reset_progress() -> void:
	var keep: Dictionary = data.settings
	data = {"settings": keep, "progress": {}, "games": {}, "stats": {}, "lessons": {}, "intro": true,
		"rate_t": data.get("rate_t", 0), "rate_n": data.get("rate_n", 0)}
	save_data()


func system_dark() -> bool:
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches", true))
	return DisplayServer.is_dark_mode_supported() and DisplayServer.is_dark_mode()


func apply_settings() -> void:
	var theme_name: String = setting("theme")
	UI.set_dark(theme_name == "dark" or (theme_name == "auto" and _system_dark), setting("style") == "mono")
	var board: String = setting("board")
	# left to itself: separate tiles in the pastel look, a plate under each box in the plain one
	Board.layout = board if board != "auto" else ("plates" if UI.mono else "tiles")
	_bg.color = UI.col("bg")
	RenderingServer.set_default_clear_color(UI.col("bg"))
	var l: String = setting("lang")
	if l == "auto":
		l = OS.get_locale_language()
	T.lang = 1 if l == "ru" else 0
	sfx.enabled = setting("sound")


func _check_system_theme() -> void:
	var now := system_dark()
	if now != _system_dark:
		_system_dark = now
		if setting("theme") == "auto":
			if _screen and _screen.has_method("leave"):
				_screen.leave()
			apply_settings()
			go(_name, _args)


func _update_safe() -> void:
	var m := [0.0, 0.0, 0.0, 0.0]   # left, top, right, bottom
	if OS.has_feature("web"):
		# the page covers the notch and home indicator (viewport-fit=cover): ask CSS for the insets
		var css: Variant = JavaScriptBridge.eval("""(function(){var d=document.createElement('div');
			d.style.cssText='position:fixed;visibility:hidden;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
			document.body.appendChild(d);var s=getComputedStyle(d);
			var r=[s.paddingLeft,s.paddingTop,s.paddingRight,s.paddingBottom].map(parseFloat).join(',')+','+window.innerHeight;
			d.remove();return r;})()""", true)
		var parts := str(css).split(",")
		if parts.size() == 5 and float(parts[4]) > 0.0:
			var k := get_viewport_rect().size.y / float(parts[4])
			for i in 4:
				m[i] = maxf(0.0, float(parts[i])) * k
	if OS.has_feature("mobile") and not OS.has_feature("web"):
		var win := Vector2(DisplayServer.window_get_size())
		var area := DisplayServer.get_display_safe_area()
		var k := get_viewport_rect().size.y / maxf(1.0, win.y)
		m = [maxf(0.0, area.position.x) * k, maxf(0.0, area.position.y) * k,
			maxf(0.0, win.x - area.end.x) * k, maxf(0.0, win.y - area.end.y) * k]
	_safe.add_theme_constant_override("margin_left", int(m[0]))
	_safe.add_theme_constant_override("margin_top", int(m[1]))
	_safe.add_theme_constant_override("margin_right", int(m[2]))
	_safe.add_theme_constant_override("margin_bottom", int(m[3]))


# ---------------------------------------------------------------- screens

func go(screen: String, args: Dictionary = {}) -> void:
	if _screen:
		_screen.queue_free()
	_name = screen
	_args = args
	var s: Control
	match screen:
		"game":
			s = GameScreen.new()
		"lesson":
			s = LessonScreen.new()
		_:
			s = Menus.new()
			s.kind = screen
	s.main = self
	s.args = args
	_screen = s
	_safe.add_child(s)
	s.modulate.a = 0.0
	create_tween().tween_property(s, "modulate:a", 1.0, 0.12)


func play(sound: String) -> void:
	sfx.play(sound)


func buzz(ms: int) -> void:
	if setting("haptics"):
		Input.vibrate_handheld(ms)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _screen and _screen.has_method("leave"):
			_screen.leave()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _screen and _screen.has_method("back"):
			_screen.back()


# ---------------------------------------------------------------- rating

func rate_url() -> String:
	return "https://apps.apple.com/app/id%s?action=write-review" % APP_STORE_ID


func games_won() -> int:
	var n := 0
	for d in DIFFS:
		if data.stats.get(d) is Dictionary:
			n += int(data.stats[d].get("won", 0))
	return n


func rating_due(stars: int, now: float) -> bool:
	if stars < 3 or games_won() < RATE_MIN_WINS or int(data.get("rate_n", 0)) >= RATE_MAX_ASKS:
		return false
	return now - float(data.get("rate_t", 0)) >= RATE_GAP_DAYS * 86400.0


## Called when the card of a solved game is up.
func rating_moment(stars: int) -> void:
	var now := Time.get_unix_time_from_system()
	if not rating_due(stars, now):
		return
	data["rate_t"] = int(now)
	data["rate_n"] = int(data.get("rate_n", 0)) + 1
	save_data()
	if OS.has_feature("ios"):
		get_tree().create_timer(1.6).timeout.connect(func() -> void: OS.shell_open(RATE_ASK_URL))


# ---------------------------------------------------------------- levels and progress

func level_count(diff: int) -> int:
	return levels[diff].size()


func level_name(diff: int, level: int) -> String:
	if level <= 0:
		return T.t("random.name", {"diff": T.t("diff.%d" % diff)})
	return T.t("level", {"diff": T.t("diff.%d" % diff), "n": level})


func progress(diff: int) -> Dictionary:
	if not data.progress.get(DIFFS[diff]) is Dictionary:
		data.progress[DIFFS[diff]] = {}
	return data.progress[DIFFS[diff]]


func solved_count(diff: int) -> int:
	return progress(diff).size()


## The first level not solved yet (0 when all are).
func next_level(diff: int) -> int:
	var p := progress(diff)
	for n in range(1, level_count(diff) + 1):
		if not p.has(str(n)):
			return n
	return 0


func last_diff() -> int:
	return clampi(int(data.get("last_diff", 0)), 0, 3)


func has_saved(key: String) -> bool:
	return data.games.has(key)


func saved_game(key: String) -> Game:
	if not data.games.get(key) is Dictionary:
		return null
	return Game.from_dict(data.games[key])


func store_game(g: Game) -> void:
	if g.done or (g.undo.is_empty() and not has_saved(g.key)):
		return   # finished, or opened and left untouched
	data.games[g.key] = g.to_dict()
	data["last"] = g.key
	save_data()


func drop_game(key: String) -> void:
	data.games.erase(key)
	if data.get("last", "") == key:
		data["last"] = ""
	save_data()


func start_level(diff: int, level: int, fresh: bool = false) -> void:
	var key := "%s:%d" % [DIFFS[diff], level]
	var g: Game = null if fresh else saved_game(key)
	if g == null:
		g = Game.create(key, diff, level, Sudoku.parse(levels[diff][level - 1]))
	data["last_diff"] = diff
	go("game", {"game": g})


## One random game is kept per difficulty.
func random_key(diff: int) -> String:
	return "random:" + DIFFS[diff]


func start_random(diff: int, fresh: bool = true) -> void:
	var g: Game = null if fresh else saved_game(random_key(diff))
	if g == null:
		var src: String = levels[diff][rng.randi_range(0, level_count(diff) - 1)]
		g = Game.create(random_key(diff), diff, 0, Sudoku.scramble(Sudoku.parse(src), rng))
	go("game", {"game": g})


## The same puzzle from the start.
func restart_game(g: Game) -> void:
	drop_game(g.key)
	go("game", {"game": Game.create(g.key, g.diff, g.level, g.given)})


func resume_last() -> bool:
	var key: String = data.get("last", "")
	var g := saved_game(key) if key != "" else null
	if g == null:
		return false
	go("game", {"game": g})
	return true


## Records a solved game. Returns {stars, best}: best is true for a new best time.
func finish(g: Game) -> Dictionary:
	g.done = true
	var name: String = DIFFS[g.diff]
	if not data.stats.get(name) is Dictionary:
		data.stats[name] = {}
	var st: Dictionary = data.stats[name]
	var t := int(g.seconds)
	var best := int(st.get("best", 0)) == 0 or t < int(st.get("best", 0))
	st["won"] = int(st.get("won", 0)) + 1
	st["time"] = int(st.get("time", 0)) + t
	if best:
		st["best"] = t
	if g.mistakes == 0 and g.hints == 0:
		st["clean"] = int(st.get("clean", 0)) + 1
	if g.level > 0:
		var p := progress(g.diff)
		var old: Dictionary = p.get(str(g.level), {})
		p[str(g.level)] = {"stars": maxi(g.stars(), int(old.get("stars", 0))),
			"time": t if not old.has("time") else mini(t, int(old.time))}
	data.games.erase(g.key)
	data["last"] = ""
	save_data()
	return {"stars": g.stars(), "best": best and int(st.won) > 1}
