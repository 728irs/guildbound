class_name LootPet2D
extends Node2D
## A MapleStory-style pickup pet: hovers near whichever party member is
## currently controlled and auto-collects any dropped ItemPickup2D that
## drifts into its pickup radius, so you don't have to walk over loot
## yourself. Purely cosmetic/utility -- no combat, no build, not a party
## slot. Replaces the old guest-party-slot concept entirely -- see
## DESIGN.md's Follower section.

const FOLLOW_LERP := 6.0
const FOLLOW_OFFSET := Vector2(0, -56)
const PICKUP_RADIUS := 64.0


func _ready() -> void:
	var area := Area2D.new()
	var shape := CircleShape2D.new()
	shape.radius = PICKUP_RADIUS
	var collision := CollisionShape2D.new()
	collision.shape = shape
	area.add_child(collision)
	area.area_entered.connect(_on_area_entered)
	add_child(area)


func _process(delta: float) -> void:
	var owner_body := get_tree().get_first_node_in_group("player") as CombatBody2D
	if owner_body == null:
		return
	var target := owner_body.global_position + FOLLOW_OFFSET
	global_position = global_position.lerp(target, clampf(FOLLOW_LERP * delta, 0.0, 1.0))


func _on_area_entered(area: Area2D) -> void:
	var pickup := area as ItemPickup2D
	if pickup == null:
		return
	var owner_body := get_tree().get_first_node_in_group("player") as CombatBody2D
	if owner_body == null:
		return
	pickup.collect_for(owner_body)


func _draw() -> void:
	draw_circle(Vector2.ZERO, 10.0, Color(0.95, 0.65, 0.2))
