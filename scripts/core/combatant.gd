class_name Combatant
extends RefCounted
## One fighter in combat -- a recruited class member, a summoned pet, or a monster.
## Monsters are just combatants with no resource and a single always-attack tactic.

var display_name: String
var class_id: String = ""         # "" for monsters with no class
var level: int = 1
var line: String = "front"        # "front" or "back" -- which row it's standing in
var base_stats: Dictionary = {}   # hp/atk/def/mag/mdf/spe, pre-level growth
var skills: Dictionary = {}       # skill id -> skill dict (from classes.json, or hand-built for monsters)
var default_skill_id: String = ""

var resource_name: String = ""    # "", "mana", "valor", "faith" (regenerating bar) or "ammo" (inventory-backed)
var resource_max: int = 0
var resource_current: int = 0

var current_hp: int = 0
var shield: int = 0                # absorbs damage before HP does (Paladin's Sanctuary)
var _resource_accum: float = 0.0  # fractional carry for passive resource regen (e.g. Mana)
var timer: float = 0.0            # seconds accumulated toward this unit's next action
var taunted_by: Combatant = null  # if set, this unit's next offensive action must target this attacker
var tactics: Array = []           # Array[Tactic], evaluated top-down

var is_pet := false
var owner: Combatant = null   # set on a pet: the member who summoned it (one living pet per owner, see combat_engine.gd)
var food_bonus_pct: Dictionary = {}   # stat id (or "all") -> percent, pushed in by Larder.apply_to()

var xp: int = 0                # party members only; monsters leave this at 0
var xp_yield: int = 0          # monsters only: xp awarded to the party for defeating this one
var xp_awarded := false        # monsters only: set once its xp has been paid out, so it's never double-paid
var loot_table: Array = []     # monsters only: see GameDB.roll_loot()

var equipped: Dictionary = {}  # slot ("weapon"/"armor"/"accessory") -> good id; see GameState.equip_item()


static func from_class(class_id: String, level: int, line_override: String = "") -> Combatant:
	var c := Combatant.new()
	var def: Dictionary = GameDB.class_def(class_id)
	c.display_name = def["name"]
	c.class_id = class_id
	c.level = level
	c.line = line_override if line_override != "" else def["line"]
	c.base_stats = def["base_stats"]
	for s in def["skills"]:
		c.skills[s["id"]] = s
	c.default_skill_id = def["skills"][0]["id"]
	c.resource_name = String(def.get("resource", "") if def.get("resource") != null else "")
	if c.resource_name == "ammo":
		c.resource_max = 0   # ammo is tracked in the party's shared inventory, not a per-unit bar
	else:
		c.resource_max = int(def.get("resource_max", 0))
		c.resource_current = 0
	c.current_hp = c.max_hp()
	for t in def["default_tactics"]:
		c.tactics.append(Tactic.from_data(t))
	return c


static func monster(name: String, stats: Dictionary, level := 1, line := "front") -> Combatant:
	var c := Combatant.new()
	c.display_name = name
	c.level = level
	c.line = line
	c.base_stats = stats
	c.skills["attack"] = {"id": "attack", "name": "Attack", "kind": "melee", "pool": "enemy", "power": 1.0, "cost": 0}
	c.default_skill_id = "attack"
	c.current_hp = c.max_hp()
	return c


## Builds a monster from a GameDB.roll_monster()/monster() resolved dict --
## carries over its xp_yield and loot_table so a battle script can pay out
## both once this Combatant dies, without needing to keep the raw dict
## around, and (unlike the bare monster() factory, which leaves tactics
## empty for tests that want an inert punching bag) gives it a sensible
## always-attack default so a real zone encounter actually fights back.
static func from_monster_data(m: Dictionary, line := "front") -> Combatant:
	var c := monster(m["name"], m["stats"], int(m["level"]), line)
	c.xp_yield = int(m.get("xp_yield", 0))
	c.loot_table = m.get("loot", [])
	c.tactics = [Tactic.always("attack")]
	return c


## Adds xp and levels up for as long as the curve allows (GameDB.level_for_xp
## is clamped to the level cap, so this never overshoots it). Doesn't heal
## on level-up -- current_hp just stays whatever it was against a new, higher max_hp().
func gain_xp(amount: int) -> void:
	xp += amount
	level = GameDB.level_for_xp(xp)


## Linear growth off the class/monster's base stat, ~8%/level -- gentle enough
## that a level-99 unit is a clear powerhouse without dwarfing a fresh recruit.
## Then the Larder's food bonuses apply on top (a specific stat plus "all"
## stack additively, as a percentage), and equipped gear adds its flat
## bonus last, on top of that -- so food and gear are two independent ways
## to get stronger, neither one scaling off the other.
func stat(key: String) -> int:
	var base: float = base_stats[key]
	var growth := base * (1.0 + (level - 1) * 0.08)
	var food_pct := float(food_bonus_pct.get(key, 0)) + float(food_bonus_pct.get("all", 0))
	return int(floor(growth * (1.0 + food_pct / 100.0))) + equip_bonus(key)


## Flat bonus to `key` from every equipped item that boosts it (at most one
## per slot, so at most 3 items total -- weapon/armor/accessory).
func equip_bonus(key: String) -> int:
	var total := 0
	for slot in equipped:
		var good_id: String = equipped[slot]
		var eq: Dictionary = GameDB.recipe(good_id).get("equip", {})
		if eq.get("stat", "") == key:
			total += int(eq.get("amount", 0))
	return total


func max_hp() -> int:
	return stat("hp")


func is_alive() -> bool:
	return current_hp > 0


## Seconds between this unit's actions -- Speed shortens it. Baseline matches
## Melvor's combat cadence (~3s); see data/progression.json base_combat_tick_seconds.
func attack_interval() -> float:
	var base: float = GameDB.progression["base_combat_tick_seconds"]
	return base / (1.0 + stat("spe") / 100.0)


func gain_resource(amount: int) -> void:
	if resource_name == "" or resource_name == "ammo":
		return
	resource_current = clampi(resource_current + amount, 0, resource_max)


## Passive regen (currently just Mana, ticked every combat frame regardless of
## whether this unit acts). Accumulates fractional seconds so a small dt
## doesn't get rounded away to nothing before gain_resource ever sees it.
func regen_resource(amount: float) -> void:
	if resource_name != "mana":
		return
	_resource_accum += amount
	var whole := int(_resource_accum)
	if whole > 0:
		gain_resource(whole)
		_resource_accum -= whole


func spend_resource(amount: int) -> bool:
	if resource_current < amount:
		return false
	resource_current -= amount
	return true


func take_damage(amount: int) -> void:
	var remaining := amount
	if shield > 0:
		var absorbed := mini(shield, remaining)
		shield -= absorbed
		remaining -= absorbed
	current_hp = clampi(current_hp - remaining, 0, max_hp())


func heal(amount: int) -> void:
	current_hp = clampi(current_hp + amount, 0, max_hp())


func revive(fraction := 0.5) -> void:
	if current_hp <= 0:
		current_hp = max(1, int(max_hp() * fraction))
