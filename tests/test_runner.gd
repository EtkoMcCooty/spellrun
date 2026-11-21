extends SceneTree

const TEST_DIRS: Array[String] = [
	"res://tests/unit",
	"res://tests/integration",
	"res://tests/smoke",
]


func _initialize() -> void:
	await _run_discovered_suites()


func _run_discovered_suites() -> void:
	var filter_arg: String = _parse_suite_filter()
	var script_paths: Array[String] = _discover_test_scripts(filter_arg)

	if script_paths.is_empty():
		push_error("No test scripts matched (filter='%s')." % filter_arg)
		quit(1)
		return

	var total_passed: int = 0
	var total_failed: int = 0

	for script_path: String in script_paths:
		var loaded_script: Script = load(script_path)
		if loaded_script == null:
			total_failed += 1
			push_error("FAIL: could not load test script %s" % script_path)
			continue

		var instance: Variant = loaded_script.new()
		if not (instance is TestSuite):
			total_failed += 1
			push_error("FAIL: %s must extend TestSuite" % script_path)
			continue

		var suite: TestSuite = instance
		await suite.run_all(self)
		total_passed += suite.passed
		total_failed += suite.failed
		print(
			"Suite %s: %d passed, %d failed" % [suite.get_suite_name(), suite.passed, suite.failed]
		)

	print("Total Results: %d passed, %d failed" % [total_passed, total_failed])
	quit(1 if total_failed > 0 else 0)


func _parse_suite_filter() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--suite="):
			return arg.substr("--suite=".length()).strip_edges()
	return ""


func _discover_test_scripts(filter_arg: String) -> Array[String]:
	var found: Array[String] = []
	for dir_path: String in TEST_DIRS:
		var dir: DirAccess = DirAccess.open(dir_path)
		if dir == null:
			continue
		var entries: PackedStringArray = dir.get_files()
		entries.sort()
		for file_name: String in entries:
			if file_name.begins_with("test_") and file_name.ends_with(".gd"):
				var full_path: String = "%s/%s" % [dir_path, file_name]
				if filter_arg.is_empty() or full_path.contains(filter_arg):
					found.append(full_path)
	return found
