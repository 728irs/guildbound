class_name Tactic
extends RefCounted
## One rule in a party member's standing-orders list (FFXII-style): a condition,
## a skill to use when it matches, and an optional target-rule override.
## CombatEngine walks a unit's tactic list top-to-bottom and fires the first match.

enum Condition {
	ALWAYS,            # catch-all, always matches -- put this last
	SELF_HP_BELOW,     # value: 0..1, fraction of own max HP
	ALLY_HP_BELOW,     # value: 0..1, true if any living ally is below this fraction
	RESOURCE_AT_LEAST, # value: absolute amount of the owner's resource bar
	ENEMY_COUNT_AT_LEAST,
}

var condition: int = Condition.ALWAYS
var value: float = 0.0
var skill_id: String = ""
var target_rule_override: String = ""   # "" = use the skill's own default target_rule


static func always(skill_id: String, target_rule := "") -> Tactic:
	var t := Tactic.new()
	t.condition = Condition.ALWAYS
	t.skill_id = skill_id
	t.target_rule_override = target_rule
	return t


static func when_self_hp_below(fraction: float, skill_id: String, target_rule := "") -> Tactic:
	var t := Tactic.new()
	t.condition = Condition.SELF_HP_BELOW
	t.value = fraction
	t.skill_id = skill_id
	t.target_rule_override = target_rule
	return t


static func when_ally_hp_below(fraction: float, skill_id: String, target_rule := "") -> Tactic:
	var t := Tactic.new()
	t.condition = Condition.ALLY_HP_BELOW
	t.value = fraction
	t.skill_id = skill_id
	t.target_rule_override = target_rule
	return t


static func when_resource_at_least(amount: float, skill_id: String, target_rule := "") -> Tactic:
	var t := Tactic.new()
	t.condition = Condition.RESOURCE_AT_LEAST
	t.value = amount
	t.skill_id = skill_id
	t.target_rule_override = target_rule
	return t


static func when_enemy_count_at_least(count: float, skill_id: String, target_rule := "") -> Tactic:
	var t := Tactic.new()
	t.condition = Condition.ENEMY_COUNT_AT_LEAST
	t.value = count
	t.skill_id = skill_id
	t.target_rule_override = target_rule
	return t


func matches(actor: Combatant, own_side: Formation, enemy_side: Formation) -> bool:
	match condition:
		Condition.ALWAYS:
			return true
		Condition.SELF_HP_BELOW:
			return float(actor.current_hp) / float(actor.max_hp()) < value
		Condition.ALLY_HP_BELOW:
			for ally in own_side.living_all():
				if float(ally.current_hp) / float(ally.max_hp()) < value:
					return true
			return false
		Condition.RESOURCE_AT_LEAST:
			return actor.resource_current >= value
		Condition.ENEMY_COUNT_AT_LEAST:
			return enemy_side.living_all().size() >= value
	return false
