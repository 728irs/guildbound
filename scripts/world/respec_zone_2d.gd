class_name RespecZone2D
extends Area2D
## A placeholder "town": the only place TalentScreen allows a full class
## respec, per DESIGN.md's "respec only at select locations, like towns"
## (normal per-level talent-point spending is allowed anywhere; this only
## gates the respec button). No real town/settlement content exists yet --
## just a marked safe zone standing in for one. GameWorld hands this to
## TalentScreen.town_zones.

@export var size: Vector2 = Vector2(260, 200)


func _ready() -> void:
	var shape := RectangleShape2D.new()
	shape.size = size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)


func _draw() -> void:
	draw_rect(Rect2(-size / 2.0, size), Color(0.25, 0.55, 0.35, 0.3))
