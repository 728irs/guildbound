class_name GameDB
extends RefCounted
## Static access to all design data in res://data/*.json.
## Call GameDB.ensure_loaded() once (every accessor does it for you).

const DATA_DIR := "res://data/"
const STAT_KEYS: Array[String] = ["hp", "mp", "atk", "def", "mag", "mdf"]
## "atk_speed"/"crit_chance"/"crit_damage" are percentage points (e.g. a
## +10 crit_chance bonus is +10 percentage points of crit chance) --
## Combatant.attack_speed_bonus()/crit_chance()/crit_multiplier() divide
## by 100 to fold them into DESIGN.md's decimal-fraction formulas.
const DUMP_STAT_KEYS: Array[String] = [
	"atk", "def", "mag", "mdf", "max_hp", "max_mp",
	"atk_speed", "crit_chance", "crit_damage",
]
const SKILL_KINDS: Array[String] = ["melee", "ranged", "magic", "heal", "buff"]
const STATUS_CATEGORIES: Array[String] = ["dot", "control", "debuff", "buff", "cleanse"]
const STATUS_DAMAGE_TYPES: Array[String] = ["physical", "magical"]
const STATUS_STACKING: Array[String] = ["refresh", "intensity"]
## DESIGN.md's Status effects table: what a "control"-category effect
## actually prevents/forces. Not exhaustive of every verb in the table
## (e.g. Blind/Taunt are handled directly by their own id elsewhere), just
## the ids CombatBody2D-level code checks against.
const STATUS_CONTROLS: Array[String] = [
	"stun", "root", "slow", "silence", "disarm", "fear", "blind", "taunt", "sleep", "immunity",
]
## DESIGN.md's Knockback/stagger notes: "bosses are generally immune to
## root/freeze/stun/fear/sleep and usually immune to slow/silence too...
## taunt immunity decided per-encounter". Taunt is deliberately left out
## (its immunity is a per-encounter authoring decision, not a blanket
## rule) and "usually" for slow/silence is simplified to "always", since
## modeling per-ability exceptions needs content this pass doesn't have.
## Mini-bosses get the same list as bosses -- DESIGN.md's Enemy tier
## table lists mini-boss stagger as merely "Conditional" (same as Boss),
## not spelling out separate CC immunity, so this pass treats them alike.
const BOSS_IMMUNE_CONTROLS: Array[String] = ["stun", "root", "fear", "sleep", "slow", "silence"]
## Stats a Debuff/Buff-category status effect's "stat" field may name.
## Deliberately a *separate* vocabulary from DUMP_STAT_KEYS: items and
## talent-tree nodes only ever grant the six core/derived combat stats, so
## keeping these apart means no item/talent can accidentally grant
## "barrier" or "dodge_chance" just because a stat-key list it happens to
## share got extended for status effects. Combatant._stat_bonus() is the
## only place both vocabularies get folded together, per-stat, at read time.
const STATUS_STAT_KEYS: Array[String] = [
	"atk", "def", "mag", "mdf", "atk_speed", "crit_chance", "crit_damage",
	"damage_taken", "healing_received", "crit_chance_taken", "move_speed",
	"mp_regen", "hp_regen_flat", "mp_regen_flat", "barrier", "dodge_chance",
	"knockback_resistance",
]
## DESIGN.md's Knockback, stagger, and interrupts: a weapon category's
## impact tier (its "impact" field, when it has one at all -- magic
## implements like Wand/Scepter/Mage Staff don't, since "magical-attack
## impact is determined per individual skill, not weapon table", and no
## skill specifies one yet) and the initial-hitstun seconds that tier
## inflicts on a landed hit.
const IMPACT_TIERS: Array[String] = ["light", "medium", "heavy"]
const IMPACT_HITSTUN: Dictionary = {"light": 0.10, "medium": 0.20, "heavy": 0.35}
## DESIGN.md's "Weapon-category -> attack animation grouping" -- the
## CharacterVisual.STATES id (minus the "attack_" prefix) a weapon
## category's basic attack plays, recorded here once that category's
## animation group is actually produced and approved. "fist" ->
## CharacterVisual.trigger_fist_attack()'s alternating right punch/left
## hook (Fist Weapons/Claws); "slash1h" -> trigger_slash1h_attack()'s
## single one-handed swing (Dagger/One-Handed Sword/One-Handed Axe/Mace).
## Every other category is still unassigned.
const ATTACK_GROUPS: Array[String] = ["fist", "slash1h"]
## DESIGN.md explicitly calls its own 14/32/65 reference numbers
## "illustrative relative distances", not fixed world-unit requirements --
## these px/sec knockback-impulse speeds (that scale, x10) are a
## placeholder standing in for real tuning, same spirit as CombatMath's
## mitigation K.
const IMPACT_KNOCKBACK_SPEED: Dictionary = {"light": 140.0, "medium": 320.0, "heavy": 650.0}
## A monster's size/rank bracket (DESIGN.md's Knockback/stagger Enemy
## tier table) -- drives how much knockback/stagger it takes and whether
## it uses the boss/elite stagger-meter mechanic at all. Monsters default
## to "standard" (GameDB.monster_tier()) when their data omits this.
const MONSTER_TIERS: Array[String] = ["standard", "large", "elite", "mini_boss", "boss"]
## DESIGN.md's Active defense: avoidance rolls that need a shield (block)
## are gated on the off_hand item actually being one, not just occupying
## the slot -- a Mage's arcane focus or a Rogue's off-hand dagger isn't a
## shield. The only kind defined so far; more (ammo pouch, focus, ...)
## can join later without any existing data needing to change.
const ITEM_KINDS: Array[String] = ["shield"]
## DESIGN.md's Combat engagement and AI: which archetype paths count as
## "tank" for the 300%-threat multiplier -- "a specialization property,
## not an armor property", explicitly left undecided by DESIGN.md itself.
## Empty until that's a real content decision; see Combatant.threat_multiplier().
const TANK_PATHS: Array[String] = []
const TREE_TIERS: Array[String] = ["base", "archetype", "specialization", "mastery"]
## DESIGN.md's Skins & Visual Identity: the only two genders `CharacterVisual`
## renders -- matches `assets/characters/<gender>/skins/<skin_id>/...`.
const SKIN_GENDERS: Array[String] = ["male", "female"]
## The slot *type* an item's own "slot" field may declare -- DESIGN.md's
## Equipment & Appearance slot table (13 standard types; "ring" covers
## both ring slots, resolved to a physical slot by Combatant.equip()) plus
## "specialty" (class-specific: relic/ammunition/focus, exact coverage
## still TBD per DESIGN.md).
const ITEM_SLOT_TYPES: Array[String] = [
	"head", "shoulders", "chest", "gloves", "legs", "boots", "back", "belt",
	"main_hand", "off_hand", "neck", "ring", "specialty",
]
## Every physical equip slot a Combatant can have filled -- 13 standard
## slots (rings split into two physical slots) plus 1 specialty = 14,
## matching DESIGN.md's Equipment & Appearance slot table.
const EQUIP_SLOTS: Array[String] = [
	"head", "shoulders", "chest", "gloves", "legs", "boots", "back", "belt",
	"main_hand", "off_hand", "neck", "ring_1", "ring_2", "specialty",
]
## DESIGN.md's Equipment Economy, Rarity, and Crafting: five rarities,
## **Mythic explicitly removed** -- not a lower tier to reintroduce
## later. Ordered low to high, so index comparisons (e.g. "is this
## epic-or-above") work directly -- see rarity_index().
const RARITY_IDS: Array[String] = ["common", "uncommon", "rare", "epic", "legendary"]
## DESIGN.md's "Only six core armor slots count toward a set... Cape,
## belt, neck, weapons, off-hands, and specialty items never contribute
## to a set" -- rings get their own separate two-piece track instead
## (see sets.json's "ring"-type sets), so they're deliberately not here.
const ARMOR_SET_SLOTS: Array[String] = ["head", "shoulders", "chest", "gloves", "legs", "boots"]
## Cumulative set-bonus thresholds -- DESIGN.md's "Thresholds are 2/4/6
## pieces, cumulative, with no 3/5/7/8 bonuses" for the six-slot armor
## track, vs. the ring track's own single two-piece threshold.
const ARMOR_SET_THRESHOLDS: Array[int] = [2, 4, 6]
const RING_SET_THRESHOLDS: Array[int] = [2]

