class_name CombatEngine
extends RefCounted
## Real-time, simultaneous auto-battle between two Formations. Every living
## combatant accumulates its own attack timer and acts independently -- there's
## no shared turn order. step(dt) advances the whole fight by dt seconds.
##
## On each action the actor's gambit list is walked top-to-bottom; the first
## rule whose condition matches AND has a valid target fires. If nothing in
## the list has a valid target, the unit does nothing that tick (e.g. a
## Cleric with only a Revival gambit and no dead ally just waits).

const MANA_REGEN_PER_SECOND := 5.0

var party: Formation
var enemies: Formation
var rng: RandomNumberGenerator
var log: Array[String] = []
var time_elapsed: float = 0.0


func _init(p_party: Formation, p_enemies: Formation, p_rng: RandomNumberGenerator = null) -> void:
	party = p_party
	enemies = p_enemies
	rng = p_rng if p_rng else RandomNumberGenerator.new()


func is_over() -> bool:
	return party.is_wiped() or enemies.is_wiped()


## Advances the fight by dt seconds. A unit can act more than once if dt spans
## multiple of its intervals (matters for long offline-catch-up steps).
func step(dt: float) -> void:
	if is_over():
		return
	time_elapsed += dt
	for side in [party, enemies]:
		for actor in side.living_all():
			if not actor.is_alive():
				continue
			actor.regen_resource(MANA_REGEN_PER_SECOND * dt)
			actor.timer += dt
			var interval: float = actor.attack_interval()
			var guard := 0
			while actor.timer >= interval and actor.is_alive() and guard < 1000:
				actor.timer -= interval
				_act(actor, side)
				if is_over():
					return
				guard += 1


func _act(actor: Combatant, own_side: Formation) -> void:
	var enemy_side: Formation = enemies if own_side == party else party
	for gambit in actor.gambits:
		if not gambit.matches(actor, own_side, enemy_side):
			continue
		var skill: Dictionary = actor.skills.get(gambit.skill_id, {})
		if skill.is_empty():
			continue
		var target_rule: String = gambit.target_rule_override if gambit.target_rule_override != "" else skill.get("target_rule", "first")
		var target := _resolve_target(actor, skill, target_rule, own_side, enemy_side)
		if target == null:
			continue
		_use_skill(actor, skill, target, own_side, enemy_side)
		return
	# No gambit matched with a valid target this tick -- the unit waits.


func _target_pool(actor: Combatant, skill: Dictionary, own_side: Formation, enemy_side: Formation) -> Array:
	var pool: String = skill.get("pool", "enemy")
	if pool == "self":
		return [actor]
	if pool == "ally":
		if skill.get("effect", "") == "revive":
			return own_side.all_members().filter(func(m): return not m.is_alive())
		return own_side.living_all()
	# pool == "enemy"
	if skill.get("kind", "") == "melee":
		var front := enemy_side.living_front()
		if not front.is_empty():
			return front
		return enemy_side.living_back() + enemy_side.living_summons()
	return enemy_side.living_all()


func _resolve_target(actor: Combatant, skill: Dictionary, target_rule: String, own_side: Formation, enemy_side: Formation) -> Combatant:
	if skill.get("pool", "enemy") == "enemy" and actor.taunted_by != null and actor.taunted_by.is_alive():
		return actor.taunted_by
	var pool := _target_pool(actor, skill, own_side, enemy_side)
	if pool.is_empty():
		return null
	match target_rule:
		"self":
			return actor
		"lowest_hp":
			return pool.reduce(func(a, b): return a if a.current_hp < b.current_hp else b)
		"highest_hp":
			return pool.reduce(func(a, b): return a if a.current_hp > b.current_hp else b)
		"random":
			return pool[rng.randi_range(0, pool.size() - 1)]
		_:
			return pool[0]   # "first" -- formation order


