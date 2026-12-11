extends Node

signal profile_loaded(status: String)
signal save_error(message: String)

var primary_path: String = "user://save_v1.json"
var backup_path: String = "user://save_backup.json"
var temp_path: String = "user://save_temp.json"

var profile: Dictionary = {}
var read_only_mode: bool = false
var last_load_status: String = "unloaded"
var last_notice_key: String = ""

var _settings_dirty: bool = false
var _debounce_timer: float = 0.0
const SETTINGS_DEBOUNCE_SEC: float = 1.0


func _ready() -> void:
	load_or_init()


func _process(delta: float) -> void:
	if _settings_dirty:
		_debounce_timer -= delta
		if _debounce_timer <= 0.0:
			_settings_dirty = false
			save_now()


func _get_autoload(node_name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(node_name)


func load_or_init() -> String:
	read_only_mode = false
	last_notice_key = ""
	var content := _get_autoload("ContentDB")
	var economy: Dictionary = content.economy if (content != null and "economy" in content) else {}
	var start_coins := int(economy.get("start_coins", 500))

	if not FileAccess.file_exists(primary_path) and not FileAccess.file_exists(backup_path) and not FileAccess.file_exists(temp_path):
		profile = SaveCodec.create_default_profile(start_coins)
		last_load_status = "new_profile"
		save_now()
		profile_loaded.emit(last_load_status)
		return last_load_status

	# 1. Try primary save
	var res := _try_load_file(primary_path, content, economy)
	if res["status"] == "future_version":
		read_only_mode = true
		profile = SaveCodec.create_default_profile(start_coins)
		last_load_status = "future_version"
		last_notice_key = "ERR_SAVE_FUTURE"
		profile_loaded.emit(last_load_status)
		return last_load_status
	if res["ok"]:
		profile = res["data"]
		last_load_status = res["status"]
		profile_loaded.emit(last_load_status)
		return last_load_status

	# Preserve corrupt primary for diagnostics before attempting recovery
	if FileAccess.file_exists(primary_path):
		_preserve_corrupt_file(primary_path)

	# 2. Try temp file (in case crash occurred right before rename)
	res = _try_load_file(temp_path, content, economy)
	if res["ok"]:
		profile = res["data"]
		last_load_status = "recovered_temp"
		last_notice_key = "ERR_SAVE_RECOVERED"
		save_now()
		profile_loaded.emit(last_load_status)
		return last_load_status

	# 3. Try backup file
	res = _try_load_file(backup_path, content, economy)
	if res["status"] == "future_version":
		read_only_mode = true
		profile = SaveCodec.create_default_profile(start_coins)
		last_load_status = "future_version"
		last_notice_key = "ERR_SAVE_FUTURE"
		profile_loaded.emit(last_load_status)
		return last_load_status
	if res["ok"]:
		profile = res["data"]
		last_load_status = "recovered_backup"
		last_notice_key = "ERR_SAVE_RECOVERED"
		save_now()
		profile_loaded.emit(last_load_status)
		return last_load_status

	# 4. All failed -> preserve backup too and create clean profile
	if FileAccess.file_exists(backup_path):
		_preserve_corrupt_file(backup_path)
	profile = SaveCodec.create_default_profile(start_coins)
	last_load_status = "recovered_fresh"
	last_notice_key = "ERR_SAVE_RECOVERED"
	save_now()
	profile_loaded.emit(last_load_status)
	return last_load_status


func _try_load_file(path: String, content: Node, economy: Dictionary) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "status": "missing"}
	var txt := FileAccess.get_file_as_string(path)
	var parser := JSON.new()
	if parser.parse(txt) != OK:
		return {"ok": false, "status": "corrupt"}
	var parsed: Variant = parser.data
	if parsed == null:
		return {"ok": false, "status": "corrupt"}
	return SaveCodec.validate_and_sanitize(parsed, content, economy, SaveCodec.default_migrations())


func _preserve_corrupt_file(src_path: String) -> void:
	var unix_ts := int(Time.get_unix_time_from_system())
	var base := src_path.get_base_dir()
	var diag_path := base.path_join("save_corrupt_%d.json" % unix_ts)
	var raw := FileAccess.get_file_as_string(src_path)
	var f := FileAccess.open(diag_path, FileAccess.WRITE)
	if f != null:
		f.store_string(raw)
		f.flush()
		f.close()


func save_now() -> bool:
	if read_only_mode:
		return false

	var content := _get_autoload("ContentDB")
	var economy: Dictionary = content.economy if (content != null and "economy" in content) else {}
	profile["updated_at_utc"] = Time.get_datetime_string_from_system(true, true) + "Z"

	var check := SaveCodec.validate_and_sanitize(profile, content, economy, SaveCodec.default_migrations())
	if not check["ok"]:
		save_error.emit("Refused to save invalid snapshot")
		return false
	profile = check["data"]
	var json_str := SaveCodec.serialize(profile)

	# Write to temp, flush, close
	var tf := FileAccess.open(temp_path, FileAccess.WRITE)
	if tf == null:
		save_error.emit("Cannot open temp save for write")
		return false
	tf.store_string(json_str)
	tf.flush()
	tf.close()

	# Re-read and verify temp file integrity before touching primary/backup
	var verify := _try_load_file(temp_path, content, economy)
	if not verify["ok"]:
		save_error.emit("Temp save verification failed")
		return false

	# Backup existing valid primary
	if FileAccess.file_exists(primary_path):
		var old_valid := _try_load_file(primary_path, content, economy)
		if old_valid["ok"]:
			var old_txt := FileAccess.get_file_as_string(primary_path)
			var bf := FileAccess.open(backup_path, FileAccess.WRITE)
			if bf != null:
				bf.store_string(old_txt)
				bf.flush()
				bf.close()
		# Windows DirAccess.rename requires target not to exist
		DirAccess.remove_absolute(ProjectSettings.globalize_path(primary_path))

	var err := DirAccess.rename_absolute(
		ProjectSettings.globalize_path(temp_path),
		ProjectSettings.globalize_path(primary_path)
	)
	if err != OK:
		save_error.emit("Failed to replace primary save: err %d" % err)
		return false

	return true


func save_settings_debounced() -> void:
	_settings_dirty = true
	_debounce_timer = SETTINGS_DEBOUNCE_SEC


func flush_pending_saves() -> void:
	if _settings_dirty:
		_settings_dirty = false
		save_now()
