class_name DeathZone
extends Area2D
## A fall hazard: the controlled party member actually dies -- a guaranteed
## KO regardless of current HP, going through the same down/resurrect path
## as a combat death (DESIGN.md's Death, Saves, and Resurrection: "the
## player character can die to one -- falling isn't just an inconvenience").
## AI-controlled members are exempt -- they're just teleported to the
## player instead, per DESIGN.md's Companions section.

@export var size: Vector2 = Vector2(400, 60)


func _ready() -> void:
	var shape := RectangleShape2D.new()
	shape.size = size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	add_child(collision)
	body_entered.connect(_on_body_entered)


func _draw() -> void:
	draw_rect(Rect2(-size / 2.0, size), Color(0.5, 0.05, 0.05, 0.35))


func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		body.combatant.current_hp = 0
		body._on_death()
	elif body.is_in_group("party_member"):
		var player := get_tree().get_first_node_in_group("player")
		if player != null:
			# Offset slightly rather than landing exactly on the player --
			# two overlapping CharacterBody2Ds get violently shoved apart by
			# move_and_slide() otherwise (see PartyMember2D's own catch-up
			# teleport, which hit this first).
			body.global_position = player.global_position + Vector2(-20, 0)
			body.velocity = Vector2.ZERO