## DESIGN.md's "Equipment numerical budgets (approved)": the reference
## weapon power `P` by level -- "the baseline every weapon's guaranteed
## attack is built from". Keyed by level since item level is already
## validated to be 1 or a multiple of 5 up to 100 (_validate_item), which
## exactly matches this table's granularity -- no interpolation needed.
const WEAPON_POWER_BY_LEVEL: Dictionary = {
	1: 10, 5: 20, 10: 35, 15: 50, 20: 70, 25: 90, 30: 115, 35: 145, 40: 180,
	45: 220, 50: 265, 55: 315, 60: 375, 65: 445, 70: 525, 75: 620, 80: 730,
	85: 855, 90: 1000, 95: 1165, 100: 1350,
}
## DESIGN.md's source quality factors -- multiply into every item's
## guaranteed stats depending on where it came from.
const SOURCE_QUALITY_IDS: Array[String] = [
	"vendor", "regular_monster", "crafted", "elite", "boss",
	"crafted_legendary", "boss_legendary",
]
const SOURCE_QUALITY_FACTORS: Dictionary = {
	"vendor": 0.80, "regular_monster": 1.00, "crafted": 1.15, "elite": 1.20,
	"boss": 1.35, "crafted_legendary": 1.40, "boss_legendary": 1.50,
}
## DESIGN.md's armor slot shares of "the full armor budget" -- sums to
## 1.0 across the 8 armor-ish slots it lists (checked in validate()).
## Note: weapon slots (main_hand/off_hand) and accessories (neck/
## ring_1/ring_2/specialty) aren't part of this table at all.
const ARMOR_SLOT_SHARES: Dictionary = {
	"chest": 0.25, "legs": 0.20, "head": 0.15, "shoulders": 0.10,
	"gloves": 0.10, "boots": 0.10, "back": 0.05, "belt": 0.05,
}
const ARMOR_TYPE_IDS: Array[String] = ["cloth", "medium", "heavy"]
## Each armor type's attack/defense factors (DESIGN.md: "unchanged from
## the original spec, reaffirmed here").
const ARMOR_TYPE_FACTORS: Dictionary = {
	"cloth": {"pdef": 0.50, "mdef": 1.50, "patk": 0.25, "matk": 1.00},
	"medium": {"pdef": 1.00, "mdef": 1.00, "patk": 0.75, "matk": 0.75},
	"heavy": {"pdef": 1.50, "mdef": 0.50, "patk": 1.00, "matk": 0.25},
}
## DESIGN.md's Crafting and capital services: exactly these four NPC
## crafters (consolidated down from an earlier eight) -- see
## data/crafters.json for each one's scope.
const CRAFTER_IDS: Array[String] = ["blacksmith", "outfitter", "weapons_engineer", "artificer"]
## "All four crafters share the same ten rank titles, each unlocking
## that crafter's next two five-level recipe tiers" -- index 0 is rank 1.
const CRAFTER_RANK_TITLES: Array[String] = [
	"Apprentice", "Journeyman", "Adept", "Expert", "Artisan",
	"Master", "Grandmaster", "Master Artisan", "Highmaster", "Legendary",
]
const CRAFTER_MAX_RANK := 10