func _use_skill(actor: Combatant, skill: Dictionary, target: Combatant, own_side: Formation, enemy_side: Formation) -> void:
	var cost: int = skill.get("cost", 0)
	var cost_resource: String = skill.get("cost_resource", "")
	if cost > 0 and cost_resource != "" and cost_resource != "ammo":
		if not actor.spend_resource(cost):
			return
	var kind: String = skill.get("kind", "melee")
	var power: float = skill.get("power", 0.0)
	var effect: String = skill.get("effect", "")

	match kind:
		"melee", "ranged":
			var dmg := _physical_damage(actor, target, power)
			if effect == "low_hp_bonus_damage":
				var hp_frac := float(actor.current_hp) / float(actor.max_hp())
				dmg = int(round(dmg * (1.0 + (1.0 - hp_frac))))
			_deal_damage(target, dmg, enemy_side)
			if effect == "heal_random_ally_on_hit":
				var allies := own_side.living_all()
				if not allies.is_empty():
					allies[rng.randi_range(0, allies.size() - 1)].heal(5 + actor.level / 2)
			log.append("%s hits %s for %d" % [actor.display_name, target.display_name, dmg])
		"magic":
			var dmg := _magic_damage(actor, target, power)
			_deal_damage(target, dmg, enemy_side)
			log.append("%s casts on %s for %d" % [actor.display_name, target.display_name, dmg])
		"heal":
			if effect == "revive":
				target.revive()
				log.append("%s revives %s" % [actor.display_name, target.display_name])
			else:
				var amount := int(round(power * actor.stat("mag")))
				target.heal(amount)
				log.append("%s heals %s for %d" % [actor.display_name, target.display_name, amount])
		"support":
			match effect:
				"taunt_target":
					target.taunted_by = actor
					log.append("%s taunts %s" % [actor.display_name, target.display_name])
				"shield_ally":
					target.shield += int(round(50 + actor.stat("mag") * 2))
					log.append("%s shields %s" % [actor.display_name, target.display_name])
				"summon_turret":
					_summon_pet(actor, own_side)

	if effect != "taunt_target" and actor.taunted_by != null:
		actor.taunted_by = null


func _physical_damage(actor: Combatant, target: Combatant, power: float) -> int:
	var raw := power * actor.stat("atk")
	var mitigated := raw - target.stat("def") * 0.5
	return maxi(1, int(round(mitigated)))


func _magic_damage(actor: Combatant, target: Combatant, power: float) -> int:
	var raw := power * actor.stat("mag")
	var mitigated := raw - target.stat("mdf") * 0.5
	return maxi(1, int(round(mitigated)))


## Applies damage and the resource gains that come from TAKING it: the
## target's own Valor (Warrior) builds from being hit, and every Faith user
## (Cleric/Paladin) on the target's side builds Faith when any ally there
## takes damage -- matching DESIGN.md's per-class resource mechanics. Mana
## has no on-hit trigger; it regens passively instead (see step()).
func _deal_damage(target: Combatant, amount: int, target_side: Formation) -> void:
	target.take_damage(amount)
	if target.resource_name == "valor":
		target.gain_resource(15)
	for ally in target_side.living_all():
		if ally.resource_name == "faith":
			ally.gain_resource(10)


## Each summoning member can only ever have one living pet of their own out
## at a time (DESIGN.md's "one active summon per summoning member") -- this
## is a flat per-owner rule, not a shared formation-wide pool.
func _summon_pet(summoner: Combatant, own_side: Formation) -> void:
	var cap: int = GameDB.progression["party"]["summon_cap_per_member"]
	var owned := own_side.living_summons().filter(func(p): return p.owner == summoner)
	if owned.size() >= cap:
		return
	var turret := Combatant.monster("%s's Turret" % summoner.display_name, {"hp": 20, "atk": 6, "def": 2, "mag": 0, "mdf": 2, "spe": 10}, summoner.level)
	turret.gambits = [Gambit.always("attack")]
	turret.owner = summoner
	own_side.add_summon(turret)
	log.append("%s deploys a turret" % summoner.display_name)
