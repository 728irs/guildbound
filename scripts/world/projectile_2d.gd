class_name Projectile2D
extends Area2D
## A visibly travelling hit -- the "projectile" alternative to
## CombatBody2D._perform_attack()'s usual instant hitbox, for whichever
## weapon categories opt in via weapons.json's "projectile" field (so far
## just Wand -- DESIGN.md's Skins & Visual Identity weapon grips
## addendum). Flies straight in `facing` from wherever CombatBody2D.
## _fire_projectile() launches it, resolves exactly like a landed hitbox
## hit the instant it actually touches a valid target (an ally for a
## heal-kind skill, a foe otherwise) through the same CombatMath/
## CombatBody2D.receive_hit() entry points the instant hitbox uses, then
## frees itself -- single target, no pierce/AoE. Also frees itself once
## it's travelled the skill's own range, so it can never outlive the
## attack it represents even if it hits nothing.
##
## Placeholder visuals only (_draw(), same spirit as CombatBody2D's own
## flat-rect body) -- no projectile art exists yet.

const SPEED := 520.0
const RADIUS := 6.0

var skill: Dictionary
var attacker: Combatant
var attacker_body: CombatBody2D
var team: String = "party"
var facing: int = 1

var _max_range: float
var _traveled := 0.0


func _ready() -> void:
	_max_range = maxf(20.0, float(skill.get("range", 48)))
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	shape.shape = circle
	add_child(shape)
	monitorable = false
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	var step := SPEED * delta
	position.x += step * facing
	_traveled += step
	if _traveled >= _max_range:
		queue_free()


func _on_body_entered(body: Node) -> void:
	if body == attacker_body or not (body is CombatBody2D):
		return
	var target := body as CombatBody2D
	if not target.combatant.is_alive():
		return
	var kind: String = skill.get("kind", "melee")
	if kind == "heal":
		if target.team == team:
			var before_hp := target.combatant.current_hp
			CombatMath.resolve_heal(attacker, skill, target.combatant)
			target.queue_redraw()
			attacker_body.credit_heal_threat(target.combatant.current_hp - before_hp)
			queue_free()
		return
	if target.team != team:
		target.receive_hit(attacker, skill, attacker_body)
		queue_free()


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, Color(0.55, 0.8, 1.0))
