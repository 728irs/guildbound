class_name ZoneTransition2D
extends Area2D
## A diegetic "walk off the edge of the map" transition -- DESIGN.md's "No
## portals" stance: zones connect at their edges, not through glowing
## pads. Only the directly-controlled party member triggers it; the
## others don't need their own check, since they're already far enough
## behind afterward to trip PartyMember2D's existing teleport-to-player
## catch-up logic on the very next physics frame.
##
## Momentarily turns off its own monitoring right after firing: landing
## next to an AI-controlled member that's just teleported near the player
## (its own catch-up logic, see PartyMember2D) can shove bodies around for
## a frame or two, and without this a transition placed too close to the
## opposite zone's own edge trigger could immediately fire again and
## bounce the player straight back.
const REENTRY_COOLDOWN := 1.0

## DESIGN.md's Death, Saves, and Resurrection: "autosave on every zone
## transition" -- GameWorld listens for this to actually do the saving,
## since it owns the PartyState this zone has no reference to.
signal crossed

@export var size: Vector2 = Vector2(40, 300)
@export var destination: Vector2 = Vector2.ZERO


func _ready() -> void:
	var shape := RectangleShape2D.new()
	shape.size = size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player"):
		return
	body.global_position = destination
	body.velocity = Vector2.ZERO
	monitoring = false
	crossed.emit()
	await get_tree().create_timer(REENTRY_COOLDOWN).timeout
	monitoring = true
