class_name CombatBody2D
extends CharacterBody2D
## Shared base for anything that fights in the 2D world: the player,
## companions, and enemies. Holds a Combatant (stats/cooldowns/talents),
## applies gravity, and handles taking/dealing hits via simple hitbox
## overlap -- no animation-driven hit windows yet, just a short timer after
## a skill is used. Placeholder visuals: a flat colored rect + a floating
## HP bar, drawn in _draw() rather than needing real sprites yet.

const GRAVITY := 1200.0
const BODY_SIZE := Vector2(28, 44)

var combatant: Combatant
var team: String = "party"      # "party" or "enemy" -- hits only land across teams
var body_color: Color = Color.WHITE
var facing: int = 1              # 1 = right, -1 = left


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += GRAVITY * delta
	combatant.tick_cooldowns(delta)
	_update_behavior(delta)
	move_and_slide()
	queue_redraw()


## Overridden by subclasses: input handling (player) or AI (companion/enemy).
func _update_behavior(_delta: float) -> void:
	pass


## Spends the skill's resources, opens `hitbox` briefly, and damages any
## living opposing-team CombatBody2D caught inside. Call from a subclass
## once it's decided an attack is both desired and legal
## (combatant.can_use_skill(skill)).
func _perform_attack(skill: Dictionary, hitbox: Area2D) -> void:
	combatant.spend_mp(int(skill["mp_cost"]))
	combatant.start_cooldown(skill["id"], float(skill["cooldown"]))
	hitbox.monitoring = true
	await get_tree().create_timer(0.08).timeout
	if not is_instance_valid(self):
		return
	for body in hitbox.get_overlapping_bodies():
		if body == self or not (body is CombatBody2D):
			continue
		var target := body as CombatBody2D
		if target.team == team or not target.combatant.is_alive():
			continue
		target.receive_hit(combatant, skill)
	hitbox.monitoring = false


func receive_hit(attacker: Combatant, skill: Dictionary) -> void:
	CombatMath.resolve_damage(attacker, skill, combatant)
	queue_redraw()
	if not combatant.is_alive():
		_on_death()


## Overridden by subclasses -- default just removes the body.
func _on_death() -> void:
	queue_free()


func _draw() -> void:
	var half := BODY_SIZE / 2.0
	draw_rect(Rect2(-half, BODY_SIZE), body_color)

	var hp_frac: float = float(combatant.current_hp) / float(maxi(1, combatant.max_hp()))
	var bar_pos := Vector2(-half.x, -half.y - 10)
	var bar_size := Vector2(BODY_SIZE.x, 5)
	draw_rect(Rect2(bar_pos, bar_size), Color(0.15, 0.15, 0.15))
	draw_rect(Rect2(bar_pos, Vector2(bar_size.x * hp_frac, bar_size.y)), Color(0.2, 0.9, 0.2))

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(-half.x, -half.y - 14), combatant.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
