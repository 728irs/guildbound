class_name ItemPickup2D
extends Area2D
## A dropped item or material lying in the world -- `item_id` is really
## any GameDB.is_stack_id() id (an items.json item_id or a
## materials.json material_id; the field keeps its original name since
## renaming it isn't worth the churn for a one-word label). Any party
## member who walks into it, or the follower pet drifting over it on
## their behalf (LootPet2D), adds it to the party's shared bag
## (Phase 20's InventoryState) and it's gone -- equipping a dropped item
## is now a deliberate separate action (PartyState.equip_from_bag()), not
## automatic on pickup, now that there's somewhere for it to actually go.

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
	if body as CombatBody2D == null:
		return
	collect()


## Only consumes the pickup if the party's shared bag actually had room --
## same "legally left on the ground, not discarded for nothing" spirit as
## the old above-your-level case, generalized to "bag full" instead.
## `target` is no longer needed (the bag is party-shared, not per-
## character) but collect_for() is kept as an alias since nothing about
## which body walked into it changes the outcome.
func collect() -> void:
	if CombatBody2D.active_party_state != null and CombatBody2D.active_party_state.inventory.add_to_bag(item_id, 1):
		queue_free()


func collect_for(_target: CombatBody2D) -> void:
	collect()
