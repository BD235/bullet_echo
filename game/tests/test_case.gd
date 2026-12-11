class_name AshlineTestCase
extends RefCounted

var failures: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		push_error("  [FAIL] " + msg)


func check_eq(a: Variant, b: Variant, msg: String) -> void:
	if a != b:
		check(false, "%s (got=%s expected=%s)" % [msg, str(a), str(b)])
