class_name Combatant
extends RefCounted
## One fighter's stats/talents/resources -- pure data, no physics or input.
## The actual 2D body (player or companion) is a separate node that reads
## from one of these; monsters can use one too. Real-time: skills sit on
## cooldowns and cost MP, not the old turn-based SP economy.

var display_name: String
var class_id: String = ""         # "" for monsters
var level: int = 1
var xp: int = 0

## Which of the class's 3 named paths (DESIGN.md's Classes & Progression
## table, e.g. warrior -> fighter/knight/paladin) this character picked at
## the archetype tier -- "" until the first archetype point is spent.
## Specialization and mastery are no longer a separate branch choice:
## they're that same path's own level-40/level-70 tiers, so this one id
## drives _tree_for() for all three tiers. See GameDB.path_def().
var archetype_id: String = ""
var allocated: Dictionary = {}      # tier -> {node_id -> rank}

## 15 named, saved talent loadouts (DESIGN.md's Progression & Balance
## Handoff V1.1) -- each a full build snapshot: {"name", "class_id",
## "archetype_id", "allocated"}. View/save/rename/duplicate/delete are all
## free; only activate_loadout() changes the live build, and (like
## respec()) carries no gold/town gating itself -- that's charged and
## checked by the caller (TalentScreen), the same switching fee as a full
## respec. See save_loadout()/activate_loadout().
var loadouts: Array = []
const MAX_LOADOUTS := 15

var current_hp: int = 0
var current_mp: int = 0
var _cooldowns: Dictionary = {}     # skill_id -> seconds remaining

## effect_id -> Array[Dictionary] of active instances. Each instance:
## {"source_key": String, "duration": float (seconds remaining),
## "magnitude": float, "_elapsed": float (time since this instance's own
## last tick, dot/regen only), plus, for a "dot"-category effect only, a
## snapshot of the applying source taken at apply_status() time
## ("source_atk"/"source_mag"/"source_level"/"source_crit_chance"/
## "source_crit_mult") -- DESIGN.md's Status effects: "ticks scale from
## the attacker's relevant stat", read once at application rather than
## live, so a later tick is unaffected by the source being out of range,
## dead, or having since changed gear.
##
## "refresh"-stacking effects (DESIGN.md's default) keep one instance per
## distinct source_key -- DESIGN.md's "each application is tracked
## independently per source" -- so two different attackers' Bleeds don't
## overwrite each other, but the same attacker reapplying just refreshes
## their own instance's duration/magnitude. "intensity"-stacking effects
## (currently only Barrier) instead keep a single shared instance
## regardless of source: every application adds into its magnitude (up to
## the effect's stack_cap) and extends its duration.
var _statuses: Dictionary = {}

## DESIGN.md's Active defense: "~1 second of post-hit invincibility"
## after landing a *normal* hit (never a DoT tick -- see resolve_dot_tick(),
## which calls take_damage() directly and never touches this). Still lets
## the character move/attack; it just makes the next incoming
## CombatMath.resolve_damage() call whiff entirely, same as a dodge.
var _invincible_remaining: float = 0.0

## DESIGN.md's Knockback, stagger, and interrupts: a landed physical hit's
## initial hitstun (CombatBody2D gates movement/actions on this the same
## way as Stun, but it's a separate timer -- hitstun is a property of the
## hit's weapon-impact tier, not a status effect in the Status effects
## table). `_pending_knockback_impact` is read-and-cleared once by
## CombatBody2D.receive_hit() right after a hit lands, since actually
## displacing the body needs position/direction this RefCounted has no
## concept of.
var _hitstun_remaining: float = 0.0
var _pending_knockback_impact: String = ""

## DESIGN.md's boss/eligible-elite stagger meter (0-100): only
## accumulated for monsters of tier "elite"/"mini_boss"/"boss" (see
## add_stagger()); irrelevant, and left at 0, for the player/companions
## and ordinary "standard"/"large" monsters, whose single-hit hitstun
## above already covers DESIGN.md's "stagger briefly prevents movement
## and attacks" for them. `_stagger_remaining` is the 5-second staggered
## window at 100%; `_stagger_immunity_remaining` is the 15-second window
## that follows it.
var _stagger_meter: float = 0.0
var _stagger_remaining: float = 0.0
var _stagger_immunity_remaining: float = 0.0

## Physical slot -> item_id, e.g. "main_hand" -> "iron_sword" -- see
## GameDB.EQUIP_SLOTS for the full 14-slot list (DESIGN.md's Equipment &
## Appearance table).
var equipped: Dictionary = {}

## Physical slot -> enhancement level (1-10; a slot absent here is +0).
## Tracked per slot rather than per item instance since there's no
## item-instance/inventory system at all yet (see GameDB/equip() docs) --
## a slot's level resets to +0 whenever a different item (or even a fresh
## copy of the same item id) is equipped into it, same as the discarded
## old item itself. See DESIGN.md's "Enhancement (approved)" section.
var equipment_enhancement: Dictionary = {}

## Which equipped weapon swings next while dual wielding -- alternates
## between "main_hand" and "off_hand" each time a basic attack actually
## lands (see start_cooldown()). Meaningless otherwise; not persisted
## through save/load, since it just resets to "main_hand" on load, which
## is harmless (worst case: one extra main-hand swing before alternation
## settles back in).
var _dual_wield_next_hand: String = "main_hand"

## Purely cosmetic appearance picks -- "" for monsters and anything built
## before character creation existed. Of these, only body_type_id has a
## visible effect right now (it resizes CombatBody2D's placeholder rect);
## hair_id is a stored choice waiting on real art. See GameDB's
## hair_styles()/body_types() and CharacterSelectScreen's two fixed
## presets (Phase 21 -- these are no longer player-chosen, just fixed
## per preset). There used to be an eye_id/face_id here too, but Phase 22
## dropped them once CharacterVisual merged face/eyes into one `body`
## render layer -- nothing ever varied them independently of the rest of
## the body, even across the two fixed presets.
var hair_id: String = ""
var body_type_id: String = ""

## DESIGN.md's Skins & Visual Identity (2026-12-11): purely cosmetic, like
## hair_id/body_type_id above -- no stat effect, ever. `active_skin_id` is
## which skin currently renders (select_skin() only allows one already in
## `unlocked_skins`); "" for monsters and anything built before skins
## existed, same convention as hair_id/body_type_id. Skins are unlocked
## via quests/achievements/specialization milestones -- see unlock_skin();
## nothing here decides *when* that happens, same as how talent points
## existing doesn't decide when a quest rewards one.
var unlocked_skins: Array[String] = []
var active_skin_id: String = ""