static var _loaded := false
static var classes: Dictionary = {}       # id -> class dict
static var monsters: Dictionary = {}      # id -> monster dict
static var items: Dictionary = {}         # id -> item dict
static var weapon_categories: Dictionary = {}   # id -> weapon category dict
static var status_effects: Dictionary = {}      # id -> status effect dict
static var knockback_resistance: Dictionary = {}    # path (archetype) id -> fraction, Lv10 value
static var progression: Dictionary = {}
static var appearance: Dictionary = {}    # hair_styles/body_types -> Array of dicts
static var crafters: Dictionary = {}      # id -> crafter dict (name/scope)
static var recipes: Dictionary = {}       # id -> recipe dict
static var rarities: Dictionary = {}      # id -> rarity dict (name/color/random_bonus_attributes)
static var sets: Dictionary = {}          # id -> armor/ring set dict
## Phase 19: quest tracking. v1 objective types are "kill" (monster_id +
## count, driven by Enemy2D._on_death()) and "reach_level" (party level,
## needs no new tracking system at all) -- a "collect N material" type is
## still NOT supported: Phase 20 added real materials/an inventory for a
## collected item to live in, but no quest references a collect-style
## objective yet (it's data/content work, not a remaining systems gap).
static var quests: Dictionary = {}        # id -> quest dict
## Phase 20: stackable crafting/quest materials (monster drops only --
## see DESIGN.md's "no mining/gathering" decision) distinct from
## items.json's equipment-only schema (no slot/rarity/bonuses here).
static var materials: Dictionary = {}     # id -> material dict
## DESIGN.md's Skins & Visual Identity (2026-12-11): a skin is one complete,
## flattened sprite set (see assets/characters/README.md), purely cosmetic,
## entirely independent of equipped gear. id -> {"id", "gender", "name",
## "default"? (bool, exactly one true per gender -- see default_skin_id())}.
static var skins: Dictionary = {}         # id -> skin dict


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	for c in _load("classes.json")["classes"]:
		classes[c["id"]] = c
	for m in _load("monsters.json")["monsters"]:
		monsters[m["id"]] = m
	for i in _load("items.json")["items"]:
		items[i["id"]] = i
	for w in _load("weapons.json")["weapon_categories"]:
		weapon_categories[w["id"]] = w
	for s in _load("status_effects.json")["status_effects"]:
		status_effects[s["id"]] = s
	knockback_resistance = _load("knockback_resistance.json")["knockback_resistance"]
	progression = _load("progression.json")
	appearance = _load("appearance.json")
	for r in _load("rarities.json")["rarities"]:
		rarities[r["id"]] = r
	for s in _load("sets.json")["sets"]:
		sets[s["id"]] = s
	for c in _load("crafters.json")["crafters"]:
		crafters[c["id"]] = c
	for r in _load("recipes.json")["recipes"]:
		recipes[r["id"]] = r
	for q in _load("quests.json")["quests"]:
		quests[q["id"]] = q
	for m in _load("materials.json")["materials"]:
		materials[m["id"]] = m
	for s in _load("skins.json")["skins"]:
		skins[s["id"]] = s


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


static func class_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(classes.has(id), "Unknown class: " + id)
	return classes[id]


static func monster(id: String) -> Dictionary:
	ensure_loaded()
	assert(monsters.has(id), "Unknown monster: " + id)
	return monsters[id]


static func item_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(items.has(id), "Unknown item: " + id)
	return items[id]


## DESIGN.md's Rarity and sets table -- name/color/random_bonus_attributes
## for one of the five approved rarities (RARITY_IDS).
static func rarity_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(rarities.has(id), "Unknown rarity: " + id)
	return rarities[id]


## `id`'s position in RARITY_IDS (0 = Common ... 4 = Legendary) -- lets
## callers compare rarities ("is this epic-or-above") without hardcoding
## the ordering themselves. See sets' epic/legendary-only restriction.
static func rarity_index(id: String) -> int:
	ensure_loaded()
	return RARITY_IDS.find(id)


## One armor (six-core-slot) or ring (two-piece) set -- DESIGN.md's
## "Sets are a rare feature of Epic/Legendary items, not every item."
## See Combatant.active_set_progress() for which thresholds a character
## currently has equipped toward it; the bonus *effects* themselves are
## explicitly TBD per DESIGN.md, so nothing here grants one.
static func set_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(sets.has(id), "Unknown set: " + id)
	return sets[id]


## DESIGN.md's reference weapon power `P` for `level` (WEAPON_POWER_BY_LEVEL).
static func weapon_power(level: int) -> int:
	assert(WEAPON_POWER_BY_LEVEL.has(level), "No reference weapon power defined for level " + str(level))
	return int(WEAPON_POWER_BY_LEVEL[level])


## DESIGN.md's source quality multiplier for one of SOURCE_QUALITY_IDS.
static func source_quality_factor(id: String) -> float:
	assert(SOURCE_QUALITY_FACTORS.has(id), "Unknown source quality: " + id)
	return float(SOURCE_QUALITY_FACTORS[id])


## DESIGN.md's approved formula: "Weapon guaranteed attack = P *
## weapon_power_factor * source_factor * (1 + 0.05*enhancement)".
## `weapon_power_factor` is each weapon category's own share of P --
## DESIGN.md says this "sits alongside the base-interval table already
## approved", but that table (weapons.json/WEAPON_CATEGORIES) only
## actually carries hands/base_interval/impact; no per-category power
## factor is written down anywhere in DESIGN.md despite the cross-
## reference. Rather than invent 24 numbers, this takes the factor as a
## caller-supplied parameter so the formula is ready to use the moment
## that table is actually supplied -- see DESIGN.md's reconciliation
## notes for Phase 16.
static func weapon_guaranteed_attack(level: int, weapon_power_factor: float, source_id: String, enhancement_level: int = 0) -> int:
	var value := weapon_power(level) * weapon_power_factor * source_quality_factor(source_id) * (1.0 + 0.05 * enhancement_level)
	return int(round(value))


