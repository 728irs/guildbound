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
	}


static func from_save_dict(d: Dictionary) -> PartyState:
	var p := PartyState.new()
	for m in d.get("members", []):
		p.members.append(Combatant.from_save_dict(m))
	p.gold = int(d.get("gold", 0))
	return p