const TREE_TIERS_WITH_ALLOCATIONS := ["base", "archetype", "specialization", "mastery"]

var xp_yield: int = 0               # monsters only


## `name` and the two appearance ids are optional so every existing call
## site (tests, the fixed companion, monsters-that-aren't-monsters-but-
## -still-use-this) keeps working unchanged; any left "" fall back to
## that category's first preset -- see GameDB.*_styles().
static func from_class(class_id: String, level: int, name: String = "", hair_id: String = "", body_type_id: String = "", skin_id: String = "") -> Combatant:
	var c := Combatant.new()
	var def: Dictionary = GameDB.class_def(class_id)
	c.display_name = name if name != "" else def["name"]
	c.class_id = class_id
	c.level = level
	c.hair_id = hair_id if hair_id != "" else GameDB.hair_styles()[0]["id"]
	c.body_type_id = body_type_id if body_type_id != "" else GameDB.body_types()[0]["id"]
	if skin_id != "":
		c.unlock_skin(skin_id)
		c.select_skin(skin_id)
	c.current_hp = c.max_hp()
	c.current_mp = c.max_mp()
	return c


static func from_monster(monster_id: String) -> Combatant:
	var def: Dictionary = GameDB.monster(monster_id)
	var c := Combatant.new()
	c.display_name = def["name"]
	c.level = int(def["level"])
	c.xp_yield = int(def.get("xp_yield", 0))
	c._monster_def = def
	c.current_hp = c.max_hp()
	c.current_mp = c.max_mp()
	return c


var _monster_def: Dictionary = {}   # only set for from_monster(); base_stats/basic_attack live here instead of a class


## Everything needed to reconstruct this fighter later: identity, talents,
## and current resources. Monsters are never saved (no class_id, and
## they're respawned fresh each time anyway) -- see SaveSystem.
func to_save_dict() -> Dictionary:
	return {
		"display_name": display_name,
		"class_id": class_id,
		"level": level,
		"xp": xp,
		"archetype_id": archetype_id,
		"allocated": allocated,
		"loadouts": loadouts,
		"current_hp": current_hp,
		"current_mp": current_mp,
		"equipped": equipped,
		"equipment_enhancement": equipment_enhancement,
		"hair_id": hair_id,
		"body_type_id": body_type_id,
		"unlocked_skins": unlocked_skins,
		"active_skin_id": active_skin_id,
	}


static func from_save_dict(d: Dictionary) -> Combatant:
	var c := Combatant.new()
	c.display_name = d["display_name"]
	c.class_id = d["class_id"]
	c.level = int(d["level"])
	c.xp = int(d["xp"])
	c.archetype_id = d.get("archetype_id", "")
	c.allocated = d.get("allocated", {})
	c.loadouts = d.get("loadouts", [])
	c.equipped = d.get("equipped", {})
	c.equipment_enhancement = d.get("equipment_enhancement", {})
	c.hair_id = d.get("hair_id", GameDB.hair_styles()[0]["id"])
	c.body_type_id = d.get("body_type_id", GameDB.body_types()[0]["id"])
	c.unlocked_skins.assign(d.get("unlocked_skins", []))
	c.active_skin_id = d.get("active_skin_id", "")
	c.current_hp = int(d.get("current_hp", c.max_hp()))
	c.current_mp = int(d.get("current_mp", c.max_mp()))
	return c


func _base_stats() -> Dictionary:
	return _monster_def["base_stats"] if class_id == "" else GameDB.class_def(class_id)["base_stats"]


func _raw_basic_attack() -> Dictionary:
	return _monster_def["basic_attack"] if class_id == "" else GameDB.class_def(class_id)["basic_attack"]


## The basic attack as it should behave right now: same skill (id/kind/
## range/mp_cost 0 -- unaffected), but `cooldown` driven by the equipped
## weapon's interval (DESIGN.md's Basic Attacks) instead of the class's
## flat placeholder value. While dual wielding, alternates main-hand/
## off-hand each landed swing -- each its own interval, off-hand struck at
## 75% power (see start_cooldown() for where _dual_wield_next_hand
## actually advances; this just reports whichever hand is up next).
func basic_attack() -> Dictionary:
	var raw := _raw_basic_attack()
	if not is_dual_wielding():
		var attack := raw.duplicate()
		attack["cooldown"] = attack_interval("main_hand")
		return attack
	var attack := raw.duplicate()
	attack["cooldown"] = attack_interval(_dual_wield_next_hand)
	if _dual_wield_next_hand == "off_hand":
		attack["power"] = float(raw.get("power", 1.0)) * 0.75
	return attack


## True for the only dual-wield-eligible specializations approved so far
## (DESIGN.md's Equipment & Appearance "Restrictions": Rogue
## Duelist/Fencer/Blade Dancer and Mercenary/Outlaw/Havoc -- every other
## path's eligibility is still TBD). Those are the same path's own
## level-40/level-70 tiers, so checking the path id alone is enough.
func can_dual_wield() -> bool:
	return class_id == "rogue" and archetype_id in ["duelist", "mercenary"]


## The GameDB.weapon_category_def() for whatever's equipped in `slot`
## ("main_hand" or "off_hand"), or {} if the slot is empty or holds a
## non-weapon item (shield, focus, ...).
func weapon_category(slot: String) -> Dictionary:
	var item_id := equipped_item(slot)
	if item_id == "" or not GameDB.item_def(item_id).has("weapon_category"):
		return {}
	return GameDB.weapon_category_def(GameDB.item_def(item_id)["weapon_category"])


## True once both hands hold their own weapon_category item and the path
## is dual-wield eligible -- the +25% innate speed bonus and alternating
## main/off swings only apply then. equip() already keeps off_hand clear
## whenever main_hand holds a two-handed weapon, so this can't be true
## with only one real weapon on the body.
func is_dual_wielding() -> bool:
	return can_dual_wield() and not weapon_category("main_hand").is_empty() and not weapon_category("off_hand").is_empty()


## Fractional attack-speed bonus from gear/talents (0.25 == +25%) --
## DESIGN.md's `attack_interval = base_interval / (1 + attack_speed_bonus)`.
## atk_speed itself has no "base" value (nobody starts with innate bonus
## speed), so this reads straight from _stat_bonus() rather than stat().
func attack_speed_bonus() -> float:
	return float(_stat_bonus("atk_speed")) / 100.0


## Fraction chance to crit on one hit -- DESIGN.md's "base crit chance
## 5%" plus any gear/talent bonus (percentage points), capped at 100%
## (DESIGN.md's "crit chance caps at 100%").
func crit_chance() -> float:
	return clampf((5.0 + float(_stat_bonus("crit_chance"))) / 100.0, 0.0, 1.0)


