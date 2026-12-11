extends Node

var last_match_result: Dictionary = {}
var last_reward_breakdown: Dictionary = {}
var last_match_mode: String = "battle_royale"
var last_match_seed: int = 1
var pending_error_message: String = ""

const SCENES: Dictionary = {
	"boot": "res://scenes/boot/boot.tscn",
	"main_menu": "res://scenes/menus/main_menu.tscn",
	"match": "res://scenes/match/match.tscn",
	"result": "res://scenes/menus/result_screen.tscn",
	"char_test": "res://scenes/menus/character_sandbox.tscn",
}


func goto_screen(key: String) -> Error:
	var path := str(SCENES.get(key, ""))
	if path.is_empty():
		push_error("Unknown screen key: " + key)
		return ERR_INVALID_PARAMETER
	return get_tree().change_scene_to_file(path)


func start_match(mode_id: String, seed_val: int = 0) -> Error:
	last_match_mode = mode_id
	last_match_seed = seed_val if seed_val > 0 else int(Time.get_unix_time_from_system()) ^ randi()
	if last_match_seed <= 0:
		last_match_seed = 1
	last_match_result = {}
	last_reward_breakdown = {}
	return goto_screen("match")


func finish_match(mode_id: String, result: Dictionary, breakdown: Dictionary) -> Error:
	last_match_mode = mode_id
	last_match_result = result
	last_reward_breakdown = breakdown
	return goto_screen("result")
