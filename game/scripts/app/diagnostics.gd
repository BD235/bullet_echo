extends Node

var last_perf: Dictionary = {}
var recent_errors: Array[String] = []
var current_seed: int = 0


func record_error(subsystem: String, msg: String, entity_id: int = 0) -> void:
	var line := "[%s][seed=%d][eid=%d] %s" % [subsystem, current_seed, entity_id, msg]
	push_error(line)
	recent_errors.append(line)
	if recent_errors.size() > 32:
		recent_errors.pop_front()
