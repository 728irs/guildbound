class_name CombatEngine
extends RefCounted
## Classic turn-based combat: a round's initiative order is built by Speed,
## highest first, and each living combatant takes one full turn in that
## order before the next round is built. A "turn" is one or more actions
## resolved immediately via perform_action() -- since every combatant's kit
## guarantees a free 1-SP light skill (see GameDB validation), there's
## always something affordable while SP remains, so a turn naturally can't
## end with SP left unspent: the engine just keeps the same actor current
## until their SP hits exactly 0, then advances on its own.
##
## This engine doesn't care who's driving a turn: a UI calls perform_action()
## directly for the party (one click, one action), and take_ai_turn() drives
## a simple built-in AI for monsters (or a player ally in a test) by calling
## perform_action() in a loop internally. Everyone -- party and monsters
## alike -- plays by the same SP rules.

const DEFEND_SKILL_ID := "defend"
const DEFEND_SP_COST := 1

var party: Formation
var enemies: Formation
var round_number: int = 0
var current_actor: Combatant = null
var log: Array[String] = []

var _turn_order: Array = []   # this round's remaining actors, consumed front-to-back
var _rng: RandomNumberGenerator


func _init(p_party: Formation, p_enemies: Formation, rng: RandomNumberGenerator = null) -> void:
	party = p_party
	enemies = p_enemies
	_rng = rng if rng != null else RandomNumberGenerator.new()
	_start_new_round()


func is_over() -> bool:
	return party.is_wiped() or enemies.is_wiped()


func party_won() -> bool:
	return enemies.is_wiped() and not party.is_wiped()


func is_party_turn() -> bool:
	return current_actor != null and party.all_members().has(current_actor)


## Every target `skill` could legally hit from `actor`'s perspective.
## Melee/ranged respect the front-line-first rule (see
## Formation.reachable_targets); magic reaches anyone on the target side.
## Attacking a member with a living minion actually targets the minion --
## it takes the hit first, in front of its owner, regardless of attack
## kind (see Formation.living_minion_of).
func valid_targets(actor: Combatant, skill: Dictionary) -> Array:
	match skill["pool"]:
		"enemy":
			var foes := _opposing_formation_of(actor)
			var base: Array = foes.living_all() if skill["kind"] == "magic" else foes.reachable_targets()
			return base.map(func(m): return foes.living_minion_of(m) if foes.living_minion_of(m) != null else m)
		"ally":
			return _formation_of(actor).living_all()
		"self":
			return [actor]
	return []


## Resolves one action for the current actor right away: an attack/heal
## skill id (with its target) or DEFEND_SKILL_ID (no target needed). Once
## this leaves the actor at 0 SP, the turn automatically moves on to the
## next actor in initiative order -- callers don't drive that themselves.
func perform_action(skill_id: String, target: Variant = null) -> String:
	assert(current_actor != null, "perform_action called with no current actor (battle may already be over)")
	var actor := current_actor
	if skill_id == DEFEND_SKILL_ID:
		assert(actor.current_sp >= DEFEND_SP_COST, "not enough SP left to Defend")
	else:
		assert(actor.skills.has(skill_id), "%s has no skill %s" % [actor.display_name, skill_id])
		assert(actor.can_afford(actor.skills[skill_id]), "%s can't afford %s right now" % [actor.display_name, skill_id])

	var line := _resolve_action(actor, skill_id, target)
	log.append(line)

	if is_over():
		current_actor = null
	elif actor.current_sp == 0:
		_advance_to_next_actor()
	return line


## Resolves the current actor's whole turn via the built-in AI: repeatedly
## picks the heaviest skill it can still afford (SP and mana both) until
## its SP budget hits 0, which the guaranteed free light skill always makes
## reachable. Never picks Defend -- that's a player tool for now.
func take_ai_turn() -> Array[String]:
	assert(current_actor != null, "take_ai_turn called with no current actor (battle may already be over)")
	var actor := current_actor
	var turn_log: Array[String] = []
	while current_actor == actor and actor.current_sp > 0:
		var choice := _pick_ai_action(actor)
		turn_log.append(perform_action(choice["skill_id"], choice.get("target")))
		if is_over():
			break
	return turn_log


