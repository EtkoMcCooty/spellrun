class_name TestSuite
extends RefCounted

var passed: int = 0
var failed: int = 0


func get_suite_name() -> String:
	return get_script().resource_path.get_file()


func get_test_methods() -> Array[String]:
	var methods: Array[String] = []
	for method_info: Dictionary in get_method_list():
		var method_name: String = str(method_info.get("name", ""))
		if method_name.begins_with("test_"):
			methods.append(method_name)
	return methods


func run_all(_tree: SceneTree) -> void:
	for method_name: String in get_test_methods():
		var result: Variant = await call(method_name)
		if result != true:
			failed += 1
			push_error(
				(
					"FAIL [%s::%s]: did not return true (runtime error?)"
					% [get_suite_name(), method_name]
				)
			)


func assert_true(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL [%s] %s: expected true, got false" % [get_suite_name(), label])


func assert_false(condition: bool, label: String) -> void:
	if not condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL [%s] %s: expected false, got true" % [get_suite_name(), label])


func assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error(
			(
				"FAIL [%s] %s: expected %s, got %s"
				% [get_suite_name(), label, str(expected), str(actual)]
			)
		)


func assert_ne(actual: Variant, unexpected: Variant, label: String) -> void:
	if actual != unexpected:
		passed += 1
	else:
		failed += 1
		push_error(
			"FAIL [%s] %s: expected value != %s" % [get_suite_name(), label, str(unexpected)]
		)


func assert_approx(actual: float, expected: float, tolerance: float, label: String) -> void:
	if absf(actual - expected) <= tolerance:
		passed += 1
	else:
		failed += 1
		push_error(
			(
				"FAIL [%s] %s: expected %f +/- %f, got %f"
				% [get_suite_name(), label, expected, tolerance, actual]
			)
		)


func assert_not_null(value: Variant, label: String) -> void:
	if value != null:
		passed += 1
	else:
		failed += 1
		push_error("FAIL [%s] %s: expected non-null value" % [get_suite_name(), label])


func assert_null(value: Variant, label: String) -> void:
	if value == null:
		passed += 1
	else:
		failed += 1
		push_error("FAIL [%s] %s: expected null, got %s" % [get_suite_name(), label, str(value)])
