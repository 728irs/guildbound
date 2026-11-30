class_name GameDB
extends RefCounted
## Static access to all design data in res://data/*.json.
## Call GameDB.ensure_loaded() once (every accessor does it for you).

const DATA_DIR := "res://data/"
const STAT_KEYS: Array[String] = ["hp", "atk", "def", "mag", "mdf", "spe"]

static var _loaded := false
static var classes: Dictionary = {}       # id -> class dict
static var wings: Dictionary = {}         # id -> wing dict
static var recipes: Dictionary = {}       # recipe id -> {recipe dict, wing: wing_id}
static var progression: Dictionary = {}
static var _xp_table: Array[int] = []      # _xp_table[level] = total xp to reach `level`


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for c in _load("classes.json")["classes"]:
		classes[c["id"]] = c
	for w in _load("guild_wings.json")["wings"]:
		wings[w["id"]] = w
		for r in w["recipes"]:
			recipes[r["id"]] = {"recipe": r, "wing": w["id"]}
	progression = _load("progression.json")
	_build_xp_table(progression["level_cap"])


static func _load(file: String) -> Variant:
	var path := DATA_DIR + file
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("GameDB: could not read %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("GameDB: invalid JSON in %s" % path)
		return {}
	return parsed


## RuneScape/Melvor-shaped curve: early levels pass in seconds, the tail takes
## many hours. points(n) = floor(n + 300 * 2^(n/7)); xp(level) = floor(sum(points(1..level-1)) / 4).
static func _build_xp_table(level_cap: int) -> void:
	_xp_table.resize(level_cap + 1)
	_xp_table[1] = 0
	var running := 0.0
	for n in range(1, level_cap):
		running += floor(n + 300.0 * pow(2.0, n / 7.0))
		_xp_table[n + 1] = int(floor(running / 4.0))


static func class_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(classes.has(id), "Unknown class: " + id)
	return classes[id]


static func wing(id: String) -> Dictionary:
	ensure_loaded()
	assert(wings.has(id), "Unknown wing: " + id)
	return wings[id]


static func recipe(id: String) -> Dictionary:
	ensure_loaded()
	assert(recipes.has(id), "Unknown recipe: " + id)
	return recipes[id]["recipe"]


## Total XP needed to reach `level` (1-indexed; level 1 = 0 xp).
static func xp_to_reach(level: int) -> int:
	ensure_loaded()
	return _xp_table[clampi(level, 1, progression["level_cap"])]


## Level reached by having `xp` total experience.
static func level_for_xp(xp: int) -> int:
	ensure_loaded()
	var cap: int = progression["level_cap"]
	for level in range(cap, 0, -1):
		if xp >= _xp_table[level]:
			return level
	return 1


static func level_cap() -> int:
	ensure_loaded()
	return progression["level_cap"]


## Checks cross-references in the data. Returns a list of problems (empty = OK).
static func validate() -> Array[String]:
	ensure_loaded()
	var errors: Array[String] = []
	for id in classes:
		var c: Dictionary = classes[id]
		if not (c["line"] == "front" or c["line"] == "back"):
			errors.append("%s: line must be 'front' or 'back'" % id)
		for k in STAT_KEYS:
			if not c["base_stats"].has(k):
				errors.append("%s: missing base stat %s" % [id, k])
		if not wings.has(c["wing"]):
			errors.append("%s: unknown wing %s" % [id, c["wing"]])
		if c["skills"].is_empty():
			errors.append("%s: has no skills" % id)
		for s in c["skills"]:
			if not ["enemy", "ally", "self"].has(s.get("pool", "")):
				errors.append("%s skill %s: invalid pool %s" % [id, s["id"], s.get("pool", "<missing>")])
	for wid in wings:
		var w: Dictionary = wings[wid]
		for r in w["recipes"]:
			for input_id in r.get("inputs", {}):
				if not recipes.has(input_id):
					errors.append("%s recipe %s: unknown input %s" % [wid, r["id"], input_id])
			for feeds_id in w.get("feeds", []):
				if not classes.has(feeds_id):
					errors.append("%s: feeds unknown class %s" % [wid, feeds_id])
	return errors