## DESIGN.md's armor slot-share/type-factor formula, applied against a
## caller-supplied `total_armor_budget` -- DESIGN.md gives per-slot
## shares and per-type factors for PDEF/MDEF/PATK/MATK but, unlike
## weapons' reference power `P`, never actually states what the "full
## armor budget" magnitude is at a given level, so that total is a
## parameter here rather than an invented number. See Phase 16 notes.
static func armor_slot_stat_budget(total_armor_budget: float, slot: String, armor_type: String, stat_key: String) -> float:
	assert(ARMOR_SLOT_SHARES.has(slot), "Not an armor-budget slot: " + slot)
	assert(ARMOR_TYPE_FACTORS.has(armor_type), "Unknown armor type: " + armor_type)
	var type_factors: Dictionary = ARMOR_TYPE_FACTORS[armor_type]
	assert(type_factors.has(stat_key), "Armor type factors have no entry for stat " + stat_key)
	return total_armor_budget * float(ARMOR_SLOT_SHARES[slot]) * float(type_factors[stat_key])


## One of the four approved crafters (CRAFTER_IDS) -- name/scope.
static func crafter_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(crafters.has(id), "Unknown crafter: " + id)
	return crafters[id]


## CRAFTER_RANK_TITLES[rank - 1] -- `rank` is 1-10.
static func crafter_rank_title(rank: int) -> String:
	assert(rank >= 1 and rank <= CRAFTER_MAX_RANK, "Crafter rank out of range: " + str(rank))
	return CRAFTER_RANK_TITLES[rank - 1]


## Which crafter rank's "recipe equipment levels" range (1-10, 11-20, ...,
## 91-100) covers `level` -- i.e. the minimum rank needed to unlock a
## recipe for gear of that level. `level` must be 1-100.
static func crafter_rank_for_level(level: int) -> int:
	assert(level >= 1 and level <= 100, "Level out of range: " + str(level))
	return clampi(int(ceil(level / 10.0)), 1, CRAFTER_MAX_RANK)


## One recipe: {"id", "crafter_id", "output_item_id", "equipment_level",
## "legendary" (optional, default false)}. See PartyState.can_craft()/
## craft() for the rank/discovery gating, and DESIGN.md's reconciliation
## notes for why this table has no real entries yet.
static func recipe_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(recipes.has(id), "Unknown recipe: " + id)
	return recipes[id]


## One quest: {"id", "name", "description", "level_min", "requires"
## (Array[String] of prerequisite quest ids), "objective"
## ({"type":"kill","monster_id","count"} or {"type":"reach_level","level"}),
## "rewards" ({"xp"?, "gold"?}, either optional)}. See QuestState for the
## runtime unlock/progress/turn-in logic.
static func quest_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(quests.has(id), "Unknown quest: " + id)
	return quests[id]


static func material_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(materials.has(id), "Unknown material: " + id)
	return materials[id]


## DESIGN.md's Skins & Visual Identity -- one skin's static def (id/gender/
## name/default).
static func skin_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(skins.has(id), "Unknown skin: " + id)
	return skins[id]


## Every skin belonging to `gender` ("male"/"female"), in data order -- what
## a future skin-select UI would list and what Combatant's unlock checks
## filter against.
static func skins_for_gender(gender: String) -> Array:
	ensure_loaded()
	var result: Array = []
	for id in skins:
		if String(skins[id].get("gender", "")) == gender:
			result.append(skins[id])
	return result


## The one skin per gender marked "default": true -- every character of
## that gender starts with exactly this skin unlocked, so there's always
## something to render. Asserts rather than returning "" since a gender
## with no default skin is a data bug (see _validate_skins()), not a
## reachable runtime state.
static func default_skin_id(gender: String) -> String:
	ensure_loaded()
	for id in skins:
		if String(skins[id].get("gender", "")) == gender and bool(skins[id].get("default", false)):
			return id
	assert(false, "No default skin defined for gender " + gender)
	return ""


## Whether `id` is anything InventoryState can actually hold -- an
## equipment item_id or a material_id. Used wherever something needs to
## accept either kind of stack without caring which (loot tables,
## ItemPickup2D's single pickup-in-the-world type).
static func is_stack_id(id: String) -> bool:
	ensure_loaded()
	return items.has(id) or materials.has(id)


## One of DESIGN.md's 24 weapon categories (Equipment & Appearance's
## "Weapons and approved initial attack intervals" table) -- `hands` (1 or
## 2) and `base_interval` (seconds per basic attack before any
## attack-speed bonus). See Combatant.weapon_category()/attack_interval().
static func weapon_category_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(weapon_categories.has(id), "Unknown weapon category: " + id)
	return weapon_categories[id]


## One entry from DESIGN.md's Status effects table -- its static *shape*
## (category, tick_interval/damage_type for a DoT, which "control" verb a
## Control-category effect enforces, which stat a Debuff/Buff modifies
## and in which direction, stacking behavior, cleanse eligibility). The
## per-application specifics DESIGN.md also calls out (source, target,
## duration, magnitude) aren't part of this static def -- they're
## whatever ability applies the effect passes to
## Combatant.apply_status().
static func status_effect_def(id: String) -> Dictionary:
	ensure_loaded()
	assert(status_effects.has(id), "Unknown status effect: " + id)
	return status_effects[id]


## DESIGN.md's Active defense knockback-resistance table -- the flat
## Lv10/archetype-tier value for `path_id` (e.g. "knight" -> 0.80), or
## 0.0 if `path_id` is "" (no archetype picked yet) or unrecognized.
## Base-job (pre-level-10) values are explicitly undecided per DESIGN.md,
## so 0.0 doubles as that placeholder too -- see Combatant.knockback_
## resistance() and DESIGN.md's Needs reconciliation notes.
static func knockback_resistance_for(path_id: String) -> float:
	ensure_loaded()
	return float(knockback_resistance.get(path_id, 0.0))