func _start_new_round() -> void:
	round_number += 1
	_turn_order = party.living_all() + enemies.living_all()
	_turn_order.sort_custom(func(a, b): return a.stat("spe") > b.stat("spe"))
	_advance_to_next_actor()


func _advance_to_next_actor() -> void:
	while not _turn_order.is_empty():
		var next: Combatant = _turn_order.pop_front()
		if next.is_alive():
			current_actor = next
			next.start_turn()
			return
	current_actor = null
	if not is_over():
		_start_new_round()


func _formation_of(actor: Combatant) -> Formation:
	return party if party.all_members().has(actor) else enemies


func _opposing_formation_of(actor: Combatant) -> Formation:
	return enemies if party.all_members().has(actor) else party


func _resolve_action(actor: Combatant, skill_id: String, target: Variant) -> String:
	if skill_id == DEFEND_SKILL_ID:
		actor.current_sp -= DEFEND_SP_COST
		actor.gain_armor_point()
		return "%s braces for impact (%d armor point%s)" % [actor.display_name, actor.armor_points, "" if actor.armor_points == 1 else "s"]

	var skill: Dictionary = actor.skills[skill_id]
	actor.pay_for(skill)
	var t: Combatant = target
	match skill["kind"]:
		"heal":
			return _resolve_heal(actor, skill, t)
		"support":
			return _resolve_summon(actor, skill)
		_:
			return _resolve_damage(actor, skill, t)


func _resolve_damage(actor: Combatant, skill: Dictionary, target: Combatant) -> String:
	if target == null or not target.is_alive():
		return "%s's %s found no target" % [actor.display_name, skill["name"]]
	var is_magic: bool = skill["kind"] == "magic"
	var atk: int = actor.stat("mag" if is_magic else "atk")
	var mdf: int = target.stat("mdf" if is_magic else "def")
	var raw: float = atk * float(skill["power"])
	var mitigated: float = maxf(1.0, raw - mdf * 0.5)
	var dealt := target.take_damage(int(round(mitigated)))
	return "%s used %s on %s for %d damage" % [actor.display_name, skill["name"], target.display_name, dealt]


## The only "support" skill right now is a minion summon (e.g. Engineer's
## Deploy Turret) -- spends the action even if a minion's already up
## (see Formation.set_minion's docstring: no stacking/replacing exposed yet).
func _resolve_summon(actor: Combatant, skill: Dictionary) -> String:
	var formation := _formation_of(actor)
	if formation.living_minion_of(actor) != null:
		return "%s's %s already has an active minion" % [actor.display_name, skill["name"]]
	var minion := Combatant.from_minion_def(actor.minion_def)
	formation.set_minion(actor, minion)
	return "%s uses %s, summoning %s (%d HP)" % [actor.display_name, skill["name"], minion.display_name, minion.max_hp()]


func _resolve_heal(actor: Combatant, skill: Dictionary, target: Combatant) -> String:
	if target == null:
		return "%s's %s found no target" % [actor.display_name, skill["name"]]
	var amount := int(round(actor.stat("mag") * float(skill["power"])))
	target.heal(amount)
	return "%s used %s on %s, healing %d" % [actor.display_name, skill["name"], target.display_name, amount]


func _pick_ai_action(actor: Combatant) -> Dictionary:
	var options: Array = actor.affordable_skills()
	options.sort_custom(func(a, b): return int(a["sp_cost"]) > int(b["sp_cost"]))
	var skill: Dictionary = options[0]   # heaviest affordable; non-empty while SP > 0 given the guaranteed light skill
	return {"skill_id": skill["id"], "target": _pick_ai_target(actor, skill)}


func _pick_ai_target(actor: Combatant, skill: Dictionary) -> Variant:
	var candidates: Array = valid_targets(actor, skill)
	if candidates.is_empty():
		return null
	if skill["kind"] == "heal":
		candidates.sort_custom(func(a, b): return a.current_hp < b.current_hp)
		return candidates[0]
	return candidates[_rng.randi_range(0, candidates.size() - 1)]
