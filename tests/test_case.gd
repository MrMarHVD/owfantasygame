class_name TestCase
extends RefCounted
## Base class for tests run by `run_tests.gd`. A fresh instance is created per
## test method; failures are collected instead of aborting the test.

var failures: Array[String] = []
var _nodes_to_free: Array[Node] = []


## Frees nodes created during the test (call `track()` on them).
func cleanup() -> void:
	for node in _nodes_to_free:
		if is_instance_valid(node):
			node.free()
	_nodes_to_free.clear()


func track(node: Node) -> Node:
	_nodes_to_free.append(node)
	return node


func assert_true(condition: bool, message: String = "expected true") -> void:
	if not condition:
		failures.append(message)


func assert_false(condition: bool, message: String = "expected false") -> void:
	if condition:
		failures.append(message)


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s expected %s, got %s" % [message, str(expected), str(actual)])


func assert_near(actual: float, expected: float, message: String = "", tolerance: float = 0.0001) -> void:
	if absf(actual - expected) > tolerance:
		failures.append("%s expected %s, got %s" % [message, expected, actual])
