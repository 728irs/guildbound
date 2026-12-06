class_name ItemPickup2D
extends Area2D
## A dropped piece of gear lying in the world. Any party member who walks
## into it, or the follower pet drifting over it on their behalf
## (LootPet2D), equips it immediately and it's gone -- no inventory/
## ground-item list yet, just enough to prove loot drops are reachable
## and usable. See README's gear-system caveats.

@export var item_id: String = ""


func _ready() -> void:
	var shape := RectangleShape2D.new()
	shape.size = Vector2(16, 16)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	body_entered.connect(_on_body_entered)


func _draw() -> void:
	draw_rect(Rect2(Vector2(-8, -8), Vector2(16, 16)), Color(0.95, 0.8, 0.2))


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("party_member"):
		return
	var fighter := body as CombatBody2D
	if fighter == null:
		return
	collect_for(fighter)


## Only consumes the pickup on a successful equip -- DESIGN.md's "required
## level at every multiple of 5" means a drop above the collector's level
## is legally left on the ground, not discarded for nothing.
func collect_for(target: CombatBody2D) -> void:
	if target.combatant.equip(item_id):
		queue_free()
