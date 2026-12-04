extends Node2D
## The first playable slice of the real-time platformer: a small test
## level (two platforms with a gap/death zone between them), one
## directly-controlled player, one autonomous companion, and a couple of
## enemies to fight. Proves movement/jumping/real-time combat/companion
## AI/death-zone handling all work together for real, not just in data.
## Built entirely in code (scenes/game.tscn is just this script on a bare
## Node2D), same pattern this project has used throughout.
##
## Also owns persistence (quicksave/quickload, F5/F9) and the one guest
## party slot (toggle with G) -- see PartyState/SaveSystem.

const GROUND_Y := 400.0
const GUEST_CLASS_ID := "hunter"

var _party: PartyState
var _guest_body: Node2D = null


func _ready() -> void:
	GameDB.ensure_loaded()
	_build_level()

	_party = SaveSystem.load_party() if SaveSystem.has_save() else _default_party()
	var player: Player2D = _build_combat_body(Player2D, Vector2(-300, GROUND_Y - 100), _party.members[0])
	var camera := Camera2D.new()
	camera.zoom = Vector2(1.3, 1.3)
	player.add_child(camera)

	_build_combat_body(Companion2D, Vector2(-350, GROUND_Y - 100), _party.members[1])

	var goblin: Node2D = _build_combat_body(Enemy2D, Vector2(250, GROUND_Y - 200))
	goblin.monster_id = "goblin"
	var brute: Node2D = _build_combat_body(Enemy2D, Vector2(600, GROUND_Y - 200))
	brute.monster_id = "goblin_brute"

	var talent_screen := TalentScreen.new()
	talent_screen.combatant = player.combatant
	add_child(talent_screen)


func _default_party() -> PartyState:
	var p := PartyState.new()
	p.members.append(Combatant.from_class("warrior", 1))
	p.members.append(Combatant.from_class("cleric", 1))
	return p


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_guest"):
		_toggle_guest()
	elif event.is_action_pressed("quicksave"):
		SaveSystem.save_party(_party)
	elif event.is_action_pressed("quickload") and SaveSystem.has_save():
		get_tree().reload_current_scene()


## Adds or dismisses a single temporary guest party member -- additive,
## never part of `_party.members`, so it's never written by SaveSystem and
## never disrupts the real roster. See DESIGN.md's guest-slot concept.
func _toggle_guest() -> void:
	if _guest_body != null and is_instance_valid(_guest_body):
		_party.clear_guests()
		_guest_body.queue_free()
		_guest_body = null
		return
	var guest := Combatant.from_class(GUEST_CLASS_ID, 1)
	_party.add_guest(guest)
	_guest_body = _build_combat_body(Companion2D, Vector2(-400, GROUND_Y - 100), guest)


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
## the tree. Pass `combatant` to reuse an existing one (loaded from a save,
## or a freshly made guest); otherwise the body makes its own default on
## _ready(), same as before.
func _build_combat_body(script: Script, pos: Vector2, combatant: Combatant = null) -> Variant:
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
	if combatant != null:
		body.combatant = combatant
	body.position = pos
	add_child(body)
	return body
