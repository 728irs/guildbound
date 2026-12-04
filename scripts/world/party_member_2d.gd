class_name PartyMember2D
extends CombatBody2D
## A member of the player's party. Exactly one party member at a time has
## `controlled` set; that one reads player input (movement/jump/basic
## attack/the four skill slots). Every other one runs the same autonomous
## AI: teleport-to-catch-up if too far behind, fight the nearest enemy in
## range, otherwise follow on foot inside the leash distance -- see
## DESIGN.md's Companions section. Which member is controlled is freely
## swappable outside combat (GameWorld owns the swap action and the "locked
## once a fight starts" rule) -- see DESIGN.md's "swap freely outside
## combat". Replaces the old separate Player2D/Companion2D scripts, since
## swapping needs one body able to be either.

const DETECTION_RANGE := 220.0
const CATCH_UP_SPEED := 240.0
const SPEED := 220.0
const JUMP_VELOCITY := -420.0
const SKILL_ACTIONS := ["skill_1", "skill_2", "skill_3", "skill_4"]

var controlled: bool = false

@onready var attack_hitbox: Area2D = $AttackHitbox


func _ready() -> void:
	team = "party"
	add_to_group("party_member")
	if combatant == null:
		combatant = Combatant.from_class("warrior", 1)
	_apply_controlled_state()


## Switches which behavior/visuals this body uses. Safe to call on either
## the member gaining control or the one losing it.
func set_controlled(value: bool) -> void:
	controlled = value
	_apply_controlled_state()
	queue_redraw()


func _apply_controlled_state() -> void:
	body_color = Color(0.25, 0.45, 0.95) if controlled else Color(0.3, 0.85, 0.5)
	if controlled:
		add_to_group("player")
	else:
		remove_from_group("player")


func award_xp(amount: int) -> void:
	combatant.gain_xp(amount)


func _update_behavior(delta: float) -> void:
	if controlled:
		_update_controlled_behavior(delta)
	else:
		_update_ai_behavior(delta)


func _update_controlled_behavior(_delta: float) -> void:
	var dir := Input.get_axis("move_left", "move_right")
	velocity.x = dir * SPEED
	if dir != 0:
		facing = signi(dir)

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY

	if Input.is_action_pressed("attack"):
		var skill := combatant.basic_attack()
		if combatant.can_use_skill(skill):
			_perform_attack(skill, attack_hitbox)

	for i in SKILL_ACTIONS.size():
		if Input.is_action_just_pressed(SKILL_ACTIONS[i]):
			_try_cast_extra_skill(i)


func _try_cast_extra_skill(index: int) -> void:
	var extras: Array = combatant.learned_skills().values()
	extras.remove_at(0)
	if index >= extras.size():
		return
	var skill: Dictionary = extras[index]
	if combatant.can_use_skill(skill):
		_perform_attack(skill, attack_hitbox)


func _update_ai_behavior(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as CombatBody2D
	if player == null or player == self:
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


## Reduced AoE damage as a balancing fallback against imperfect AI
## positioning -- explicitly a crutch, see DESIGN.md. Only applies while
## this member isn't the one being piloted: the player's own directly-
## controlled hits should never need it, and only one member is ever
## controlled at a time anyway.
func receive_hit(attacker: Combatant, skill: Dictionary, attacker_body: CombatBody2D = null) -> void:
	if not controlled and skill.get("is_aoe", false):
		var softened: Dictionary = skill.duplicate()
		softened["power"] = float(skill.get("power", 1.0)) * 0.5
		CombatMath.resolve_damage(attacker, softened, combatant)
	else:
		CombatMath.resolve_damage(attacker, skill, combatant)
	_apply_pending_knockback(attacker_body)
	queue_redraw()
	if not combatant.is_alive():
		_on_death()


func _on_death() -> void:
	combatant.current_hp = combatant.max_hp()
	if controlled:
		var respawn := get_tree().get_first_node_in_group("respawn_point")
		global_position = respawn.global_position if respawn else global_position
	# An AI-controlled member just revives in place rather than disappearing
	# or respawning elsewhere -- losing a permanent cast member mid-explore
	# has no designed consequence yet.