## Damage multiplier applied on a crit -- DESIGN.md's "base crit
## multiplier 1.50x" plus any gear/talent bonus (percentage points).
## Crit-damage cap is TBD, so this is left unclamped.
func crit_multiplier() -> float:
	return 1.50 + float(_stat_bonus("crit_damage")) / 100.0


## Seconds between basic attacks for whatever's equipped in `slot`,
## folding in the attack-speed bonus and, while dual wielding, DESIGN.md's
## +25% innate dual-wield speed bonus. Falls back to the class's flat
## basic_attack cooldown if `slot` holds nothing with a weapon_category
## (no weapon equipped yet, or a non-weapon item like a shield).
func attack_interval(slot: String = "main_hand") -> float:
	var cat := weapon_category(slot)
	var base: float = float(cat["base_interval"]) if not cat.is_empty() else float(_raw_basic_attack()["cooldown"])
	var speed_multiplier := 1.0 + attack_speed_bonus() + (0.25 if is_dual_wielding() else 0.0)
	return base / speed_multiplier


# ------------------------------------------------------------ Active defense

## True if off_hand holds an actual shield -- DESIGN.md's "active/passive
## blocking requires an equipped shield", not just anything occupying the
## slot (a Mage's arcane focus or a Rogue's off-hand dagger isn't one).
func has_shield() -> bool:
	var item_id := equipped_item("off_hand")
	return item_id != "" and GameDB.item_def(item_id).get("kind", "") == "shield"


## True for the only parry-eligible path approved so far (DESIGN.md's
## "parrying is exclusive to Duelist/Fencer/Blade Dancer" -- one path's
## own three tier-names, same pattern as can_dual_wield()).
func can_parry() -> bool:
	return class_id == "rogue" and archetype_id == "duelist"


## Fraction chance to passively dodge an incoming hit -- DESIGN.md's
## "passive dodge comes from talents/eligible stats", capped at 30%. No
## base suggestion was given for this one (unlike block's 10%), so it's
## 0% until gear/talents/the Evasion buff grant some.
func passive_dodge_chance() -> float:
	return clampf(float(_stat_bonus("dodge_chance")) / 100.0, 0.0, 0.30)


## Fraction chance to passively block an incoming physical hit -- requires
## a shield; DESIGN.md's "initial base passive block suggestion is 10%",
## capped at 30%. "Magical blocking only applies where a specific ability
## says so" -- no ability does yet, so CombatMath only rolls this for
## non-magic skills.
func passive_block_chance() -> float:
	if not has_shield():
		return 0.0
	return clampf((10.0 + float(_stat_bonus("block_chance"))) / 100.0, 0.0, 0.30)


## Fraction chance to passively parry an incoming physical hit --
## can_parry() paths only, capped at 30%. DESIGN.md gives no base
## suggestion for parry (unlike block's 10%), so it's 0% until gear/
## talents grant some. "Shield block and parry never both roll on the
## same incoming attack" -- CombatMath rolls block first when a shield is
## equipped, parry only otherwise; which one wins when a parry-eligible
## character also happens to carry a shield isn't specified by DESIGN.md,
## so this ordering is this pass's own placeholder choice.
func passive_parry_chance() -> float:
	if not can_parry():
		return 0.0
	return clampf(float(_stat_bonus("parry_chance")) / 100.0, 0.0, 0.30)


## Fraction chance to resist a knockback/hitstun-eligible hit's
## displacement entirely -- DESIGN.md's "knockback resistance is class-
## dependent, not armor-dependent" Lv10/archetype table, plus the
## Stability buff. A monster instead uses its Enemy tier bracket (see
## DESIGN.md's Knockback, stagger, and interrupts table): "standard" 0%,
## "large"/"elite"/"mini_boss"/"boss" rising placeholders, since the
## table only says "Reduced"/"Heavily reduced"/"Usually immune"/"Immune"
## without exact numbers. Base-job (pre-archetype) player resistance is
## explicitly undecided per DESIGN.md too, so archetype_id == "" also
## falls back to 0%.
func knockback_resistance() -> float:
	if class_id == "":
		match GameDB.monster_tier(_monster_def.get("id", "")):
			"large":
				return 0.50
			"elite":
				return 0.85
			"mini_boss":
				return 0.95
			"boss":
				return 1.0
			_:
				return 0.0
	var base := GameDB.knockback_resistance_for(archetype_id) if archetype_id != "" else 0.0
	return clampf(base + float(_stat_bonus("knockback_resistance")) / 100.0, 0.0, 1.0)


## DESIGN.md's Combat engagement and AI: "a tank-path's damage generates
## 300% threat relative to normal... which paths count as 'tank' is a
## specialization property, not an armor property" -- that assignment is
## explicitly undecided per DESIGN.md itself (a content/balance call, not
## a coding one), so GameDB.TANK_PATHS is empty until it's populated and
## this returns 1.0 for every path until then.
func threat_multiplier() -> float:
	return 3.0 if archetype_id in GameDB.TANK_PATHS else 1.0


# -------------------------------------------------------------- Skins

## Adds `skin_id` to this character's unlocked roster (GameDB.skin_def()
## must recognize it) -- idempotent, so re-granting an already-unlocked
## skin (e.g. replaying content) is harmless. Doesn't change which skin
## is active; call select_skin() for that.
func unlock_skin(skin_id: String) -> void:
	GameDB.skin_def(skin_id)  # asserts it's real
	if not unlocked_skins.has(skin_id):
		unlocked_skins.append(skin_id)


func has_unlocked_skin(skin_id: String) -> bool:
	return unlocked_skins.has(skin_id)


## Makes `skin_id` the active (rendered) skin. Returns false (and changes
## nothing) if it isn't unlocked yet -- purely cosmetic, so unlike equip()
## there's no level/stat gating to check, only the unlock itself.
func select_skin(skin_id: String) -> bool:
	if not has_unlocked_skin(skin_id):
		return false
	active_skin_id = skin_id
	return true


func gain_xp(amount: int) -> void:
	xp += amount
	while level < GameDB.level_cap() and xp >= _xp_to_reach(level + 1):
		level += 1


## DESIGN.md's Experience and Leveling: approved XP-to-next-level
## milestones (2026-12-04 Progression & Balance Handoff V1.1). The
## handoff only specifies these points and proposes linear interpolation
## between them as a provisional curve shape, not a final one -- level
## 100 is the cap and has no "next" entry.
const _XP_MILESTONES := {
	1: 100, 5: 500, 10: 2000, 15: 4000, 20: 8000, 25: 15000, 30: 25000,
	35: 40000, 40: 60000, 45: 90000, 50: 150000, 55: 225000, 60: 350000,
	65: 500000, 70: 750000, 75: 1100000, 80: 1600000, 85: 2300000,
	90: 3200000, 95: 4500000, 99: 6000000,
}


