class_name PartyState
extends RefCounted
## The player's roster: exactly two permanent members, player-created
## character plus the one fixed story companion -- see DESIGN.md's Cast
## section. Fixed at two, period; no guest/temporary slots.

var members: Array[Combatant] = []

## A single shared party wallet, not per-character -- same "no splitting"
## spirit as the shared XP pool (see Combatant's Experience and Leveling
## notes). Nothing earns gold yet (DESIGN.md's gold income is still an
## open economy question); this exists for the switching fee to spend
## against. See spend_gold()/add_gold().
var gold: int = 0

## DESIGN.md's Crafting and capital services: each of the four crafters
## (GameDB.CRAFTER_IDS) progresses independently, shared across the
## whole party -- absent here means rank 1 (Apprentice). "Nine
## material-collection quests" take a crafter from rank 1 to the
## rank-10 cap, one quest per rank-up; no quest-content/material-
## tracking system exists yet to drive that automatically, so
## rank_up_crafter() is a direct mechanism call standing in for
## "completed one of this crafter's quests", same spirit as Combatant's
## cost-less enhance().
var crafter_ranks: Dictionary = {}

## Legendary recipes "are discovered separately and handed to the
## relevant crafter" -- i.e. not unlocked by rank alone like ordinary
## tiers. Shared across the party, same as crafter_ranks.
var known_legendary_recipes: Array[String] = []

## Phase 19: quest progress, same party-shared spirit as the above --
## see QuestState for the actual unlock/progress/turn-in logic. Kills are
## credited here by Enemy2D._on_death() via
## CombatBody2D.active_party_state, same ambient-pointer pattern as
## on_engagement_trigger()/on_hit_taken().
var quests: QuestState = QuestState.new()

## DESIGN.md's Combat engagement and AI: "both party members share one
## combat state". Not persisted (fresh "out of combat" on every load, same
## as cooldowns) -- see on_engagement_trigger()/on_hit_taken()/tick_combat_state().
var _in_combat: bool = false
var _time_since_hit_taken: float = 0.0
var _boss_locked: bool = false

## DESIGN.md's Death, Saves, and Resurrection: Battle Resurrection is "an
## encounter-use flag, not a timed cooldown... the boss combat-lock
## specifically prevents it refreshing mid-encounter" -- recharges the
## moment combat actually ends (see tick_combat_state()), same as every
## other combat-only state here, never persisted.
var _battle_resurrection_used: bool = false


## One of DESIGN.md's three ways "combat begins" (you attack, you take a
## hit, or an enemy actively targets you) that ISN'T already "you take a
## hit" (see on_hit_taken(), which covers that one and always re-arms the
## window). Only starts the window if it wasn't already running --
## deliberately a no-op once already in combat, so continuing to attack
## (or being targeted) without ever landing or taking a hit can't keep
## extending it on its own ("do not quietly swap this rule for a simpler
## N seconds since your last attack timer").
func on_engagement_trigger() -> void:
	if not _in_combat:
		_in_combat = true
		_time_since_hit_taken = 0.0


## DESIGN.md's "exits automatically 5 seconds after taking a hit" -- the
## only thing that both starts combat and keeps it going.
func on_hit_taken() -> void:
	_in_combat = true
	_time_since_hit_taken = 0.0


## Boss fights "lock the party in combat for the entire active encounter
## regardless of that 5-second timer" -- nothing calls this yet (no boss
## monsters/encounters exist), but the hook is here for whatever eventually
## starts/ends one. See DESIGN.md's Needs reconciliation.
func set_boss_locked(value: bool) -> void:
	_boss_locked = value
	if value:
		_in_combat = true


func add_gold(amount: int) -> void:
	gold += amount


## Deducts `amount` if the party can afford it; returns false (no change)
## otherwise, same pattern as Combatant.spend_mp().
func spend_gold(amount: int) -> bool:
	if gold < amount:
		return false
	gold -= amount
	return true


func crafter_rank(crafter_id: String) -> int:
	return int(crafter_ranks.get(crafter_id, 1))


## Stands in for completing one of that crafter's nine material-
## collection quests -- see crafter_ranks' doc comment. Returns false if
## already at the rank-10 cap.
func rank_up_crafter(crafter_id: String) -> bool:
	var current := crafter_rank(crafter_id)
	if current >= GameDB.CRAFTER_MAX_RANK:
		return false
	crafter_ranks[crafter_id] = current + 1
	return true


