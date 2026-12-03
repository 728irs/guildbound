class_name Platform
extends StaticBody2D
## A placeholder platform: a flat colored rect with a matching collision
## shape. Real tilemap-based levels come later; this is enough to prove
## movement/jumping/combat against solid ground.

@export var size: Vector2 = Vector2(200, 32)
@export var color: Color = Color(0.35, 0.3, 0.28)


func _ready() -> void:
	var shape := RectangleShape2D.new()
	shape.size = size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)


func _draw() -> void:
	draw_rect(Rect2(-size / 2.0, size), color)