## A monster's DESIGN.md Enemy tier bracket -- "standard" if its data
## doesn't say otherwise (every monster in data/monsters.json today is a
## small/standard trash mob, so none of them need to say so explicitly).
static func monster_tier(monster_id: String) -> String:
	return String(monster(monster_id).get("tier", "standard"))


## Which item (if any) `monster_id` actually drops this time -- each loot
## entry rolls independently against its own `chance`, so a monster can in
## principle drop more than one. [] for a monster with no loot table.
static func roll_loot(monster_id: String) -> Array[String]:
	var dropped: Array[String] = []
	for entry in monster(monster_id).get("loot", []):
		if randf() < float(entry["chance"]):
			dropped.append(entry["item_id"])
	return dropped


static func level_cap() -> int:
	ensure_loaded()
	return progression["level_cap"]


static func tree_points(tier: String) -> int:
	ensure_loaded()
	return progression["tree_points"][tier]


static func archetype_unlock_level() -> int:
	ensure_loaded()
	return progression["archetype_unlock_level"]


static func specialization_unlock_level() -> int:
	ensure_loaded()
	return progression["specialization_unlock_level"]


static func mastery_unlock_level() -> int:
	ensure_loaded()
	return progression["mastery_unlock_level"]


## Gold cost to switch specialization/reset talents/activate a different
## loadout at `level` -- the approved switching-fee formula (Progression &
## Balance Handoff V1.1), flat per character level regardless of how many
## points are actually spent, capped at 100,000. See DESIGN.md's
## "Full respec, reaching all the way back to the base class itself."
static func respec_cost(level: int) -> int:
	var raw := 100 + 100 * maxi(0, mini(level, 40) - 10) \
		+ 1000 * maxi(0, mini(level, 70) - 40) \
		+ 10000 * maxi(0, level - 70)
	return mini(100000, raw)


static func companion_leash_distance() -> float:
	ensure_loaded()
	return float(progression["companion_leash_distance"])


static func companion_teleport_distance() -> float:
	ensure_loaded()
	return float(progression["companion_teleport_distance"])


## Every path (archetype) id a class offers, in order -- DESIGN.md's
## Classes & Progression table, e.g. warrior -> [fighter, knight, paladin].
## Each is a single linear chain (archetype at 10 -> specialization at 40
## -> mastery at 70), not a further branch -- see path_def().
static func path_ids(class_id: String) -> Array:
	var paths: Array = class_def(class_id)["trees"]["paths"]
	return paths.map(func(p): return p["id"])


## The whole path entry for `path_id` under `class_id`: its three named
## tiers (`name` == the level-10 archetype name, `specialization_name`,
## `mastery_name`) and their three talent trees (`archetype`,
## `specialization`, `mastery`, each {points, nodes} like the base tree).
static func path_def(class_id: String, path_id: String) -> Dictionary:
	for p in class_def(class_id)["trees"]["paths"]:
		if p["id"] == path_id:
			return p
	assert(false, "Unknown path %s for class %s" % [path_id, class_id])
	return {}


## The appearance option pools the two CharacterSelectScreen presets pick
## their fixed values from (Phase 21 -- no longer player-chosen). Only
## hair and body type remain here -- eye_styles()/face_styles() were
## removed in Phase 22 once CharacterVisual merged face/eyes into the
## `body` render layer, since nothing (not even a fixed preset) ever
## varies them independently of the rest of the body anymore. Hair is
## purely a cosmetic stored choice with no visual effect yet (no real
## art); body types additionally carry a `size` that actually resizes
## CombatBody2D's placeholder rect, since that's physically meaningful
## even without art. See DESIGN.md's Presentation & Art.
static func hair_styles() -> Array:
	ensure_loaded()
	return appearance["hair_styles"]


static func body_types() -> Array:
	ensure_loaded()
	return appearance["body_types"]


static func body_type_def(id: String) -> Dictionary:
	ensure_loaded()
	for b in appearance["body_types"]:
		if b["id"] == id:
			return b
	assert(false, "Unknown body type: " + id)
	return {}


## Checks cross-references and structural invariants in the data. Returns a
## list of problems (empty = OK).
static func validate() -> Array[String]:
	ensure_loaded()
	var errors: Array[String] = []
	for id in classes:
		_validate_class(errors, id, classes[id])
	for id in monsters:
		_validate_combatant_kit(errors, id, monsters[id])
		_validate_loot(errors, id, monsters[id])
	_validate_weapon_categories(errors)
	_validate_rarities(errors)
	for id in items:
		_validate_item(errors, id, items[id])
	for id in status_effects:
		_validate_status_effect(errors, id, status_effects[id])
	_validate_knockback_resistance(errors)
	if archetype_unlock_level() >= specialization_unlock_level() or specialization_unlock_level() >= mastery_unlock_level() or mastery_unlock_level() >= level_cap():
		errors.append("progression: unlock levels must strictly increase up to the level cap")
	_validate_appearance(errors)
	for id in sets:
		_validate_set(errors, id, sets[id])
	_validate_armor_slot_shares(errors)
	_validate_crafters(errors)
	for id in recipes:
		_validate_recipe(errors, id, recipes[id])
	for id in quests:
		_validate_quest(errors, id, quests[id])
	_validate_skins(errors)
	return errors


## Sanity check on the ARMOR_SLOT_SHARES const itself (DESIGN.md's
## 25/20/15/10/10/10/5/5 slot-share table should sum to the full budget).
static func _validate_armor_slot_shares(errors: Array[String]) -> void:
	var total := 0.0
	for slot in ARMOR_SLOT_SHARES:
		total += float(ARMOR_SLOT_SHARES[slot])
	if not is_equal_approx(total, 1.0):
		errors.append("ARMOR_SLOT_SHARES: slot shares sum to %.3f, not 1.0" % total)


