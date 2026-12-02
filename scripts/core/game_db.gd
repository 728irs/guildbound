class_name GameDB
extends RefCounted
## Static access to all design data in res://data/*.json.
## Call GameDB.ensure_loaded() once (every accessor does it for you).

const DATA_DIR := "res://data/"
const STAT_KEYS: Array[String] = ["hp", "atk", "def", "mag", "mdf", "spe"]
const SKILL_TIERS: Array[String] = ["light", "medium", "heavy", "support"]
const SKILL_KINDS: Array[String] = ["melee", "ranged", "magic", "heal", "support"]
const SKILL_POOLS: Array[String] = ["enemy", "ally", "self"]

static var _loaded := false
static var classes: Dictionary = {}       # id -> class dict
static var monsters: Dictionary = {}      # id -> monster dict
static var protagonists: Dictionary = {}  # id -> {id, name, gender, class_id}
static var progression: Dictionary = {}
static var _xp_table: Array[int] = []      # _xp_table[level] = total xp to reach `level`


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for c in _load("classes.json")["classes"]:
		classes[c["id"]] = c
	for m in _load("monsters.json")["monsters"]:
		monsters[m["id"]] = m
	for p in _load("protagonists.json")["protagonists"]:
		protagonists[p["id"]] = p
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


## Generic RPG-shaped curve: early levels pass quickly, the tail takes much
## longer. points(n) = floor(n + 300 * 2^(n/7)); xp(level) = floor(sum(points(1..level-1)) / 4).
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


static func monster(id: String) -> Dictionary:
	ensure_loaded()
	assert(monsters.has(id), "Unknown monster: " + id)
	return monsters[id]


static func protagonist(id: String) -> Dictionary:
	ensure_loaded()
	assert(protagonists.has(id), "Unknown protagonist: " + id)
	return protagonists[id]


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


static func active_party_size() -> int:
	ensure_loaded()
	return progression["active_party_size"]


## The formation grid is front_slots() + back_slots() wide (6 by default)
## even though active_party_size() (5) is smaller -- one slot sits empty by
## choice. See DESIGN.md's "Party & Formation".
static func front_slots() -> int:
	ensure_loaded()
	return progression["front_slots"]


static func back_slots() -> int:
	ensure_loaded()
	return progression["back_slots"]


## Checks cross-references in the data. Returns a list of problems (empty = OK).
static func validate() -> Array[String]:
	ensure_loaded()
	var errors: Array[String] = []
	for id in classes:
		_validate_combat_kit(errors, id, classes[id], true)
		if classes[id].has("minion"):
			_validate_minion(errors, id, classes[id]["minion"])
	for id in monsters:
		_validate_combat_kit(errors, id, monsters[id], false)
	for id in protagonists:
		var p: Dictionary = protagonists[id]
		if not classes.has(p.get("class_id", "")):
			errors.append("protagonist %s: unknown class_id %s" % [id, p.get("class_id", "<missing>")])
		if not ["male", "female"].has(p.get("gender", "")):
			errors.append("protagonist %s: gender must be 'male' or 'female'" % id)
	if front_slots() <= 0 or back_slots() <= 0:
		errors.append("progression: front_slots and back_slots must both be positive")
	if active_party_size() > front_slots() + back_slots():
		errors.append("progression: active_party_size can't exceed front_slots + back_slots")
	return errors


static func _validate_minion(errors: Array[String], class_id: String, minion: Dictionary) -> void:
	if not minion.has("name") or String(minion["name"]).is_empty():
		errors.append("%s minion: needs a name" % class_id)
	if int(minion.get("hp", 0)) <= 0:
		errors.append("%s minion: hp must be positive" % class_id)


## Shared checks for anything that fights: a class or a monster. Classes
## additionally need a line (front/back) and a duplicate-recruit flag isn't
## data-driven (that's a GameState rule, not per-class data), so only
## `is_class` gates the line check here.
static func _validate_combat_kit(errors: Array[String], id: String, c: Dictionary, is_class: bool) -> void:
	if is_class and not (c["line"] == "front" or c["line"] == "back"):
		errors.append("%s: line must be 'front' or 'back'" % id)
	for k in STAT_KEYS:
		if not c["base_stats"].has(k):
			errors.append("%s: missing base stat %s" % [id, k])
	if int(c.get("max_sp", 0)) <= 0:
		errors.append("%s: max_sp must be positive" % id)
	if c["skills"].is_empty():
		errors.append("%s: has no skills" % id)
	var has_light := false
	var tiers_seen: Dictionary = {}
	for s in c["skills"]:
		if not SKILL_TIERS.has(s.get("tier", "")):
			errors.append("%s skill %s: invalid tier %s" % [id, s.get("id", "?"), s.get("tier", "<missing>")])
		if not SKILL_KINDS.has(s.get("kind", "")):
			errors.append("%s skill %s: invalid kind %s" % [id, s.get("id", "?"), s.get("kind", "<missing>")])
		if not SKILL_POOLS.has(s.get("pool", "")):
			errors.append("%s skill %s: invalid pool %s" % [id, s.get("id", "?"), s.get("pool", "<missing>")])
		if int(s.get("sp_cost", 0)) <= 0:
			errors.append("%s skill %s: sp_cost must be positive" % [id, s.get("id", "?")])
		if tiers_seen.has(s.get("tier", "")):
			errors.append("%s: more than one skill tagged tier %s" % [id, s["tier"]])
		tiers_seen[s.get("tier", "")] = true
		if s.get("tier", "") == "light" and int(s.get("sp_cost", 0)) == 1 and int(s.get("mana_cost", 0)) == 0:
			has_light = true
	if not has_light:
		errors.append("%s: needs a light-tier skill costing exactly 1 SP and 0 mana (guarantees any SP total is always spendable, even at 0 mana)" % id)
