extends Node
## Loads and validates all JSON content under res://data.

var sim_config: Dictionary = {}
var blocks: Dictionary = {}
var pegs: Dictionary = {}
var perks: Dictionary = {}
var economy: Dictionary = {}
var validation_errors: PackedStringArray = PackedStringArray()
var is_loaded: bool = false

const KNOWN_SHAPES: PackedStringArray = ["square", "circle", "tri_down", "tri_up", "tri_bl", "tri_br"]
const KNOWN_PEG_EFFECTS: PackedStringArray = ["score", "explode", "split", "coin"]


func _ready() -> void:
	load_all()


func load_all() -> bool:
	validation_errors.clear()
	is_loaded = false
	sim_config = _read_json("res://data/sim_config.json")
	blocks = _read_json("res://data/blocks.json")
	pegs = _read_json("res://data/pegs.json")
	perks = _read_json("res://data/perks.json")
	economy = _read_json("res://data/economy.json")
	_validate()
	is_loaded = validation_errors.is_empty()
	return is_loaded


func sim_content() -> Dictionary:
	return {"sim_config": sim_config, "blocks": blocks, "pegs": pegs, "perks": perks}


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		validation_errors.append("Missing file: " + path)
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		validation_errors.append("Invalid JSON: " + path)
		return {}
	return parsed


func _validate() -> void:
	for key in ["board", "ball", "hp", "spawn", "crit", "special", "electric", "split", "peg", "score"]:
		if not sim_config.has(key):
			validation_errors.append("sim_config missing '%s'" % key)
	for key in ["start_balls", "balls_per_wave", "max_waves", "boss_every", "perk_every", "prefill_rows"]:
		if not sim_config.has(key) or float(sim_config[key]) <= 0.0:
			validation_errors.append("sim_config '%s' must be > 0" % key)
	if not validation_errors.is_empty():
		return
	var b: Dictionary = sim_config["board"]
	if int(b["cols"]) * int(b["cell"]) != int(b["width"]):
		validation_errors.append("board cols*cell must equal width")
	for s: Dictionary in blocks.get("shapes", []):
		if not KNOWN_SHAPES.has(str(s.get("id", ""))):
			validation_errors.append("Unknown shape: " + str(s.get("id", "")))
	if blocks.get("palette", []).is_empty():
		validation_errors.append("blocks.palette empty")
	for p: Dictionary in pegs.get("pegs", []):
		if not KNOWN_PEG_EFFECTS.has(str(p.get("effect", ""))):
			validation_errors.append("Unknown peg effect: " + str(p.get("effect", "")))
	if pegs.get("pegs", []).is_empty():
		validation_errors.append("pegs empty")
	var ids: Dictionary = {}
	for k: Dictionary in perks.get("perks", []):
		var id: String = str(k.get("id", ""))
		if id.is_empty() or ids.has(id):
			validation_errors.append("Bad/duplicate perk id: " + id)
		ids[id] = true
	for need in ["extra_ball", "electric_bounce", "split_shot", "power_shot", "crit_chance", "fire_core"]:
		if not ids.has(need):
			validation_errors.append("Missing perk: " + need)
