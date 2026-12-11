extends Node
## Versioned, atomic save with backup fallback.

signal save_error(message: String)

const VERSION: int = 1

var primary_path: String = "user://save_v1.json"
var backup_path: String = "user://save_backup.json"
var temp_path: String = "user://save_temp.json"

var profile: Dictionary = {}
var last_load_status: String = "unloaded"


func _ready() -> void:
	load_or_init()


static func default_profile() -> Dictionary:
	return {
		"version": VERSION,
		"coins": 0,
		"best_wave": 0,
		"best_score": 0,
		"runs": 0,
		"wins": 0,
		"settings": {"volume": 0.8, "sfx": true, "vibration": true},
	}


func load_or_init() -> String:
	var had_primary: bool = FileAccess.file_exists(primary_path)
	var data: Dictionary = _read(primary_path)
	if data.is_empty():
		data = _read(backup_path)
		if not data.is_empty():
			last_load_status = "restored_backup"
		elif had_primary:
			last_load_status = "corrupt_reset"
		else:
			last_load_status = "fresh"
	else:
		last_load_status = "ok"
	profile = _sanitize(data)
	return last_load_status


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func _sanitize(d: Dictionary) -> Dictionary:
	var out: Dictionary = default_profile()
	for k in ["coins", "best_wave", "best_score", "runs", "wins"]:
		if d.has(k):
			out[k] = maxi(0, int(d[k]))
	if d.has("settings") and typeof(d["settings"]) == TYPE_DICTIONARY:
		var s: Dictionary = d["settings"]
		out["settings"]["volume"] = clampf(float(s.get("volume", 0.8)), 0.0, 1.0)
		out["settings"]["sfx"] = bool(s.get("sfx", true))
		out["settings"]["vibration"] = bool(s.get("vibration", true))
	out["version"] = VERSION
	return out


func save_now() -> bool:
	var f: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if f == null:
		save_error.emit("Cannot write save file")
		return false
	f.store_string(JSON.stringify(profile, "\t"))
	f.close()
	if FileAccess.file_exists(primary_path):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(primary_path), ProjectSettings.globalize_path(backup_path))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(primary_path))
	var err: Error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(primary_path))
	if err != OK:
		save_error.emit("Save rename failed")
		return false
	return true


## Applies a finished run. Returns flags for the result screen.
func apply_run_result(result: Dictionary, coins_earned: int) -> Dictionary:
	var new_wave: bool = int(result.get("wave", 0)) > int(profile["best_wave"])
	var new_score: bool = int(result.get("score", 0)) > int(profile["best_score"])
	profile["coins"] = int(profile["coins"]) + coins_earned
	profile["runs"] = int(profile["runs"]) + 1
	if bool(result.get("won", false)):
		profile["wins"] = int(profile["wins"]) + 1
	if new_wave:
		profile["best_wave"] = int(result["wave"])
	if new_score:
		profile["best_score"] = int(result["score"])
	save_now()
	return {"new_best_wave": new_wave, "new_best_score": new_score}