func knows_legendary_recipe(recipe_id: String) -> bool:
	return known_legendary_recipes.has(recipe_id)


## "Discovered separately and handed to the relevant crafter" -- false
## if `recipe_id` isn't actually a legendary recipe, or is already known.
func learn_legendary_recipe(recipe_id: String) -> bool:
	if not bool(GameDB.recipe_def(recipe_id).get("legendary", false)) or knows_legendary_recipe(recipe_id):
		return false
	known_legendary_recipes.append(recipe_id)
	return true


## Whether `recipe_id` could be crafted right now: the relevant crafter's
## rank covers the recipe's equipment level, and -- for a legendary
## recipe -- it's actually been discovered first.
func can_craft(recipe_id: String) -> bool:
	var recipe: Dictionary = GameDB.recipe_def(recipe_id)
	if bool(recipe.get("legendary", false)) and not knows_legendary_recipe(recipe_id):
		return false
	return crafter_rank(String(recipe["crafter_id"])) >= GameDB.crafter_rank_for_level(int(recipe["equipment_level"]))


## Crafts `recipe_id` straight onto `target` -- DESIGN.md's "crafting
## only ever produces gear for the two party members", and there's still
## no gear inventory (Phase 14) to hand the result to instead, so this
## just equips it, same discard-the-old-item behavior as any other
## equip(). No gold/material cost is charged: recipes have no cost data
## at all yet (see DESIGN.md's reconciliation notes).
func craft(recipe_id: String, target: Combatant) -> bool:
	if not can_craft(recipe_id):
		return false
	return target.equip(String(GameDB.recipe_def(recipe_id)["output_item_id"]))


func is_in_combat() -> bool:
	return _in_combat


## Call every frame/tick with however much time passed.
func tick_combat_state(delta: float) -> void:
	if not _in_combat or _boss_locked:
		return
	_time_since_hit_taken += delta
	if _time_since_hit_taken >= 5.0:
		_in_combat = false
		_battle_resurrection_used = false


# ------------------------------------------------- Death and resurrection

## DESIGN.md's Death, Saves, and Resurrection table -- three ways to
## revive a downed (0 HP) party member. `target`/`caster` are the
## downed/reviving Combatants; no item or skill in the game's data
## references any of these yet (which Cleric promotions unlock which
## option, and restoration amounts/mana costs/cast times, are explicitly
## TBD per DESIGN.md), so these exist for content to call once that's
## decided, same as the status-effect engine before any skill granted one.
## The class restriction ("Cleric"/"Cleric-exclusive") is itself locked by
## DESIGN.md, unlike which promotion -- so that much is checked here.

func can_use_battle_resurrection() -> bool:
	return not _battle_resurrection_used


## Any class, out of combat only, consumes the item (the caller's job).
func use_resurrection_item(target: Combatant) -> bool:
	if is_in_combat() or target.is_alive():
		return false
	target.revive()
	return true


## Cleric only, out of combat only, costs mana (no cooldown, no item).
func use_standard_resurrection_spell(caster: Combatant, target: Combatant, mp_cost: int) -> bool:
	if caster.class_id != "cleric" or is_in_combat() or target.is_alive():
		return false
	if not caster.spend_mp(mp_cost):
		return false
	target.revive()
	return true


## Cleric-exclusive, usable in combat (including boss fights), once per
## encounter -- gated on the charge, never on is_in_combat().
func use_battle_resurrection(caster: Combatant, target: Combatant) -> bool:
	if caster.class_id != "cleric" or target.is_alive() or not can_use_battle_resurrection():
		return false
	target.revive()
	_battle_resurrection_used = true
	return true


func to_save_dict() -> Dictionary:
	return {
		"members": members.map(func(c: Combatant): return c.to_save_dict()),
		"gold": gold,
		"crafter_ranks": crafter_ranks,
		"known_legendary_recipes": known_legendary_recipes,
		"quests": quests.to_save_dict(),
	}


static func from_save_dict(d: Dictionary) -> PartyState:
	var p := PartyState.new()
	for m in d.get("members", []):
		p.members.append(Combatant.from_save_dict(m))
	p.gold = int(d.get("gold", 0))
	p.crafter_ranks = d.get("crafter_ranks", {})
	p.known_legendary_recipes.assign(d.get("known_legendary_recipes", []))
	p.quests = QuestState.from_save_dict(d.get("quests", {}))
	return p