## XP required to go from `level` to `level + 1` -- an exact milestone
## value where one exists, else linearly interpolated between the
## nearest milestones below and above.
static func _xp_to_next(level: int) -> float:
	if _XP_MILESTONES.has(level):
		return float(_XP_MILESTONES[level])
	var levels: Array = _XP_MILESTONES.keys()
	levels.sort()
	var lower: int = levels[0]
	var upper: int = levels[-1]
	for l in levels:
		if l < level:
			lower = l
		elif l > level:
			upper = l
			break
	var t := float(level - lower) / float(upper - lower)
	return lerpf(float(_XP_MILESTONES[lower]), float(_XP_MILESTONES[upper]), t)


## Cumulative XP required to reach `target_level` starting from level 1
## -- the sum of every intervening level's xp-to-next.
func _xp_to_reach(target_level: int) -> int:
	var total := 0.0
	for l in range(1, target_level):
		total += _xp_to_next(l)
	return int(round(total))


## DESIGN.md's Natural stat growth (approved, 2026-12-04 Progression &
## Balance Handoff V1.1) only covers the six primary stats for *classes*
## -- monsters have no base-class/path growth tables of their own (that's
## Phase 18/enemy balance, a separate unfinished item -- see Needs
## reconciliation) and keep the prior flat +2%/level approximation, which
## only matters in practice for a monster whose own level ever changed
## post-spawn (it currently doesn't).
func stat(key: String) -> int:
	if class_id == "":
		var base: float = _base_stats()[key]
		var growth := base * (1.0 + (level - 1) * 0.02)
		return int(floor(growth)) + _stat_bonus(key)
	return _natural_class_stat(key) + _stat_bonus(key)


## DESIGN.md's Natural stat growth formula: `F = clamp(L-10,0,30)*1.25 +
## clamp(L-40,0,30)*1.75 + max(0,L-70)*2.5`, `natural = B + G*(min(L-1,9)
## + M*F)`, where `B`/`G` are the character's base class's per-stat base
## value and flat per-level growth, and `M` is the current path's
## per-stat growth modifier (1.0 before any archetype point is spent,
## same as "no path chosen yet" everywhere else path_id is read).
## Recalculated fresh every call rather than cached, so switching path
## takes effect immediately with no leftover bonus from the old one, per
## the handoff's own "no leftover bonus" requirement.
func _natural_class_stat(key: String) -> int:
	var b: float = _base_stats()[key]
	var g: float = GameDB.class_def(class_id)["growth"][key]
	var m := 1.0 if archetype_id == "" else float(GameDB.path_def(class_id, archetype_id)["growth_modifiers"][key])
	var f := clampf(float(level - 10), 0.0, 30.0) * 1.25 + clampf(float(level - 40), 0.0, 30.0) * 1.75 + maxf(0.0, float(level - 70)) * 2.5
	var natural := b + g * (float(mini(level - 1, 9)) + m * f)
	return int(floor(natural))


func max_hp() -> int:
	return stat("hp") + _stat_bonus("max_hp")


func max_mp() -> int:
	return stat("mp") + _stat_bonus("max_mp")


func is_alive() -> bool:
	return current_hp > 0


## Barrier absorbs from `amount` first (DESIGN.md's Status effects: a
## Barrier shields a flat amount of damage before HP loss), then any
## damage that actually reaches HP breaks Sleep -- using the pre-absorb
## `amount` for that check, since DESIGN.md's "sleep" entry is about being
## hit at all, not about how much got through a shield.
func take_damage(amount: int) -> int:
	var remaining := amount
	if has_status("barrier"):
		var pool: Dictionary = _statuses["barrier"][0]
		var absorbed: int = mini(remaining, int(pool["magnitude"]))
		pool["magnitude"] = float(pool["magnitude"]) - absorbed
		remaining -= absorbed
		if float(pool["magnitude"]) <= 0.0:
			_statuses.erase("barrier")
	var dealt := clampi(remaining, 0, current_hp)
	current_hp = clampi(current_hp - remaining, 0, max_hp())
	if amount > 0:
		remove_status("sleep")
	return dealt


func heal(amount: int) -> void:
	current_hp = clampi(current_hp + amount, 0, max_hp())


## DESIGN.md's Death, Saves, and Resurrection: brings a downed (0 HP)
## fighter back up. Exact restoration amounts are explicitly TBD per
## DESIGN.md -- `hp_fraction` is this pass's own placeholder (half HP,
## full MP), same spirit as every other still-TBD number in this engine.
## Called only by PartyState's three resurrection methods below, never
## directly by world-layer code -- see those for the actual eligibility
## rules (class/combat-state/charge gating).
func revive(hp_fraction: float = 0.5) -> void:
	current_hp = maxi(1, int(round(max_hp() * hp_fraction)))
	current_mp = max_mp()


func spend_mp(amount: int) -> bool:
	if current_mp < amount:
		return false
	current_mp -= amount
	return true


# --------------------------------------------------------------- Cooldowns

func is_ready(skill_id: String) -> bool:
	return float(_cooldowns.get(skill_id, 0.0)) <= 0.0


func cooldown_remaining(skill_id: String) -> float:
	return float(_cooldowns.get(skill_id, 0.0))


## Starting the basic attack's own cooldown is what actually commits to a
## landed swing, so that's where dual wielding alternates which hand goes
## next (see basic_attack(), which only *reports* _dual_wield_next_hand
## without changing it -- it can be read many times per swing attempt,
## e.g. every frame the attack button is held).
func start_cooldown(skill_id: String, seconds: float) -> void:
	_cooldowns[skill_id] = seconds
	if is_dual_wielding() and skill_id == _raw_basic_attack()["id"]:
		_dual_wield_next_hand = "off_hand" if _dual_wield_next_hand == "main_hand" else "main_hand"


## Call every frame/tick with however much time passed.
func tick_cooldowns(delta: float) -> void:
	for skill_id in _cooldowns.keys():
		var remaining: float = _cooldowns[skill_id] - delta
		_cooldowns[skill_id] = maxf(0.0, remaining)


# --------------------------------------------------------- Status effects

