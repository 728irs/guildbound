class_name Player2D
extends CombatBody2D
## The directly-controlled party member. Movement + a mashable basic
## attack; real skills (from the talent trees) come once there's a UI to
## pick them, see DESIGN.md's Open Questions -- for this first slice only
## the basic attack is wired up to input.

const SPEED := 220.0
const JUMP_VELOCITY := -420.0

@onready var attack_hitbox: Area2D = $AttackHitbox


func _ready() -> void:
	team = "party"
	body_color = Color(0.25, 0.45, 0.95)
	if combatant == null:
		combatant = Combatant.from_class("warrior", 1)
	add_to_group("player")
	add_to_group("party_member")


## Full-share-flavored for now: just the directly-controlled character
## gains XP in this slice. Companions will need their own award once the
## roster/GameState layer for the fixed five exists -- see Open Questions.
func award_xp(amount: int) -> void:
	combatant.gain_xp(amount)


func _update_behavior(_delta: float) -> void:
	var dir := Input.get_axis("move_left", "move_right")
	velocity.x = dir * SPEED
	if dir != 0:
		facing = signi(dir)
		attack_hitbox.position.x = absf(attack_hitbox.position.x) * facing

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	if Input.is_action_pressed("attack"):
		var skill := combatant.basic_attack()
		if combatant.can_use_skill(skill):
			_perform_attack(skill, attack_hitbox)


func _on_death() -> void:
	# Placeholder: respawn in place at full HP rather than an actual game-
	# over flow, which isn't designed yet -- see DESIGN.md's Open Questions
	# on what falling/dying actually costs the player.
	combatant.current_hp = combatant.max_hp()
	global_position = get_tree().get_first_node_in_group("respawn_point").global_position if get_tree().get_first_node_in_group("respawn_point") else global_position
