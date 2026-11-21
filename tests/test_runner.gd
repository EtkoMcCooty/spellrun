extends SceneTree

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	for test_name: String in ["test_main_scene_loads"]:
		if call(test_name) != true:
			failed += 1
			push_error("FAIL %s: did not finish cleanly" % test_name)
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func assert_true(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected true, got false" % label)


func test_main_scene_loads() -> bool:
	var scene: PackedScene = load("res://main.tscn")
	assert_true(scene != null, "main.tscn loads cleanly")
	return true