## Applies (or refreshes/stacks) `effect_id` for `duration` seconds.
## `magnitude` is whatever the effect's GameDB shape needs it for: the
## flat stat delta for a Debuff/Buff (e.g. Weaken's "atk"), the shield
## amount added for Barrier, the tick's damage coefficient (same meaning
## as a skill's "power") for a DoT, or the flat heal/mana restored per
## tick for Regeneration/Replenishment -- unused (left at its 0.0
## default) for a plain Control effect, which is purely binary. `source`
## is the applying Combatant, used only to snapshot the stats a DoT tick
## needs (see `_statuses` above); pass "" for `source_key` only for an
## effect that can't meaningfully come from two different sources at once.
func apply_status(effect_id: String, duration: float, magnitude: float = 0.0, source_key: String = "", source: Combatant = null) -> void:
	var def := GameDB.status_effect_def(effect_id)
	if def.get("category", "") == "control" and GameDB.BOSS_IMMUNE_CONTROLS.has(def.get("control", "")):
		if tier() in ["mini_boss", "boss"]:
			## DESIGN.md's "hard CC that doesn't land may still feed the
			## stagger meter" -- the immune hit is wasted as CC but not
			## entirely wasted.
			add_stagger(10.0)
			return
		if tier() == "elite":
			## "Elites get reduced CC duration" -- halved here; DESIGN.md
			## gives no exact factor, so this is this pass's own placeholder.
			duration *= 0.5
	var instance := {
		"source_key": source_key,
		"duration": duration,
		"magnitude": magnitude,
		"_elapsed": 0.0,
	}
	if def.get("category", "") == "dot" and source != null:
		instance["source_atk"] = source.stat("atk")
		instance["source_mag"] = source.stat("mag")
		instance["source_level"] = source.level
		instance["source_crit_chance"] = source.crit_chance()
		instance["source_crit_mult"] = source.crit_multiplier()

	if not _statuses.has(effect_id):
		_statuses[effect_id] = []
	var instances: Array = _statuses[effect_id]
	if def.get("stacking", "refresh") == "intensity":
		if instances.is_empty():
			instances.append(instance)
		else:
			var cap: float = float(def.get("stack_cap", INF))
			instances[0]["magnitude"] = minf(cap, float(instances[0]["magnitude"]) + magnitude)
			instances[0]["duration"] = maxf(float(instances[0]["duration"]), duration)
		return
	for existing in instances:
		if existing["source_key"] == source_key:
			existing.merge(instance, true)
			return
	instances.append(instance)


func has_status(effect_id: String) -> bool:
	return _statuses.has(effect_id) and not _statuses[effect_id].is_empty()


## The strongest active instance's magnitude for `effect_id` (0.0 if not
## active at all) -- DESIGN.md's "non-stacking duplicates... whichever
## instance is currently strongest" rule, generalized to the one
## effective number any caller outside this engine ever needs (crit/
## damage/healing formulas in CombatMath, _stat_bonus() below).
func status_magnitude(effect_id: String) -> float:
	if not has_status(effect_id):
		return 0.0
	var best := 0.0
	for i in _statuses[effect_id]:
		best = maxf(best, absf(float(i["magnitude"])))
	return best


func remove_status(effect_id: String) -> void:
	_statuses.erase(effect_id)


## Strips every currently-active effect whose GameDB shape marks it
## `cleanse_eligible` -- whatever grants "purification" calls this
## directly; Purification has no duration/magnitude of its own (it's an
## instant action, not a status that sits on the target), so it's never
## itself passed to apply_status().
func cleanse() -> void:
	for effect_id in _statuses.keys():
		if GameDB.status_effect_def(effect_id).get("cleanse_eligible", false):
			_statuses.erase(effect_id)


## True if any active status effect currently enforces control verb
## `control_id` (GameDB.STATUS_CONTROLS, e.g. "stun"/"root"/"silence"/
## "disarm"/"fear"/"blind"/"taunt"/"sleep"/"immunity"). Freeze and Stun
## are two different status ids that both enforce "stun" -- callers check
## the verb, via this, never a specific status id, so either one gates
## the same way.
func is_controlled(control_id: String) -> bool:
	for effect_id in _statuses:
		if _statuses[effect_id].is_empty():
			continue
		if GameDB.status_effect_def(effect_id).get("control", "") == control_id:
			return true
	return false


## This character's DESIGN.md Enemy tier bracket (Knockback, stagger, and
## interrupts table) -- "standard" for the player/companions (only
## monsters are tiered at all) and for any monster whose data doesn't say
## otherwise.
func tier() -> String:
	if class_id != "":
		return "standard"
	return GameDB.monster_tier(_monster_def.get("id", ""))


func is_invincible() -> bool:
	return _invincible_remaining > 0.0


## DESIGN.md gives no exact length beyond "roughly 1 second" -- a flat
## 1.0s placeholder, same spirit as the mitigation K.
func start_invincibility() -> void:
	_invincible_remaining = maxf(_invincible_remaining, 1.0)


func is_hitstunned() -> bool:
	return _hitstun_remaining > 0.0


## Consumes (clears) whatever impact tier the most recent hit queued for
## an actual physical displacement, or "" if none -- see receive_knockback().
## CombatBody2D reads this once right after a hit lands, since applying
## the velocity impulse needs attacker/defender position this RefCounted
## has no concept of.
func consume_pending_knockback() -> String:
	var impact := _pending_knockback_impact
	_pending_knockback_impact = ""
	return impact


## Called by CombatMath.resolve_damage() right after a physical hit lands
## (never for a DoT tick, a magic skill, or an avoided/immune/invincible
## hit) with the attacking weapon's impact tier. Hitstun always applies
## (DESIGN.md's Impact table); whether the hit also displaces the body is
## a separate roll against knockback_resistance() -- "a flat chance to
## resist displacement entirely" is distinct from hitstun itself.
func receive_knockback(impact: String) -> void:
	_hitstun_remaining = maxf(_hitstun_remaining, float(GameDB.IMPACT_HITSTUN.get(impact, 0.0)))
	if randf() >= knockback_resistance():
		_pending_knockback_impact = impact
	if tier() in ["elite", "mini_boss", "boss"]:
		add_stagger({"light": 10.0, "medium": 20.0, "heavy": 35.0}.get(impact, 0.0))


func is_staggered() -> bool:
	return _stagger_remaining > 0.0


## +20% damage taken while staggered (DESIGN.md's "takes +20% damage
## during that window") -- folded into CombatMath alongside Vulnerability.
func stagger_damage_multiplier() -> float:
	return 1.20 if is_staggered() else 1.0


