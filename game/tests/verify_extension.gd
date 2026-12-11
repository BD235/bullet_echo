extends SceneTree

func _init() -> void:
	var exists := ClassDB.class_exists("AshlineSimulation")
	print("AshlineSimulation exists: ", exists)
	if not exists:
		push_error("AshlineSimulation class NOT registered!")
		quit(1)
		return
	var sim: Object = ClassDB.instantiate("AshlineSimulation")
	if sim == null:
		push_error("Failed to instantiate AshlineSimulation")
		quit(1)
		return
	var proto: Dictionary = sim.call("get_protocol")
	print("Protocol version: ", proto.get("protocol_version", -1))
	print("Actor stride: ", proto.get("actor_stride", -1))
	quit(0)
