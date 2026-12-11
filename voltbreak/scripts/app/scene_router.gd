extends Node
## Screen routing + hand-off of run data between scenes.

const SCENES: Dictionary = {
	"boot": "res://scenes/boot/boot.tscn",
	"main_menu": "res://scenes/menus/main_menu.tscn",
	"match": "res://scenes/match/match.tscn",
	"result": "res://scenes/menus/result_screen.tscn",
}

var last_seed: int = 1
var last_result: Dictionary = {}
var last_breakdown: Dictionary = {}
var last_flags: Dictionary = {}


func goto_screen(key: String) -> Error:
	var path: String = str(SCENES.get(key, ""))
	if path.is_empty():
		push_error("Unknown screen key: " + key)
		return ERR_INVALID_PARAMETER
	return get_tree().change_scene_to_file(path)


func start_run(seed_val: int = 0) -> Error:
	last_seed = seed_val if seed_val > 0 else (int(Time.get_unix_time_from_system()) ^ randi()) & 0x7fffffff
	if last_seed <= 0:
		last_seed = 1
	last_result = {}
	last_breakdown = {}
	last_flags = {}
	return goto_screen("match")


func finish_run(result: Dictionary, breakdown: Dictionary, flags: Dictionary) -> Error:
	last_result = result
	last_breakdown = breakdown
	last_flags = flags
	return goto_screen("result")