## DESIGN.md's "Four NPC crafters (consolidated down from an earlier
## eight)" -- exactly CRAFTER_IDS, no more, no fewer, each with a
## name/scope.
static func _validate_crafters(errors: Array[String]) -> void:
	for id in CRAFTER_IDS:
		if not crafters.has(id):
			errors.append("crafters: missing the approved crafter %s" % id)
	for id in crafters:
		if not CRAFTER_IDS.has(id):
			errors.append("crafters: %s isn't one of the four approved crafters" % id)
			continue
		var c: Dictionary = crafters[id]
		if String(c.get("name", "")) == "":
			errors.append("crafters: %s has no name" % id)
		if String(c.get("scope", "")) == "":
			errors.append("crafters: %s has no scope" % id)


## One recipe's crafter_id/output_item_id/equipment_level all resolve to
## something real. `legendary` recipes still need a real equipment_level
## (DESIGN.md's "requiring both the appropriate rank and difficult
## materials" -- the rank half of that is this recipe's own
## equipment_level via crafter_rank_for_level()).
static func _validate_recipe(errors: Array[String], id: String, r: Dictionary) -> void:
	var crafter_id: String = String(r.get("crafter_id", ""))
	if not CRAFTER_IDS.has(crafter_id):
		errors.append("recipes: %s has no valid crafter_id" % id)
	var output_item_id: String = String(r.get("output_item_id", ""))
	if not items.has(output_item_id):
		errors.append("recipes: %s's output_item_id %s isn't a real item" % [id, output_item_id])
	var level: int = int(r.get("equipment_level", -1))
	if level < 1 or level > 100:
		errors.append("recipes: %s has no valid equipment_level (1-100)" % id)


## A quest's "requires" ids all point at other real quests (and never at
## itself -- a self-requirement could never unlock), and its objective is
## one of the two v1-supported types with the fields that type needs.
static func _validate_quest(errors: Array[String], id: String, q: Dictionary) -> void:
	for req in q.get("requires", []):
		if req == id:
			errors.append("quests: %s requires itself" % id)
		elif not quests.has(req):
			errors.append("quests: %s requires unknown quest %s" % [id, req])
	var objective: Dictionary = q.get("objective", {})
	match String(objective.get("type", "")):
		"kill":
			if not monsters.has(String(objective.get("monster_id", ""))):
				errors.append("quests: %s's kill objective references unknown monster %s" % [id, objective.get("monster_id", "<missing>")])
			if int(objective.get("count", 0)) < 1:
				errors.append("quests: %s's kill objective needs count >= 1" % id)
		"reach_level":
			if int(objective.get("level", 0)) < 1:
				errors.append("quests: %s's reach_level objective needs level >= 1" % id)
		_:
			errors.append("quests: %s has no valid objective type (kill/reach_level)" % id)


## DESIGN.md's "Five rarities only -- Mythic is explicitly removed" --
## exactly RARITY_IDS, no more, no fewer, each with a name/color and a
## random_bonus_attributes count (0/1/2/3/4, per the rarity table).
static func _validate_rarities(errors: Array[String]) -> void:
	for id in RARITY_IDS:
		if not rarities.has(id):
			errors.append("rarities: missing the approved rarity %s" % id)
	for id in rarities:
		if not RARITY_IDS.has(id):
			errors.append("rarities: %s isn't one of the five approved rarities (Mythic is explicitly removed)" % id)
			continue
		var r: Dictionary = rarities[id]
		if String(r.get("name", "")) == "":
			errors.append("rarities: %s has no name" % id)
		if String(r.get("color", "")) == "":
			errors.append("rarities: %s has no color" % id)
		var count := int(r.get("random_bonus_attributes", -1))
		if count < 0 or count > 4:
			errors.append("rarities: %s random_bonus_attributes must be 0-4, got %d" % [id, count])


static func _validate_knockback_resistance(errors: Array[String]) -> void:
	for path_id in knockback_resistance:
		var value: float = float(knockback_resistance[path_id])
		if value < 0.0 or value > 1.0:
			errors.append("knockback_resistance: %s must be between 0 and 1, got %f" % [path_id, value])


## Each appearance category needs at least one entry, no duplicate ids
## within it, and body types additionally need a valid 2-element positive
## `size` -- that's what CharacterSelectScreen's presets pick from and
## what resizes CombatBody2D's placeholder rect.
static func _validate_appearance(errors: Array[String]) -> void:
	for key in ["hair_styles", "body_types"]:
		var list: Array = appearance.get(key, [])
		if list.is_empty():
			errors.append("appearance: %s has no entries" % key)
		var seen_ids: Dictionary = {}
		for entry in list:
			var id: String = entry.get("id", "")
			if id == "":
				errors.append("appearance: an entry in %s has no id" % key)
			elif seen_ids.has(id):
				errors.append("appearance: %s has duplicate id %s" % [key, id])
			seen_ids[id] = true
	for b in appearance.get("body_types", []):
		var size: Array = b.get("size", [])
		if size.size() != 2 or float(size[0]) <= 0.0 or float(size[1]) <= 0.0:
			errors.append("appearance: body type %s needs a 2-element positive size" % b.get("id", "?"))


static func _validate_weapon_categories(errors: Array[String]) -> void:
	for id in weapon_categories:
		var w: Dictionary = weapon_categories[id]
		if not [1, 2].has(int(w.get("hands", -1))):
			errors.append("weapon category %s: hands must be 1 or 2" % id)
		if float(w.get("base_interval", -1.0)) <= 0.0:
			errors.append("weapon category %s: base_interval must be positive" % id)
		if w.has("impact") and not IMPACT_TIERS.has(w["impact"]):
			errors.append("weapon category %s: unknown impact tier %s" % [id, w["impact"]])
		if w.has("attack_group") and not ATTACK_GROUPS.has(w["attack_group"]):
			errors.append("weapon category %s: unknown attack_group %s" % [id, w["attack_group"]])
		if w.has("projectile") and typeof(w["projectile"]) != TYPE_BOOL:
			errors.append("weapon category %s: projectile must be a bool" % id)


