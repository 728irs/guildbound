class_name Companion2D
extends CombatBody2D
## An autonomous party member: follows the player, fights whatever's
## nearby on its own, and teleports to catch up rather than needing real
## pathfinding -- see DESIGN.md's Companions section. This is the smart
## built-in default; there's no tactic editor yet (Open Questions).

const DETECTION_RANGE := 220.0
const CATCH_UP_SPEED := 240.0
@export var class_id: String = "cleric"

@onready var attack_hitbox: Area2D = $AttackHitbox


func _ready() -> void:
	team = "party"
	body_color = Color(0.3, 0.85, 0.5)
	if combatant == null:
		combatant = Combatant.from_class(class_id, 1)
	add_to_group("party_member")


func _update_behavior(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as CombatBody2D
	if player == null:
		velocity.x = 0
		return

	var dist_to_player := global_position.distance_to(player.global_position)
	if dist_to_player > GameDB.companion_teleport_distance():
		# Landing a few px off rather than exactly on the player avoids two
		# CharacterBody2Ds briefly occupying the identical point, which
		# move_and_slide() resolves as a hard, visible shove apart --
		# surfaced by zone transitions, which can leave the player right
		# next to a just-triggered edge transition for that shove to push
		# them straight back into.
		global_position = player.global_position + Vector2(-20, 0)
		velocity = Vector2.ZERO
		return

	var enemy := _nearest_enemy()
	if enemy != null:
		_fight(enemy)
		return

	if dist_to_player > GameDB.companion_leash_distance():
		var dir: float = signf(player.global_position.x - global_position.x)
		facing = signi(dir) if dir != 0 else facing
		velocity.x = dir * CATCH_UP_SPEED
	else:
		velocity.x = 0


func _fight(enemy: CombatBody2D) -> void:
	var to_enemy: float = enemy.global_position.x - global_position.x
	facing = signi(to_enemy) if to_enemy != 0 else facing

	var dist := absf(to_enemy)
	var skill := combatant.basic_attack()
	var atk_range: float = float(skill["range"])
	if dist <= atk_range:
		velocity.x = 0
		if combatant.can_use_skill(skill):
			_perform_attack(skill, attack_hitbox)
	else:
		velocity.x = signi(to_enemy) * CATCH_UP_SPEED


func _nearest_enemy() -> CombatBody2D:
	var best: CombatBody2D = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("enemy"):
		var body := node as CombatBody2D
		if body == null or not body.combatant.is_alive():
			continue
		var d: float = global_position.distance_to(body.global_position)
		if d < best_dist and d <= DETECTION_RANGE:
			best_dist = d
			best = body
	return best


## Reduced AoE damage as a balancing fallback against imperfect companion
## positioning -- explicitly a crutch, see DESIGN.md. Halves anything
## tagged as an AoE skill; single-target hits are unaffected.
func receive_hit(attacker: Combatant, skill: Dictionary) -> void:
	if skill.get("is_aoe", false):
		var softened: Dictionary = skill.duplicate()
		softened["power"] = float(skill.get("power", 1.0)) * 0.5
		CombatMath.resolve_damage(attacker, softened, combatant)
	else:
		CombatMath.resolve_damage(attacker, skill, combatant)
	queue_redraw()
	if not combatant.is_alive():
		_on_death()


func _on_death() -> void:
	# Companions shouldn't actually die from normal combat in this build --
	# revive in place rather than disappearing, since losing a permanent
	# cast member mid-explore has no designed consequence yet.
	combatant.current_hp = combatant.max_hp()
