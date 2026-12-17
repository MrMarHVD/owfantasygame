extends SceneTree
## Minimal headless test runner.
##
## Usage (from the project root):
##   godot --headless --path . -s res://tests/run_tests.gd
## Runs every `test_*` method in every `res://tests/unit/test_*.gd` script
## (each extends `TestCase`) and exits with code 1 if any assertion failed.

const TEST_DIRECTORY: String = "res://tests/unit"


func _initialize() -> void:
	var failed_tests: Array[String] = []
	var test_count: int = 0
	for script_path in _find_test_scripts():
		var script: GDScript = load(script_path)
		for method in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			var test_case: TestCase = script.new()
			test_count += 1
			test_case.call(method_name)
			test_case.cleanup()
			var label: String = "%s::%s" % [script_path.get_file(), method_name]
			if test_case.failures.is_empty():
				print("  PASS  ", label)
			else:
				failed_tests.append(label)
				print("  FAIL  ", label)
				for failure in test_case.failures:
					print("        - ", failure)
	print("")
	print("%d tests, %d failed" % [test_count, failed_tests.size()])
	quit(1 if not failed_tests.is_empty() or test_count == 0 else 0)


func _find_test_scripts() -> Array[String]:
	var paths: Array[String] = []
	var directory := DirAccess.open(TEST_DIRECTORY)
	if directory == null:
		push_error("Test directory missing: " + TEST_DIRECTORY)
		return paths
	for file_name in directory.get_files():
		if file_name.begins_with("test_") and file_name.ends_with(".gd"):
			paths.append(TEST_DIRECTORY.path_join(file_name))
	paths.sort()
	return paths
