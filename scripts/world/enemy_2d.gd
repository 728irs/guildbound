class_name Enemy2D
extends CombatBody2D
## A simple real-time monster: walks toward the nearest living party member
## within detection range and attacks once close enough. No patrol/idle
## behavior yet -- just enough to prove hitting and being hit works.

const DETECTION_RANGE := 260.0
@export var monster_id: String = "goblin"

@onready var attack_hitbox: Area2D = $AttackHitbox


func _ready() -> void:
	team = "enemy"
	body_color = Color(0.8, 0.25, 0.25)
	combatant = Combatant.from_monster(monster_id)
	add_to_group("enemy")


func _update_behavior(_delta: float) -> void:
	var target := _nearest_party_member()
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


func _nearest_party_member() -> CombatBody2D:
	var best: CombatBody2D = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("party_member"):
		var body := node as CombatBody2D
		if body == null or not body.combatant.is_alive():
			continue
		var d: float = global_position.distance_to(body.global_position)
		if d < best_dist:
			best_dist = d
			best = body
	return best


func _on_death() -> void:
	var owner_tree := get_tree()
	if owner_tree != null:
		var player := owner_tree.get_first_node_in_group("player")
		if player != null and player.has_method("award_xp"):
			player.award_xp(combatant.xp_yield)
	_drop_loot()
	queue_free()


func _drop_loot() -> void:
	for item_id in GameDB.roll_loot(monster_id):
		var pickup := ItemPickup2D.new()
		pickup.item_id = item_id
		pickup.global_position = global_position
		get_parent().add_child(pickup)