static func _validate_item(errors: Array[String], id: String, item: Dictionary) -> void:
	if not ITEM_SLOT_TYPES.has(item.get("slot", "")):
		errors.append("%s: item has an unknown slot %s" % [id, item.get("slot", "<missing>")])
	if item.has("kind") and not ITEM_KINDS.has(item["kind"]):
		errors.append("%s: unknown item kind %s" % [id, item["kind"]])
	if not RARITY_IDS.has(item.get("rarity", "")):
		errors.append("%s: item has an unknown rarity %s" % [id, item.get("rarity", "<missing>")])
	## DESIGN.md's "Equipment has a required level at every multiple of 5
	## from 1 to 100, with exceptions allowed for special items" -- items
	## opt out with "level_exception": true rather than this just being
	## silently unenforced for everything.
	if not item.get("level_exception", false):
		var lvl := int(item.get("level", -1))
		if lvl < 1 or lvl > 100 or (lvl != 1 and lvl % 5 != 0):
			errors.append("%s: item level %d must be 1 or a multiple of 5 up to 100 (or set level_exception)" % [id, lvl])
	for stat in item.get("bonuses", {}):
		if not DUMP_STAT_KEYS.has(stat):
			errors.append("%s: item bonus has an unknown stat %s" % [id, stat])
	if item.has("weapon_category"):
		var cat_id: String = item["weapon_category"]
		if not item.get("slot", "") in ["main_hand", "off_hand"]:
			errors.append("%s: weapon_category only makes sense on main_hand/off_hand items" % id)
		if not weapon_categories.has(cat_id):
			errors.append("%s: references unknown weapon_category %s" % [id, cat_id])
		elif int(weapon_categories[cat_id]["hands"]) == 2 and item.get("slot", "") != "main_hand":
			errors.append("%s: a two-handed weapon_category (%s) must be a main_hand item -- DESIGN.md's Restrictions" % [id, cat_id])


## DESIGN.md's "Only six core armor slots count toward a set... Rings
## have their own, separate two-piece set track... Sets are a rare
## feature of Epic/Legendary items, not every item."
static func _validate_set(errors: Array[String], id: String, s: Dictionary) -> void:
	var slot_type: String = s.get("slot_type", "")
	if slot_type == "armor":
		var slot_items: Dictionary = s.get("items", {})
		if slot_items.size() < 2 or slot_items.size() > ARMOR_SET_SLOTS.size():
			errors.append("set %s: an armor set needs 2-%d pieces, got %d" % [id, ARMOR_SET_SLOTS.size(), slot_items.size()])
		for slot in slot_items:
			if not ARMOR_SET_SLOTS.has(slot):
				errors.append("set %s: %s isn't one of the six core armor slots a set can use" % [id, slot])
				continue
			_validate_set_member(errors, id, slot_items[slot], slot)
	elif slot_type == "ring":
		var ring_items: Array = s.get("items", [])
		if ring_items.size() != 2:
			errors.append("set %s: a ring set needs exactly 2 items (its own two-piece track), got %d" % [id, ring_items.size()])
		for item_id in ring_items:
			_validate_set_member(errors, id, item_id, "ring")
	else:
		errors.append("set %s: slot_type must be \"armor\" or \"ring\", got %s" % [id, slot_type])


static func _validate_set_member(errors: Array[String], set_id: String, item_id: String, expected_slot: String) -> void:
	if not items.has(item_id):
		errors.append("set %s: references unknown item %s" % [set_id, item_id])
		return
	var item: Dictionary = items[item_id]
	if String(item.get("slot", "")) != expected_slot:
		errors.append("set %s: %s's own slot doesn't match where the set places it" % [set_id, item_id])
	if rarity_index(item.get("rarity", "")) < rarity_index("epic"):
		errors.append("set %s: %s must be Epic or Legendary to belong to a set" % [set_id, item_id])


static func _validate_status_effect(errors: Array[String], id: String, s: Dictionary) -> void:
	if not STATUS_CATEGORIES.has(s.get("category", "")):
		errors.append("status effect %s: unknown category %s" % [id, s.get("category", "<missing>")])
	if s.get("category", "") == "dot" and not STATUS_DAMAGE_TYPES.has(s.get("damage_type", "")):
		errors.append("status effect %s: dot needs a known damage_type" % id)
	if s.get("category", "") != "cleanse" and not STATUS_STACKING.has(s.get("stacking", "")):
		errors.append("status effect %s: unknown stacking mode %s" % [id, s.get("stacking", "<missing>")])
	if s.has("control") and not STATUS_CONTROLS.has(s["control"]):
		errors.append("status effect %s: unknown control verb %s" % [id, s["control"]])
	if s.has("stat") and not STATUS_STAT_KEYS.has(s["stat"]):
		errors.append("status effect %s: unknown stat %s" % [id, s["stat"]])
	if s.has("sign") and not [1, -1].has(int(s["sign"])):
		errors.append("status effect %s: sign must be 1 or -1" % id)
	if s.get("stacking", "") == "intensity" and float(s.get("stack_cap", -1.0)) <= 0.0:
		errors.append("status effect %s: intensity stacking needs a positive stack_cap" % id)


