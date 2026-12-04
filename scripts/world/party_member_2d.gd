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
## DESIGN.md's Companions: the five always-available commands. The detailed
## AI decision tree beyond these, and how deep an eventual tactic editor
## goes, are explicitly still TBD -- see DESIGN.md's Needs reconciliation
## for how each is interpreted here absent any target-selection UI.
const COMMANDS := ["engage", "assist", "defend", "recall", "hold_position"]
## DESIGN.md's "Defend (prioritize protecting the party)" keeps this member
## closer to the player than the normal leash while it's in that mode.
const DEFEND_LEASH_DISTANCE := 90.0

## Fires once, the instant this member goes down (0 HP) -- GameWorld
## listens for both halves of DESIGN.md's Death, Saves, and Resurrection:
## handing control to the survivor if this was the controlled member, and
## reloading the last checkpoint if that leaves nobody standing. Carries
## no state of its own -- is_alive() on this body's combatant is still the
## one source of truth for "is this member down".
signal died(member: PartyMember2D)

var controlled: bool = false
var command: String = "engage"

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


## DESIGN.md's companion commands -- how you issue them is still TBD (see
## DESIGN.md's Needs reconciliation); GameWorld currently binds each to an
## input action. Applied to every party member (not just whichever is
## currently AI-controlled) so whichever one becomes AI-controlled later,
## via a swap, uses the most recently issued command rather than whatever
## was last set on it specifically.
func set_command(cmd: String) -> void:
	if COMMANDS.has(cmd):
		command = cmd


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

	match command:
		"recall":
			_stick_close_to_player(player, dist_to_player, GameDB.companion_leash_distance())
			return
		"hold_position":
			_hold_position()
			return
		"defend":
			if _try_heal_player(player):
				return
			var enemy := _nearest_enemy()
			if enemy != null and dist_to_player <= DEFEND_LEASH_DISTANCE:
				_fight(enemy)
				return
			_stick_close_to_player(player, dist_to_player, DEFEND_LEASH_DISTANCE)
			return

	var enemy := _choose_enemy_for_command(player)
	if enemy != null:
		_fight(enemy)
		return
	_stick_close_to_player(player, dist_to_player, GameDB.companion_leash_distance())


func _stick_close_to_player(player: CombatBody2D, dist_to_player: float, leash: float) -> void:
	if dist_to_player > leash:
		var dir: float = signf(player.global_position.x - global_position.x)
		facing = signi(dir) if dir != 0 else facing
		velocity.x = dir * CATCH_UP_SPEED
	else:
		velocity.x = 0


## "Hold Position": doesn't chase anything, just auto-attacks whatever's
## already in range -- unlike the default "engage" (via _fight(), which
## also walks toward an out-of-range target).
func _hold_position() -> void:
	var enemy := _nearest_enemy()
	if enemy == null:
		velocity.x = 0
		return
	var atk_range: float = float(combatant.basic_attack()["range"])
	if global_position.distance_to(enemy.global_position) <= atk_range:
		_fight(enemy)
	else:
		velocity.x = 0


## "Engage" (attack a *selected* enemy) degrades to this member's own
## nearest-enemy default -- there's no target-selection UI yet to pick a
## specific one. "Assist" attacks whatever the controlled player would
## itself fight (their own nearest-enemy-in-range).
func _choose_enemy_for_command(player: CombatBody2D) -> CombatBody2D:
	if command == "assist" and player is PartyMember2D:
		return (player as PartyMember2D)._nearest_enemy()
	return _nearest_enemy()


## "Defend (prioritize protecting the party)": heals the player instead of
## fighting once they're hurt enough to be worth it, if this member has
## learned a heal-kind skill in range. Returns true (whether or not the
## cast actually goes through -- MP/cooldown) so the caller doesn't also
## try to fight this tick.
func _try_heal_player(player: CombatBody2D) -> bool:
	if float(player.combatant.current_hp) / float(maxi(1, player.combatant.max_hp())) >= 0.5:
		return false
	for skill in combatant.learned_skills().values():
		if skill.get("kind", "") == "heal" and combatant.can_use_skill(skill) and global_position.distance_to(player.global_position) <= float(skill.get("range", 48)):
			velocity.x = 0
			_perform_attack(skill, attack_hitbox)
			return true
	return false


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
	if active_party_state != null:
		active_party_state.on_hit_taken()
	queue_redraw()
	if not combatant.is_alive():
		_on_death()


## DESIGN.md's Death, Saves, and Resurrection: stays down (0 HP, inert --
## see CombatBody2D._physics_process()'s is_alive() gate) rather than the
## old placeholder's auto full-heal-and-respawn-in-place. GameWorld's
## `died` handler does the actual consequences (control handoff / reload
## on a full wipe); nothing here needs to know which. A fall into a
## DeathZone goes through this exact same path -- see DeathZone, which
## zeroes HP first so a fall is a real KO, not a free teleport-back.
func _on_death() -> void:
	velocity = Vector2.ZERO
	died.emit(self)
