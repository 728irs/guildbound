class_name Combatant
extends RefCounted
## One fighter in combat -- a recruited class member or a monster. Combat is
## manual/turn-based (see CombatEngine): each combatant's turn hands control
## to whoever's picking its actions (the player for the party, simple AI for
## monsters), rather than an autonomous gambit list.

var display_name: String
var class_id: String = ""         # "" for monsters
var protagonist_id: String = ""   # "" unless this is Hero/Heroine -- see GameDB.protagonist()
var level: int = 1
var line: String = "front"        # "front" or "back" -- which row it's standing in
var base_stats: Dictionary = {}   # hp/atk/def/mag/mdf/spe, pre-level growth
var skills: Dictionary = {}       # skill id -> skill dict (from classes.json/monsters.json)
var minion_def: Dictionary = {}   # {} unless this class can summon one -- see classes.json "minion" and Formation

var max_sp: int = 3               # see GameDB validate(): every kit has a 1-SP light skill
var current_sp: int = 0           # resets to max_sp at the start of this unit's own turn; must be fully spent that turn

var resource_name: String = ""    # "" or "mana"
var resource_max: int = 0
var resource_current: int = 0

var current_hp: int = 0
var armor_points: int = 0         # stacking Defend charges; each halves the damage of one incoming hit, then breaks

var xp: int = 0                   # party members only; monsters leave this at 0
var xp_yield: int = 0             # monsters only: xp awarded to the party for defeating this one


static func from_class(class_id: String, level: int) -> Combatant:
	var c := Combatant.new()
	var def: Dictionary = GameDB.class_def(class_id)
	c.display_name = def["name"]
	c.class_id = class_id
	c.level = level
	c.line = def["line"]
	c.base_stats = def["base_stats"].duplicate()
	c.max_sp = int(def["max_sp"])
	for s in def["skills"]:
		c.skills[s["id"]] = s
	c.resource_name = String(def.get("resource", "") if def.get("resource") != null else "")
	c.resource_max = int(def.get("resource_max", 0))
	c.resource_current = c.resource_max
	c.minion_def = def.get("minion", {})
	c.current_hp = c.max_hp()
	return c


## Hero or Heroine -- a fixed character with a preset starting class (see
## data/protagonists.json). Mechanically just a Combatant built from that
## class, with its own name and protagonist_id set.
static func from_protagonist(protagonist_id: String, level: int) -> Combatant:
	var def: Dictionary = GameDB.protagonist(protagonist_id)
	var c := from_class(def["class_id"], level)
	c.display_name = def["name"]
	c.protagonist_id = protagonist_id
	return c


## A minion summoned by its owner's skill (e.g. Engineer's Deploy Turret) --
## see classes.json's "minion" and Formation.set_minion()/living_minion_of().
## Passive for now: no skills, no turn of its own, pure HP shield.
static func from_minion_def(def: Dictionary) -> Combatant:
	var c := Combatant.new()
	c.display_name = def["name"]
	c.base_stats = {
		"hp": int(def["hp"]), "atk": int(def.get("atk", 0)), "def": int(def.get("def", 0)),
		"mag": int(def.get("mag", 0)), "mdf": int(def.get("mdf", 0)), "spe": int(def.get("spe", 0)),
	}
	c.max_sp = 0
	c.current_hp = c.max_hp()
	return c


static func from_monster(monster_id: String) -> Combatant:
	var def: Dictionary = GameDB.monster(monster_id)
	var c := Combatant.new()
	c.display_name = def["name"]
	c.level = int(def["level"])
	c.line = String(def.get("line", "front"))
	c.base_stats = def["base_stats"].duplicate()
	c.max_sp = int(def["max_sp"])
	for s in def["skills"]:
		c.skills[s["id"]] = s
	c.xp_yield = int(def.get("xp_yield", 0))
	c.current_hp = c.max_hp()
	return c


## Adds xp and levels up for as long as the curve allows (GameDB.level_for_xp
## is clamped to the level cap, so this never overshoots it). Doesn't heal
## on level-up -- current_hp just stays whatever it was against a new, higher max_hp().
func gain_xp(amount: int) -> void:
	xp += amount
	level = GameDB.level_for_xp(xp)


## Linear growth off the class/monster's base stat, ~8%/level.
func stat(key: String) -> int:
	var base: float = base_stats[key]
	return int(floor(base * (1.0 + (level - 1) * 0.08)))


func max_hp() -> int:
	return stat("hp")


func is_alive() -> bool:
	return current_hp > 0


## Called once at the start of this unit's own turn: the SP budget fully
## resets (never banked from a prior turn).
func start_turn() -> void:
	current_sp = max_sp


func can_afford(skill: Dictionary) -> bool:
	if current_sp < int(skill["sp_cost"]):
		return false
	var mana_cost: int = int(skill.get("mana_cost", 0))
	return mana_cost == 0 or resource_current >= mana_cost


## Spends this skill's SP and mana cost. Caller (CombatEngine) checks
## can_afford() first; this just commits the spend.
func pay_for(skill: Dictionary) -> void:
	current_sp -= int(skill["sp_cost"])
	var mana_cost: int = int(skill.get("mana_cost", 0))
	if mana_cost > 0:
		resource_current = maxi(0, resource_current - mana_cost)


## Every skill this unit can still afford with its *remaining* SP/mana this
## turn -- what a turn-builder UI (or simple AI) should offer next.
func affordable_skills() -> Array:
	var result: Array = []
	for id in skills:
		if can_afford(skills[id]):
			result.append(skills[id])
	return result


## Spending 1 SP on Defend grants one armor point -- see take_damage().
func gain_armor_point() -> void:
	armor_points += 1


## Applies incoming damage, consuming one armor point (halving this hit) if
## any are stacked. Returns the damage actually dealt, for battle-log text.
func take_damage(amount: int) -> int:
	var final_amount := amount
	if armor_points > 0:
		armor_points -= 1
		final_amount = int(final_amount / 2.0)
	current_hp = clampi(current_hp - final_amount, 0, max_hp())
	return final_amount


## Also revives a dead (0 HP) unit if the heal brings it above 0 -- no
## separate "revive" effect needed.
func heal(amount: int) -> void:
	current_hp = clampi(current_hp + amount, 0, max_hp())