## DESIGN.md's Skins & Visual Identity: every skin has a real id/gender/
## name, and each gender has exactly one "default": true skin (so there's
## always something unlocked/rendered -- see default_skin_id()).
static func _validate_skins(errors: Array[String]) -> void:
	var default_count: Dictionary = {}
	for id in skins:
		var s: Dictionary = skins[id]
		if String(s.get("id", "")) != id:
			errors.append("skins: %s's own id field doesn't match its key" % id)
		if not SKIN_GENDERS.has(s.get("gender", "")):
			errors.append("skins: %s has an unknown gender %s" % [id, s.get("gender", "<missing>")])
		if String(s.get("name", "")) == "":
			errors.append("skins: %s has no name" % id)
		if bool(s.get("default", false)):
			var gender: String = String(s.get("gender", ""))
			default_count[gender] = int(default_count.get(gender, 0)) + 1
	for gender in SKIN_GENDERS:
		if int(default_count.get(gender, 0)) != 1:
			errors.append("skins: %s needs exactly one default skin, found %d" % [gender, int(default_count.get(gender, 0))])


static func _validate_loot(errors: Array[String], id: String, monster: Dictionary) -> void:
	for entry in monster.get("loot", []):
		if not is_stack_id(String(entry.get("item_id", ""))):
			errors.append("%s: loot references unknown item or material %s" % [id, entry.get("item_id", "<missing>")])
		var chance: float = float(entry.get("chance", -1))
		if chance < 0.0 or chance > 1.0:
			errors.append("%s: loot chance for %s must be between 0 and 1" % [id, entry.get("item_id", "?")])


static func _validate_class(errors: Array[String], id: String, c: Dictionary) -> void:
	_validate_combatant_kit(errors, id, c)
	if not c.has("trees"):
		errors.append("%s: missing trees" % id)
		return
	var trees: Dictionary = c["trees"]
	if not trees.has("base"):
		errors.append("%s: missing base tree" % id)
		return
	_validate_tree(errors, "%s/base" % id, trees["base"], tree_points("base"))
	var paths: Array = trees.get("paths", [])
	if paths.size() != 3:
		errors.append("%s: needs exactly 3 paths (archetypes), found %d -- DESIGN.md's Classes & Progression table" % [id, paths.size()])
	for p in paths:
		var p_label := "%s/%s" % [id, p.get("id", "?")]
		for tier in ["archetype", "specialization", "mastery"]:
			if not p.has(tier):
				errors.append("%s: missing %s tree" % [p_label, tier])
				continue
			_validate_tree(errors, "%s/%s" % [p_label, tier], p[tier], tree_points(tier))
		if not p.has("name") or not p.has("specialization_name") or not p.has("mastery_name"):
			errors.append("%s: missing name/specialization_name/mastery_name" % p_label)
		if p.has("archetype") and p.has("specialization") and p.has("mastery"):
			var total: int = tree_points("base") + p["archetype"]["points"] + p["specialization"]["points"] + p["mastery"]["points"]
			if total != level_cap():
				errors.append("%s: base+archetype+specialization+mastery points (%d) must equal the level cap (%d)" % [p_label, total, level_cap()])


## A tree is a flat list of nodes gated by `threshold` (points already spent
## elsewhere in this same tree before this node can receive its first
## point). Exactly one node must be the entry point (threshold 0,
## max_rank 1, is_entry true) -- see DESIGN.md: the first point spent in a
## tree is what unlocks it, and always grants something concrete.
static func _validate_tree(errors: Array[String], label: String, tree: Dictionary, expected_points: int) -> void:
	if tree.get("points", -1) != expected_points:
		errors.append("%s: declares %s points, expected %d" % [label, tree.get("points", "<missing>"), expected_points])
	var nodes: Array = tree.get("nodes", [])
	if nodes.is_empty():
		errors.append("%s: has no nodes" % label)
		return
	var entry_count := 0
	var point_sum := 0
	for n in nodes:
		var n_label := "%s/%s" % [label, n.get("id", "?")]
		var is_entry: bool = n.get("is_entry", false)
		if is_entry:
			entry_count += 1
			if n.get("threshold", -1) != 0 or int(n.get("max_rank", 0)) != 1:
				errors.append("%s: the entry node must have threshold 0 and max_rank 1" % n_label)
		if int(n.get("max_rank", 0)) <= 0:
			errors.append("%s: max_rank must be positive" % n_label)
		point_sum += int(n.get("max_rank", 0))
		if n.has("grants_skill"):
			_validate_skill(errors, n_label, n["grants_skill"])
		elif n.has("effect"):
			var eff: Dictionary = n["effect"]
			if not DUMP_STAT_KEYS.has(eff.get("stat", "")):
				errors.append("%s: effect has an unknown stat %s" % [n_label, eff.get("stat", "<missing>")])
		else:
			errors.append("%s: needs either grants_skill or effect" % n_label)
	if entry_count != 1:
		errors.append("%s: needs exactly one entry node, found %d" % [label, entry_count])
	if point_sum != expected_points:
		errors.append("%s: node max_ranks sum to %d, expected %d" % [label, point_sum, expected_points])


static func _validate_skill(errors: Array[String], label: String, skill: Dictionary) -> void:
	if not SKILL_KINDS.has(skill.get("kind", "")):
		errors.append("%s: skill has an unknown kind %s" % [label, skill.get("kind", "<missing>")])
	if float(skill.get("cooldown", -1)) < 0:
		errors.append("%s: skill cooldown can't be negative" % label)
	if int(skill.get("mp_cost", -1)) < 0:
		errors.append("%s: skill mp_cost can't be negative" % label)


## Shared checks for anything that fights: a class or a monster.
static func _validate_combatant_kit(errors: Array[String], id: String, c: Dictionary) -> void:
	for k in STAT_KEYS:
		if not c.get("base_stats", {}).has(k):
			errors.append("%s: missing base stat %s" % [id, k])
	if not c.has("basic_attack"):
		errors.append("%s: missing basic_attack" % id)
	else:
		_validate_skill(errors, "%s basic_attack" % id, c["basic_attack"])
		if int(c["basic_attack"].get("mp_cost", -1)) != 0:
			errors.append("%s: basic_attack must cost 0 MP (it's mashable)" % id)
	if c.has("tier") and not MONSTER_TIERS.has(c["tier"]):
		errors.append("%s: unknown tier %s" % [id, c["tier"]])
