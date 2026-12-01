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
static var zones: Dictionary = {}         # id -> zone dict
static var loot_goods: Dictionary = {}    # id -> {id, name, sell_price} -- goods with no producing recipe (combat drops)
static var goods: Dictionary = {}         # id -> {id, name, sell_price} -- every recipe output + every loot good, merged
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
	var z: Dictionary = _load("zones.json")
	for zone in z.get("zones", []):
		zones[zone["id"]] = zone
	for g in z.get("loot_goods", []):
		loot_goods[g["id"]] = g
	for id in recipes:
		var r: Dictionary = recipes[id]["recipe"]
		goods[id] = {"id": id, "name": r["name"], "sell_price": r["sell_price"]}
	for id in loot_goods:
		goods[id] = loot_goods[id]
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


static func zone(id: String) -> Dictionary:
	ensure_loaded()
	assert(zones.has(id), "Unknown zone: " + id)
	return zones[id]


## Any good with a sell price -- a wing's recipe output or a loot-only drop
## (e.g. wolf_meat, which no station produces). Use this over recipe() when
## a good might come from combat loot rather than a production station.
static func good(id: String) -> Dictionary:
	ensure_loaded()
	assert(goods.has(id), "Unknown good: " + id)
	return goods[id]


## One zone's bestiary entry -- level/stats/loot for a species that can turn
## up in its lairs, its dungeon's escorts, or a dungeon boss's summons.
static func monster(zone_id: String, monster_id: String) -> Dictionary:
	ensure_loaded()
	var bestiary: Dictionary = zone(zone_id)["bestiary"]
	assert(bestiary.has(monster_id), "Unknown monster %s in zone %s" % [monster_id, zone_id])
	var m: Dictionary = bestiary[monster_id].duplicate()
	m["id"] = monster_id
	return m


static func _lair(zone_id: String, lair_id: String) -> Dictionary:
	for l in zone(zone_id)["lairs"]:
		if l["id"] == lair_id:
			return l
	assert(false, "Unknown lair %s in zone %s" % [lair_id, zone_id])
	return {}


## Picks one monster from a lair's weighted encounter table (see
## data/zones.json's "lairs") and returns its full bestiary entry with that
## encounter's "pack" range merged in. A zone's dungeon is a separate,
## one-time fight -- see dungeon_escorts() and zone(id)["dungeon"]["boss"].
static func roll_monster(zone_id: String, lair_id: String, rng: RandomNumberGenerator) -> Dictionary:
	var encounters: Array = _lair(zone_id, lair_id)["encounters"]
	var total := 0
	for e in encounters:
		total += int(e["weight"])
	var roll := rng.randi_range(1, total)
	var picked: Dictionary = encounters[0]
	for e in encounters:
		roll -= int(e["weight"])
		if roll <= 0:
			picked = e
			break
	var resolved := monster(zone_id, picked["monster"])
	resolved["pack"] = picked.get("pack", {"min": 1, "max": 1})
	return resolved


## How many of a monster show up together this encounter (its "pack" range,
## or a solitary 1 if it doesn't declare one).
static func roll_pack_size(monster_data: Dictionary, rng: RandomNumberGenerator) -> int:
	var pack: Dictionary = monster_data.get("pack", {"min": 1, "max": 1})
	return rng.randi_range(int(pack["min"]), int(pack["max"]))


