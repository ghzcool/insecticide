extends SceneTree
## Раннер тестов: ищет res://tests/test_*.gd, вызывает run(t), печатает итог.

var passed := 0
var failed := 0
var failures: Array[String] = []


class TestContext:
	var passed := 0
	var failed := 0
	var failures: Array[String] = []
	var _scope := ""

	func begin(name: String) -> void:
		_scope = name

	func ok(cond: bool, msg: String) -> void:
		if cond:
			passed += 1
		else:
			failed += 1
			failures.append("%s: %s" % [_scope, msg])

	func eq(actual: Variant, expected: Variant, msg: String) -> void:
		if actual == expected:
			passed += 1
		else:
			failed += 1
			failures.append("%s: %s (ожидалось %s, получено %s)" % [_scope, msg, str(expected), str(actual)])


func _initialize() -> void:
	var ctx := TestContext.new()
	var dir := DirAccess.open("res://tests")
	if dir == null:
		print("FAIL: нет каталога tests")
		quit(1)
		return
	var names: Array[String] = []
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			names.append(f)
	names.sort()

	# --only=<часть имени> запускает только совпавшие файлы: локальные правки
	# не требуют полного прогона.
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)

	for f in names:
		if only != "" and not f.contains(only):
			continue
		var script: GDScript = load("res://tests/" + f)
		if script == null:
			print("FAIL: не загрузился ", f)
			ctx.failed += 1
			continue
		var inst: Object = script.new()
		var before: int = ctx.passed
		var before_fail: int = ctx.failed
		if inst.has_method("run"):
			inst.run(ctx)
			print("  %-28s passed=%d failed=%d" % [f, ctx.passed - before, ctx.failed - before_fail])
		else:
			print("FAIL: %s без run()" % f)
			ctx.failed += 1

	print("")
	if ctx.failed == 0:
		print("PASS: %d checks, 0 failed" % ctx.passed)
	else:
		for msg in ctx.failures:
			print("  FAIL ", msg)
		print("FAIL: %d checks, %d failed" % [ctx.passed, ctx.failed])
	quit(0 if ctx.failed == 0 else 1)
