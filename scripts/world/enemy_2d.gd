class_name Enemy2D
extends CombatBody2D
## A simple real-time monster: picks a party member by threat (falling back
## to nearest, before any threat exists) within detection range and attacks
## once close enough -- DESIGN.md's Combat engagement and AI. Pursuit is
## leashed to its spawn point ("territory"); wandering too far while chasing
## abandons the chase, clears threat, and heals back to full on the walk
## home -- DESIGN.md's "return to their territory and restore health/reset
## threat on disengaging". No patrol/idle behavior otherwise, and no
## passive/aggressive/protective/territorial behavior-type distinction yet
## (DESIGN.md names four; which monsters use which is a content decision --
## see DESIGN.md's Needs reconciliation) -- every enemy here is unconditionally
## aggressive, same as before this phase.

const DETECTION_RANGE := 260.0
## How far from its own spawn point this enemy will chase before giving up
## and heading home -- DESIGN.md's "pursuit ranges/leashes". Larger than
## DETECTION_RANGE so a fight that started in range can still move around
## some before the leash cuts it off.
const LEASH_RANGE := 500.0
@export var monster_id: String = "goblin"

@onready var attack_hitbox: Area2D = $AttackHitbox

var _home_position: Vector2
var _current_target: CombatBody2D = null
var _threat: Dictionary = {}   # CombatBody2D -> float


func _ready() -> void:
	team = "enemy"
	body_color = Color(0.8, 0.25, 0.25)
	combatant = Combatant.from_monster(monster_id)
	add_to_group("enemy")
	_home_position = global_position


func _update_behavior(_delta: float) -> void:
	if global_position.distance_to(_home_position) > LEASH_RANGE:
		_disengage_and_return_home()
		return

	var target := _select_target()
	if target == null:
		velocity.x = 0
		return
	var to_target: float = target.global_position.x - global_position.x
	facing = signi(to_target) if to_target != 0 else facing

	var dist := absf(to_target)
	var skill := combatant.basic_attack()
	var atk_range: float = float(skill["range"])
	if dist <= atk_range:
		velocity.x = 0
		if combatant.can_use_skill(skill):
			_perform_attack(skill, attack_hitbox)
	elif dist <= DETECTION_RANGE:
		velocity.x = signi(to_target) * 70.0
	else:
		velocity.x = 0


## DESIGN.md's "restore health/reset threat on disengaging" -- walks back
## toward its own territory rather than teleporting, same spirit as the
## companion catch-up teleport only kicking in past a much larger distance.
func _disengage_and_return_home() -> void:
	_current_target = null
	_threat.clear()
	combatant.current_hp = combatant.max_hp()
	var dir: float = signf(_home_position.x - global_position.x)
	facing = signi(dir) if dir != 0 else facing
	velocity.x = dir * 70.0


## Threat-based targeting -- DESIGN.md's "proposed target-switch threshold
## is 15% more threat than the current target". Before anything has threat
## yet (combat hasn't started, or everyone's hits so far were avoided),
## falls back to nearest-in-range, same as this enemy's behavior before
## this phase. Taunt forcing targeting isn't built -- no skill grants Taunt
## yet, and doing so would need this Combatant-core type to recognize a
## specific attacker's *body*, which Combatant (pure data, no node/position
## concept) deliberately never does -- see DESIGN.md's Needs reconciliation.
func _select_target() -> CombatBody2D:
	var candidates: Array[CombatBody2D] = []
	for node in get_tree().get_nodes_in_group("party_member"):
		var body := node as CombatBody2D
		if body != null and body.combatant.is_alive():
			candidates.append(body)
	if candidates.is_empty():
		_current_target = null
		return null
	if _current_target != null and not candidates.has(_current_target):
		_current_target = null

	var best := _nearest(candidates)
	var best_threat := 0.0
	for c in candidates:
		var t: float = float(_threat.get(c, 0.0))
		if t > best_threat:
			best_threat = t
			best = c

	if _current_target == null:
		_current_target = best
	elif best != _current_target:
		var current_threat: float = float(_threat.get(_current_target, 0.0))
		if best_threat > current_threat * 1.15:
			_current_target = best
	return _current_target


func _nearest(candidates: Array[CombatBody2D]) -> CombatBody2D:
	var best: CombatBody2D = candidates[0]
	var best_dist := global_position.distance_to(best.global_position)
	for c in candidates:
		var d := global_position.distance_to(c.global_position)
		if d < best_dist:
			best_dist = d
			best = c
	return best


func add_threat(body: CombatBody2D, amount: float) -> void:
	if amount <= 0.0:
		return
	_threat[body] = float(_threat.get(body, 0.0)) + amount


## DESIGN.md's "effective healing generates 50% threat" -- called by
## whoever landed the heal (CombatBody2D._perform_attack()).
func add_heal_threat(caster_body: CombatBody2D, effective_heal: int) -> void:
	add_threat(caster_body, float(effective_heal) * 0.5)


## DESIGN.md's Experience and Leveling: "a single shared party XP pool
## with no splitting -- whenever XP is earned, both party members gain
## the full amount". The two members are always the same level (also
## per that section), so either one's level stands in for "party level"
## when looking up the monster-level-vs-party-level multiplier.
func _on_death() -> void:
	var owner_tree := get_tree()
	if owner_tree != null:
		var members := owner_tree.get_nodes_in_group("party_member")
		if not members.is_empty():
			var first_member := members[0] as CombatBody2D
			var party_level: int = first_member.combatant.level
			var multiplier := CombatMath.xp_level_multiplier(combatant.level, party_level)
			var amount := int(round(combatant.xp_yield * multiplier))
			for member in members:
				if member.has_method("award_xp"):
					member.award_xp(amount)
	## Phase 19: credits any active "kill this monster_id" quest -- see
	## PartyState.quests/QuestState.record_kill(). Same ambient-pointer
	## pattern as PartyState.on_engagement_trigger()/on_hit_taken() above:
	## null in any context that never starts a real game (tests).
	if active_party_state != null:
		active_party_state.quests.record_kill(monster_id)
	_drop_loot()
	queue_free()


func _drop_loot() -> void:
	for item_id in GameDB.roll_loot(monster_id):
		var pickup := ItemPickup2D.new()
		pickup.item_id = item_id
		pickup.global_position = global_position
		get_parent().add_child(pickup)