## Feeds the boss/elite stagger meter -- DESIGN.md's "heavier impacts and
## appropriate abilities contribute more buildup" -- only for monsters of
## tier "elite"/"mini_boss"/"boss"; ordinary enemies and the player don't
## use the meter at all (their hitstun above already covers "stagger
## briefly prevents movement and attacks" for them). Elites get "Limited"
## buildup per DESIGN.md's table -- halved here, exact factor TBD like
## everything else in this meter. No gain at all during the post-stagger
## immunity window, including from a blocked hard-CC application (see
## apply_status()).
func add_stagger(amount: float) -> void:
	if not tier() in ["elite", "mini_boss", "boss"] or _stagger_immunity_remaining > 0.0:
		return
	var gain := amount * (0.5 if tier() == "elite" else 1.0)
	_stagger_meter = minf(100.0, _stagger_meter + gain)
	if _stagger_meter >= 100.0:
		_stagger_meter = 0.0
		_stagger_remaining = 5.0


## Call every frame/tick with however much time passed: ticks post-hit
## invincibility, hitstun, and the stagger meter's staggered/immunity
## windows, then decrements every active status instance's remaining
## duration (dropping expired ones) and fires DoT/Regeneration/
## Replenishment ticks on their own `tick_interval`.
func tick_statuses(delta: float) -> void:
	_invincible_remaining = maxf(0.0, _invincible_remaining - delta)
	_hitstun_remaining = maxf(0.0, _hitstun_remaining - delta)
	if _stagger_remaining > 0.0:
		_stagger_remaining = maxf(0.0, _stagger_remaining - delta)
		if _stagger_remaining == 0.0:
			_stagger_immunity_remaining = 15.0
	elif _stagger_immunity_remaining > 0.0:
		_stagger_immunity_remaining = maxf(0.0, _stagger_immunity_remaining - delta)
	for effect_id in _statuses.keys().duplicate():
		var def := GameDB.status_effect_def(effect_id)
		var instances: Array = _statuses[effect_id]
		var i := instances.size() - 1
		while i >= 0:
			var inst: Dictionary = instances[i]
			inst["duration"] = float(inst["duration"]) - delta
			if inst["duration"] <= 0.0:
				instances.remove_at(i)
				i -= 1
				continue
			if def.has("tick_interval"):
				inst["_elapsed"] = float(inst["_elapsed"]) + delta
				var interval: float = float(def["tick_interval"])
				while float(inst["_elapsed"]) >= interval:
					inst["_elapsed"] = float(inst["_elapsed"]) - interval
					_fire_tick(def, inst)
			i -= 1
		if instances.is_empty():
			_statuses.erase(effect_id)


## One DoT/Regeneration/Replenishment tick for a single active instance --
## DoT ticks go through CombatMath (same mitigation/crit math as a normal
## hit, against the snapshotted source) so they "can crit" per DESIGN.md
## but, since this is called from tick_statuses() rather than
## CombatBody2D's hit-reaction pipeline, they never trigger knockback or
## invincibility. Regeneration/Replenishment just add their flat
## per-tick amount straight to HP/MP, no mitigation or crit.
func _fire_tick(def: Dictionary, inst: Dictionary) -> void:
	match def.get("category", ""):
		"dot":
			CombatMath.resolve_dot_tick(
				int(inst.get("source_atk", 0)), int(inst.get("source_mag", 0)), int(inst.get("source_level", 1)),
				float(inst.get("source_crit_chance", 0.0)), float(inst.get("source_crit_mult", 1.0)),
				float(inst["magnitude"]), def.get("damage_type", "") == "magical", self,
			)
		"buff":
			if def.get("stat", "") == "hp_regen_flat":
				heal(int(round(float(inst["magnitude"]))))
			elif def.get("stat", "") == "mp_regen_flat":
				current_mp = clampi(current_mp + int(round(float(inst["magnitude"]))), 0, max_mp())


# ----------------------------------------------------------- Talent trees

## How many points this tier has earned by the current level -- derived
## generically from progression.json's unlock levels, not hardcoded tier
## sizes, so it stays correct if those numbers are retuned.
func available_points(tier: String) -> int:
	var cap: int = GameDB.level_cap()
	var a: int = GameDB.archetype_unlock_level()
	var s: int = GameDB.specialization_unlock_level()
	var m: int = GameDB.mastery_unlock_level()
	match tier:
		"base":
			return clampi(level, 0, a)
		"archetype":
			return clampi(level - a, 0, s - a)
		"specialization":
			return clampi(level - s, 0, m - s)
		"mastery":
			return clampi(level - m, 0, cap - m)
	return 0


func spent_points(tier: String) -> int:
	return _sum_ranks(allocated.get(tier, {}))


func _sum_ranks(ranks: Dictionary) -> int:
	var total := 0
	for id in ranks:
		total += int(ranks[id])
	return total


func unspent_points(tier: String) -> int:
	return available_points(tier) - spent_points(tier)


## The tree definition currently in scope for `tier` -- {} if the player
## hasn't picked an archetype (path) yet (archetype/specialization/mastery
## all need one, since specialization/mastery are just that same path's
## own later tiers, not a further branch), or always for a monster
## (class_id == ""), which has no talent trees at all.
func _tree_for(tier: String) -> Dictionary:
	if class_id == "":
		return {}
	if tier == "base":
		return GameDB.class_def(class_id)["trees"]["base"]
	if archetype_id == "":
		return {}
	return GameDB.path_def(class_id, archetype_id)[tier]


func _find_node(tree: Dictionary, node_id: String) -> Dictionary:
	for n in tree.get("nodes", []):
		if n["id"] == node_id:
			return n
	assert(false, "node %s not found" % node_id)
	return {}


## Spends one point into `node_id` in `tier`. `branch_id` is required the
## first time you spend into "archetype" -- which of the class's 3 named
## paths (DESIGN.md's Classes & Progression table) -- since that single
## point is both the choice and the tree's unlock; specialization and
## mastery need no branch_id of their own, since they're that same path's
## own later tiers, not a further fork. Returns false if the spend isn't
## legal right now (no points left, rank maxed, node's threshold not met,
## or no path picked yet) rather than asserting, since a UI needs to be
## able to just not offer an illegal option.
func spend_point(tier: String, node_id: String, branch_id: String = "") -> bool:
	if unspent_points(tier) <= 0:
		return false
	if tier == "archetype" and archetype_id == "":
		if branch_id == "" or not GameDB.path_ids(class_id).has(branch_id):
			return false
		archetype_id = branch_id
	if tier in ["specialization", "mastery"] and archetype_id == "":
		return false

	var tree := _tree_for(tier)
	if tree.is_empty():
		return false
	var node := _find_node(tree, node_id)
	if node.is_empty():
		return false
	var current_rank: int = allocated.get(tier, {}).get(node_id, 0)
	if current_rank >= int(node["max_rank"]):
		return false
	if int(node["threshold"]) > spent_points(tier):
		return false

	if not allocated.has(tier):
		allocated[tier] = {}
	allocated[tier][node_id] = current_rank + 1
	return true


