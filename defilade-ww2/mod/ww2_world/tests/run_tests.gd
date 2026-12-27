extends SceneTree
## Headless test runner: godot --headless --path mod/gc_campaign --script res://tests/run_tests.gd
## One file only: add  -- test_sim.gd  (tools/run_core_tests.py runs the files side by side).
## Runs every test_* method of every tests/test_*.gd file. Exit code 0 when all pass.

const Tx := preload("res://core/gc_text.gd")

class Errors extends Logger:
	## GDScript cannot catch an error of a script; the test it happens in has failed all the same.
	var seen := []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			seen.append("%s:%d %s: %s" % [file, line, function, rationale if rationale != "" else code])

var errors := Errors.new()
var failures := 0
var passed := 0
var current := ""

func _init() -> void:
	var files := DirAccess.get_files_at("res://tests")
	files.sort()
	OS.add_logger(errors)
	var only := OS.get_cmdline_user_args()
	for f in files:
		if not only.is_empty() and not (f in only):
			continue
		if f.begins_with("test_") and f.ends_with(".gd"):
			_run_file("res://tests/" + f)
	print("\n%d passed, %d failed" % [passed, failures])
	quit(1 if failures > 0 else 0)

func _run_file(path: String) -> void:
	var scr = load(path)
	if scr == null:
		failures += 1
		print("FAIL load " + path)
		return
	for m in scr.get_script_method_list():
		var n: String = m["name"]
		if not n.begins_with("test_"):
			continue
		Tx.lang = "ru"       # the tests read the Russian texts unless they switch; the player starts in English (test_lang.gd)
		var t = scr.new()
		t.set("runner", self)
		current = path.get_file() + ":" + n
		var before := failures
		errors.seen.clear()
		t.call(n)
		if not errors.seen.is_empty():
			fail("script error: " + errors.seen[0])
		if failures == before:
			passed += 1
			print("ok   " + current)

func fail(msg: String) -> void:
	failures += 1
	print("FAIL %s: %s" % [current, msg])
