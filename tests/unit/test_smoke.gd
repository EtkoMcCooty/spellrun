extends TestSuite


func test_baseline_truth() -> bool:
	assert_true(true, "baseline boolean truth")
	assert_eq(2 + 2, 4, "baseline integer arithmetic")
	assert_approx(1.5, 1.501, 0.01, "baseline float tolerance")
	return true


func test_project_main_scene_loads() -> bool:
	var main_scene: PackedScene = load("res://main.tscn")
	assert_not_null(main_scene, "res://main.tscn loads cleanly")
	var app_name: String = str(ProjectSettings.get_setting("application/config/name", ""))
	assert_eq(app_name, "SpellRun", "project application name is SpellRun")
	return true
