extends Node2D
## The first playable slice of the real-time platformer: a small test
## level (two platforms with a gap/death zone between them), one
## directly-controlled player, one autonomous companion, and a couple of
## enemies to fight. Proves movement/jumping/real-time combat/companion
## AI/death-zone handling all work together for real, not just in data.
## Built entirely in code (scenes/game.tscn is just this script on a bare
## Node2D), same pattern this project has used throughout.

const GROUND_Y := 400.0


func _ready() -> void:
	GameDB.ensure_loaded()
	_build_level()
	var player: Player2D = _build_combat_body(Player2D, Vector2(-300, GROUND_Y - 100))
	var camera := Camera2D.new()
	camera.zoom = Vector2(1.3, 1.3)
	player.add_child(camera)

	_build_combat_body(Companion2D, Vector2(-350, GROUND_Y - 100))

	var goblin: Node2D = _build_combat_body(Enemy2D, Vector2(250, GROUND_Y - 200))
	goblin.monster_id = "goblin"
	var brute: Node2D = _build_combat_body(Enemy2D, Vector2(600, GROUND_Y - 200))
	brute.monster_id = "goblin_brute"

	var talent_screen := TalentScreen.new()
	talent_screen.combatant = player.combatant
	add_child(talent_screen)


## Two platforms with an actual gap between them (a 200px-wide, 400px-deep
## death zone) -- the player has to jump it, and falling in respawns them;
## companions just teleport to the player instead of dying.
func _build_level() -> void:
	_add_platform(Vector2(-300, GROUND_Y), Vector2(400, 32))     # spans -500..-100
	_add_platform(Vector2(400, GROUND_Y - 100), Vector2(600, 32)) # spans 100..700
	var zone := DeathZone.new()
	zone.size = Vector2(220, 400)
	zone.position = Vector2(0, GROUND_Y + 150)
	add_child(zone)

	var respawn := Marker2D.new()
	respawn.name = "RespawnPoint"
	respawn.position = Vector2(-300, GROUND_Y - 100)
	respawn.add_to_group("respawn_point")
	add_child(respawn)


func _add_platform(pos: Vector2, size: Vector2) -> void:
	var p := Platform.new()
	p.size = size
	p.position = pos
	add_child(p)


## Builds a CharacterBody2D with a body collision shape + a named
## "AttackHitbox" Area2D child, then attaches `script` -- @onready vars in
## the script resolve correctly since the children exist before it enters
## the tree.
func _build_combat_body(script: Script, pos: Vector2) -> Variant:
	var body := CharacterBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = CombatBody2D.BODY_SIZE
	var collision := CollisionShape2D.new()
	collision.shape = shape
	body.add_child(collision)

	var hitbox := Area2D.new()
	hitbox.name = "AttackHitbox"
	hitbox.monitoring = false
	var h_shape := RectangleShape2D.new()
	h_shape.size = Vector2(44, 40)
	var h_collision := CollisionShape2D.new()
	h_collision.shape = h_shape
	hitbox.add_child(h_collision)
	hitbox.position = Vector2(36, 0)
	body.add_child(hitbox)

	body.set_script(script)
	body.position = pos
	add_child(body)
	return body