## Rolls a monster's (or boss's) loot table independently per entry, each at
## its own "chance". Returns good id -> quantity for whatever actually dropped.
static func roll_loot(monster_data: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var drops := {}
	for entry in monster_data.get("loot", []):
		if rng.randf() <= float(entry["chance"]):
			var qty := rng.randi_range(int(entry["min"]), int(entry["max"]))
			drops[entry["good"]] = drops.get(entry["good"], 0) + qty
	return drops


## Bounty gold for defeating one of this monster (or boss) -- its "gold"
## range, or 0 if it doesn't declare one. Nothing in Wolfsedge Woods uses
## this (animals don't drop gold -- see DESIGN.md), but it's here for a
## later zone with actual bounty-paying targets.
static func roll_gold(monster_data: Dictionary, rng: RandomNumberGenerator) -> int:
	var g: Dictionary = monster_data.get("gold", {"min": 0, "max": 0})
	return rng.randi_range(int(g["min"]), int(g["max"]))


## A dungeon's fixed escort mobs (not rolled -- always the same lineup),
## each resolved to its full bestiary entry alongside how many show up.
static func dungeon_escorts(zone_id: String) -> Array:
	ensure_loaded()
	var result := []
	for e in zone(zone_id)["dungeon"].get("escorts", []):
		result.append({"monster": monster(zone_id, e["monster"]), "count": int(e["count"])})
	return result


## Picks one of the dungeon boss's reinforcement species at random -- see
## zone(id)["dungeon"]["boss"]["summons"] (bestiary ids the boss can call in
## mid-fight, e.g. Alpha Werewolf summoning wolves and werewolves).
static func roll_boss_summon(zone_id: String, rng: RandomNumberGenerator) -> Dictionary:
	var options: Array = zone(zone_id)["dungeon"]["boss"].get("summons", [])
	assert(not options.is_empty(), "Zone %s's boss has no summons declared" % zone_id)
	return monster(zone_id, options[rng.randi_range(0, options.size() - 1)])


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
		var skill_ids: Array = []
		for s in c["skills"]:
			skill_ids.append(s["id"])
			if not ["enemy", "ally", "self"].has(s.get("pool", "")):
				errors.append("%s skill %s: invalid pool %s" % [id, s["id"], s.get("pool", "<missing>")])
		if c.get("default_tactics", []).is_empty():
			errors.append("%s: has no default_tactics" % id)
		for t in c.get("default_tactics", []):
			if not ["always", "self_hp_below", "ally_hp_below", "resource_at_least", "enemy_count_at_least"].has(t.get("condition", "")):
				errors.append("%s default_tactics: unknown condition %s" % [id, t.get("condition", "<missing>")])
			if not skill_ids.has(t.get("skill", "")):
				errors.append("%s default_tactics: unknown skill %s" % [id, t.get("skill", "<missing>")])
	for wid in wings:
		var w: Dictionary = wings[wid]
		for r in w["recipes"]:
			for input_id in r.get("inputs", {}):
				if not goods.has(input_id):
					errors.append("%s recipe %s: unknown input %s" % [wid, r["id"], input_id])
			for feeds_id in w.get("feeds", []):
				if not classes.has(feeds_id):
					errors.append("%s: feeds unknown class %s" % [wid, feeds_id])
			if r.has("requires_zone_clear") and not zones.has(r["requires_zone_clear"]):
				errors.append("%s recipe %s: requires unknown zone %s" % [wid, r["id"], r["requires_zone_clear"]])
			if r.has("passive_effect"):
				var effect: Dictionary = r["passive_effect"]
				if not effect.has("stat") or not effect.has("percent"):
					errors.append("%s recipe %s: passive_effect needs stat and percent" % [wid, r["id"]])
				elif not (effect["stat"] == "all" or STAT_KEYS.has(effect["stat"])):
					errors.append("%s recipe %s: passive_effect has an unknown stat %s" % [wid, r["id"], effect["stat"]])
			if r.has("equip"):
				var eq: Dictionary = r["equip"]
				if not (["weapon", "armor", "accessory"].has(eq.get("slot", ""))):
					errors.append("%s recipe %s: equip has an unknown slot %s" % [wid, r["id"], eq.get("slot", "<missing>")])
				if not STAT_KEYS.has(eq.get("stat", "")):
					errors.append("%s recipe %s: equip has an unknown stat %s" % [wid, r["id"], eq.get("stat", "<missing>")])
				if int(eq.get("amount", 0)) <= 0:
					errors.append("%s recipe %s: equip needs a positive amount" % [wid, r["id"]])
				if r.has("gold_cost") and int(r["gold_cost"]) < 0:
					errors.append("%s recipe %s: gold_cost can't be negative" % [wid, r["id"]])
	for zid in zones:
		var zn: Dictionary = zones[zid]
		var bestiary: Dictionary = zn.get("bestiary", {})
		for mid in bestiary:
			var m: Dictionary = bestiary[mid]
			_validate_statted_thing(errors, "zone %s monster %s" % [zid, mid], m)
		if zn.get("lairs", []).is_empty():
			errors.append("zone %s: has no lairs" % zid)
		for lair in zn.get("lairs", []):
			if lair.get("encounters", []).is_empty():
				errors.append("zone %s lair %s: has no encounters" % [zid, lair["id"]])
			for e in lair.get("encounters", []):
				if not bestiary.has(e["monster"]):
					errors.append("zone %s lair %s: unknown monster %s" % [zid, lair["id"], e["monster"]])
				if not e.has("weight") or int(e["weight"]) <= 0:
					errors.append("zone %s lair %s: an encounter needs a positive weight" % [zid, lair["id"]])
				if e.has("pack") and int(e["pack"]["min"]) > int(e["pack"]["max"]):
					errors.append("zone %s lair %s: an encounter's pack min exceeds max" % [zid, lair["id"]])
		if zn.has("dungeon"):
			var dungeon: Dictionary = zn["dungeon"]
			for escort in dungeon.get("escorts", []):
				if not bestiary.has(escort["monster"]):
					errors.append("zone %s dungeon: unknown escort monster %s" % [zid, escort["monster"]])
				if int(escort.get("count", 0)) <= 0:
					errors.append("zone %s dungeon: escort %s needs a positive count" % [zid, escort.get("monster", "?")])
			var boss: Dictionary = dungeon.get("boss", {})
			_validate_statted_thing(errors, "zone %s dungeon boss" % zid, boss)
			for summon_id in boss.get("summons", []):
				if not bestiary.has(summon_id):
					errors.append("zone %s dungeon boss: summons unknown monster %s" % [zid, summon_id])
		if zn.has("clear_reward") and zn["clear_reward"].has("mine_good") and not goods.has(zn["clear_reward"]["mine_good"]):
			errors.append("zone %s: clear_reward references unknown good %s" % [zid, zn["clear_reward"]["mine_good"]])
	return errors


## Shared checks for anything with level/stats/loot: a zone bestiary entry
## or a dungeon boss.
static func _validate_statted_thing(errors: Array[String], label: String, thing: Dictionary) -> void:
	if not thing.has("level") or int(thing["level"]) <= 0:
		errors.append("%s: needs a positive level" % label)
	if not thing.has("xp_yield") or int(thing["xp_yield"]) <= 0:
		errors.append("%s: needs a positive xp_yield" % label)
	for k in STAT_KEYS:
		if not thing.get("stats", {}).has(k):
			errors.append("%s: missing stat %s" % [label, k])
	for drop in thing.get("loot", []):
		if not goods.has(drop["good"]):
			errors.append("%s: unknown loot good %s" % [label, drop["good"]])
		if float(drop.get("chance", -1)) < 0.0 or float(drop.get("chance", -1)) > 1.0:
			errors.append("%s: loot chance for %s must be 0-1" % [label, drop.get("good", "?")])
		if int(drop.get("min", 1)) > int(drop.get("max", 1)):
			errors.append("%s: loot %s has min > max" % [label, drop.get("good", "?")])
