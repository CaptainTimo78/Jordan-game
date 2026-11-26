extends RefCounted
## Tiny assert helpers shared by unit tests.

var tree: SceneTree
var failures: Array = []


func al(autoload_name: String) -> Node:
	return tree.root.get_node(autoload_name)


func check(cond: bool, msg := "expected true") -> void:
	if not cond:
		failures.append(msg)


func eq(a: Variant, b: Variant, msg := "") -> void:
	if a != b:
		failures.append("%s expected %s, got %s" % [msg, str(b), str(a)])


func near(a: float, b: float, tol: float, msg := "") -> void:
	if absf(a - b) > tol:
		failures.append("%s expected %.4f ± %.4f, got %.4f" % [msg, b, tol, a])