func node_rank(tier: String, node_id: String) -> int:
	return int(allocated.get(tier, {}).get(node_id, 0))


func _stat_bonus(key: String) -> int:
	var total := 0
	for tier in TREE_TIERS_WITH_ALLOCATIONS:
		var tree := _tree_for(tier)
		if tree.is_empty():
			continue
		for node in tree.get("nodes", []):
			if node.has("effect") and node["effect"]["stat"] == key:
				total += node_rank(tier, node["id"]) * int(node["effect"]["per_rank"])
	for slot in equipped:
		# `bonuses` is 100% guaranteed base stats -- no random-bonus-attribute
		# roll exists yet to separate out and exempt (Phase 14), so enhancement
		# scales all of it per DESIGN.md's "Enhancement (approved)": +5%/level,
		# additive not compounded (+10 = x1.50).
		var base_bonus: int = int(GameDB.item_def(equipped[slot]).get("bonuses", {}).get(key, 0))
		var enhance_level := int(equipment_enhancement.get(slot, 0))
		total += int(round(base_bonus * (1.0 + 0.05 * enhance_level)))
	total += int(round(_status_stat_bonus(key)))
	return total


## Sums active status-effect contributions to `key` -- e.g. Weaken's
## "atk"/-1 vs Might's "atk"/+1 -- for the handful of core/derived stats
## (atk/def/mag/mdf/atk_speed/crit_chance/crit_damage) a status effect can
## share with items/talents via GameDB.STATUS_STAT_KEYS. The rest of that
## vocabulary (damage_taken, healing_received, barrier, ...) has no
## equivalent item/talent bonus, so it's never routed through
## _stat_bonus()/stat() at all -- callers read status_magnitude()
## directly instead (see CombatMath, take_damage()).
func _status_stat_bonus(key: String) -> float:
	var total := 0.0
	for effect_id in _statuses:
		if _statuses[effect_id].is_empty():
			continue
		var def := GameDB.status_effect_def(effect_id)
		if def.get("stat", "") != key:
			continue
		total += status_magnitude(effect_id) * float(def.get("sign", 1))
	return total


# --------------------------------------------------------------- Equipment

## Equips `item_id` into its own slot (or `slot`, if given -- see below),
## replacing whatever was there -- there's no inventory to return the old
## item to yet, so swapping gear just discards it (see README's
## gear-system caveat). A "ring"-type item fills whichever of the two
## ring slots is empty (ring_1 first), or replaces ring_1 if both are
## already full -- there's no UI yet to pick which ring slot, matching the
## no-browse/no-compare gear limitation.
##
## `slot` lets a one-handed weapon that defaults to main_hand (there's no
## separate "off-hand dagger" item -- DESIGN.md's Equipment & Appearance:
## "compatible secondary weapons") go into off_hand instead, for dual
## wielding; leave it "" for every other item, which always uses its own
## declared slot. Three restrictions silently no-op the equip instead of
## asserting (nothing to fall back to without an inventory): a two-handed
## weapon can never go in off_hand at all; equipping a weapon into
## off_hand while main_hand holds a two-handed weapon ("two-handed weapons
## occupy both hands"); and equipping a second *weapon* into off_hand
## without dual-wield eligibility (shields/foci are unrestricted -- only
## "compatible secondary weapons" are gated). Equipping a two-handed
## weapon into main_hand instead clears off_hand automatically, since
## that's always legal to resolve on its own.
##
## Returns false (and changes nothing) if the equip isn't legal right
## now -- the three restrictions below, or DESIGN.md's Rarity and sets:
## "Equipment has a required level at every multiple of 5 from 1 to
## 100" (ItemPickup2D only consumes a dropped item on a successful
## equip, so an under-level drop is simply left on the ground rather
## than vanishing for nothing).
func equip(item_id: String, slot: String = "") -> bool:
	var item: Dictionary = GameDB.item_def(item_id)
	if level < int(item.get("level", 1)):
		return false
	var slot_type: String = item["slot"]
	if slot == "":
		slot = slot_type
		if slot_type == "ring":
			if equipped.get("ring_1", "") != "" and equipped.get("ring_2", "") == "":
				slot = "ring_2"
			else:
				slot = "ring_1"
	if slot == "off_hand":
		if slot_type != "off_hand" and (not item.has("weapon_category") or _is_two_handed(item_id)):
			return false
		if _is_two_handed(equipped_item("main_hand")):
			return false
		if item.has("weapon_category") and not can_dual_wield():
			return false
	equipped[slot] = item_id
	equipment_enhancement.erase(slot)
	if slot == "main_hand" and _is_two_handed(item_id):
		equipped.erase("off_hand")
		equipment_enhancement.erase("off_hand")
	current_hp = mini(current_hp, max_hp())
	current_mp = mini(current_mp, max_mp())
	return true


func _is_two_handed(item_id: String) -> bool:
	if item_id == "" or not GameDB.item_def(item_id).has("weapon_category"):
		return false
	return int(GameDB.weapon_category_def(GameDB.item_def(item_id)["weapon_category"])["hands"]) == 2


func unequip(slot: String) -> void:
	equipped.erase(slot)
	equipment_enhancement.erase(slot)
	current_hp = mini(current_hp, max_hp())
	current_mp = mini(current_mp, max_mp())


## +1 through +10, guaranteed success -- no failure/downgrade/destruction
## risk (DESIGN.md's "Enhancement (approved)"). Returns false if the slot
## is empty or already at the +10 cap. Gold/material costs are
## deliberately not charged here: DESIGN.md marks the exact amounts
## "starting design, TBD" and there's no monster-material currency yet
## (that's the Phase 17 crafting system's job) -- inventing numbers for
## either would violate the project's no-guessing-TBD-values rule.
func enhance(slot: String) -> bool:
	if equipped_item(slot) == "":
		return false
	var current_level := int(equipment_enhancement.get(slot, 0))
	if current_level >= 10:
		return false
	equipment_enhancement[slot] = current_level + 1
	current_hp = mini(current_hp, max_hp())
	current_mp = mini(current_mp, max_mp())
	return true


func enhancement_level(slot: String) -> int:
	return int(equipment_enhancement.get(slot, 0))


func equipped_item(slot: String) -> String:
	return String(equipped.get(slot, ""))


