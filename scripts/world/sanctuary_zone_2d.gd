class_name SanctuaryZone2D
extends Area2D
## DESIGN.md's Death, Saves, and Resurrection: "a sanctuary room with its
## own save point sits before boss fights." No boss fights exist yet, so
## this one is placed before Zone Two's regular fights instead, standing
## in for that content the same way RespecZone2D stands in for a real
## town. Tops off every living party member's HP/MP and autosaves whenever
## the controlled member steps inside -- DESIGN.md calls full restoration
## "proposed, not locked yet", so this is that proposal working, not a
## final number; it never revives a downed member (dying still means
## reload, per the rest of that section).

@export var size: Vector2 = Vector2(200, 200)

var party: PartyState


func _ready() -> void:
	var shape := RectangleShape2D.new()
	shape.size = size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	body_entered.connect(_on_body_entered)


func _draw() -> void:
	draw_rect(Rect2(-size / 2.0, size), Color(0.8, 0.75, 0.3, 0.3))


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player") or party == null:
		return
	for member in party.members:
		if member.is_alive():
			member.current_hp = member.max_hp()
			member.current_mp = member.max_mp()
	SaveSystem.save_party(party)