## DESIGN.md's Rarity and sets: "Thresholds are 2/4/6 pieces, cumulative...
## Rings have their own, separate two-piece set track... Mixing sets...
## is allowed." Returns, for every set with at least one piece currently
## equipped, {"equipped": <piece count>, "thresholds_met": Array[int]} --
## purely detection, no stat bonus applied, since "individual set bonus
## effects themselves are TBD -- don't invent them."
func active_set_progress() -> Dictionary:
	var result: Dictionary = {}
	for set_id in GameDB.sets:
		var set_def: Dictionary = GameDB.sets[set_id]
		var count := 0
		if set_def["slot_type"] == "armor":
			for slot in set_def["items"]:
				if equipped_item(slot) == String(set_def["items"][slot]):
					count += 1
		else:
			for item_id in set_def["items"]:
				if equipped_item("ring_1") == String(item_id) or equipped_item("ring_2") == String(item_id):
					count += 1
		if count > 0:
			var thresholds: Array = GameDB.RING_SET_THRESHOLDS if set_def["slot_type"] == "ring" else GameDB.ARMOR_SET_THRESHOLDS
			var met: Array = thresholds.filter(func(t): return count >= t)
			result[set_id] = {"equipped": count, "thresholds_met": met}
	return result


## Every skill this character currently has learned (rank >= 1 in its
## node), across whichever trees are in scope -- plus the class's always-
## available basic attack. Keyed by skill id.
func learned_skills() -> Dictionary:
	var result: Dictionary = {}
	var attack: Dictionary = basic_attack()
	result[attack["id"]] = attack
	for tier in TREE_TIERS_WITH_ALLOCATIONS:
		var tree := _tree_for(tier)
		if tree.is_empty():
			continue
		for node in tree.get("nodes", []):
			if node.has("grants_skill") and node_rank(tier, node["id"]) >= 1:
				var skill: Dictionary = node["grants_skill"]
				result[skill["id"]] = skill
	return result


func can_use_skill(skill: Dictionary) -> bool:
	return is_ready(skill["id"]) and current_mp >= int(skill["mp_cost"])


## Total talent points currently spent, across every tier -- what a respec
## actually refunds, and what GameDB.respec_cost() is charged against.
func total_points_spent() -> int:
	var total := 0
	for tier in allocated:
		total += _sum_ranks(allocated[tier])
	return total


## Gold cost to respec right now -- the approved switching-fee formula,
## flat per character level (see GameDB.respec_cost()). Charge this
## *before* calling respec() -- it doesn't depend on allocation state, but
## staying consistent with the old call-before-clearing pattern costs
## nothing.
func respec_cost() -> int:
	return GameDB.respec_cost(level)


## Clears every spent point and the archetype (path) choice. `new_class_id`,
## if given, also changes the base class -- level and XP are untouched,
## matching DESIGN.md's "full respec reaches the base class" stance.
func respec(new_class_id: String = "") -> void:
	if new_class_id != "":
		class_id = new_class_id
	allocated.clear()
	archetype_id = ""
	current_hp = mini(current_hp, max_hp())
	current_mp = mini(current_mp, max_mp())


# --------------------------------------------------------- Talent loadouts

## Case-insensitive, per DESIGN.md's "search is case-insensitive" --
## returns -1 if no loadout has this name.
func find_loadout_index(name: String) -> int:
	var lower := name.to_lower()
	for i in loadouts.size():
		if String(loadouts[i]["name"]).to_lower() == lower:
			return i
	return -1


## Saves the current build (class/path/every tier's allocation) under
## `name`. Free and available anywhere -- no gold/town gating, same as
## respec() itself; that only applies to *activating* one. Fails if the
## name is blank, if it already exists and `overwrite` is false, or if
## this would be a 16th loadout (the approved cap is 15 per character).
func save_loadout(name: String, overwrite: bool = false) -> bool:
	var trimmed := name.strip_edges()
	if trimmed == "":
		return false
	var snapshot := {
		"name": trimmed,
		"class_id": class_id,
		"archetype_id": archetype_id,
		"allocated": allocated.duplicate(true),
	}
	var existing := find_loadout_index(trimmed)
	if existing != -1:
		if not overwrite:
			return false
		loadouts[existing] = snapshot
		return true
	if loadouts.size() >= MAX_LOADOUTS:
		return false
	loadouts.append(snapshot)
	return true


func rename_loadout(old_name: String, new_name: String) -> bool:
	var trimmed := new_name.strip_edges()
	if trimmed == "":
		return false
	var i := find_loadout_index(old_name)
	if i == -1:
		return false
	var clash := find_loadout_index(trimmed)
	if clash != -1 and clash != i:
		return false
	loadouts[i]["name"] = trimmed
	return true


## Copies `name` under `new_name`, subject to the same cap/blank/clash
## rules as save_loadout().
func duplicate_loadout(name: String, new_name: String) -> bool:
	var trimmed := new_name.strip_edges()
	if trimmed == "" or loadouts.size() >= MAX_LOADOUTS:
		return false
	var i := find_loadout_index(name)
	if i == -1 or find_loadout_index(trimmed) != -1:
		return false
	var copy: Dictionary = loadouts[i].duplicate(true)
	copy["name"] = trimmed
	loadouts.append(copy)
	return true


func delete_loadout(name: String) -> bool:
	var i := find_loadout_index(name)
	if i == -1:
		return false
	loadouts.remove_at(i)
	return true


## Makes `name` the live build -- same mechanical effect as respec(), just
## rebuilding toward a saved target instead of an empty one. No gold/town
## gating here either (see TalentScreen, which charges the same switching
## fee as a full respec and requires the same NPC before calling this).
## Replays every stored point through the normal spend_point() path rather
## than writing `allocated` directly, so it "must still validate point
## budgets and prerequisites like any other respec" -- DESIGN.md's own
## wording -- instead of being a way around that validation. Any point
## that can no longer legally be spent (data changed since the save, e.g.)
## is simply left unspent rather than failing the whole activation.
func activate_loadout(name: String) -> bool:
	var i := find_loadout_index(name)
	if i == -1:
		return false
	var loadout: Dictionary = loadouts[i]
	var target_archetype: String = loadout.get("archetype_id", "")
	var target_allocated: Dictionary = loadout.get("allocated", {})
	respec(loadout["class_id"])
	for tier in TREE_TIERS_WITH_ALLOCATIONS:
		var target: Dictionary = target_allocated.get(tier, {})
		if target.is_empty():
			continue
		var progress := true
		while progress:
			progress = false
			for node_id in target:
				var want: int = int(target[node_id])
				while node_rank(tier, node_id) < want:
					var branch_id := target_archetype if (tier == "archetype" and archetype_id == "") else ""
					if not spend_point(tier, node_id, branch_id):
						break
					progress = true
	return true
