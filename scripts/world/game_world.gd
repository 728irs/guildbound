extends Node2D
## The first playable slice of the real-time platformer: two small test
## zones (each with a gap/death zone to jump), a party of PartyMember2D
## bodies (one directly controlled, the rest autonomous), and a handful of
## enemies to fight. Proves movement/jumping/real-time combat/companion
## AI/death-zone handling/zone-to-zone traversal/free character-swapping
## all work together for real, not just in data. Built entirely in code
## (scenes/game.tscn is just this script on a bare Node2D), same pattern
## this project has used throughout.
##
## Also owns persistence (quicksave/quickload, F5/F9) and the one guest
## party slot (toggle with G) -- see PartyState/SaveSystem.

const GROUND_Y := 400.0
const GUEST_CLASS_ID := "hunter"

## How close a living enemy has to be to the controlled member before a
## swap request is refused -- DESIGN.md's "swappable outside combat only,
## locked once a fight starts". Deliberately the same shape as
## PartyMember2D/Enemy2D's own detection ranges: being swappable exactly
## until something would actually notice/engage you reads as "out of
## combat" without needing a separate real combat-state flag.
const COMBAT_LOCK_RANGE := 260.0

## Where Zone Two's ground sits along the x axis, in the same world space
## as Zone One -- there's no scene change/loading screen, just a big gap
## between them that's only reachable via the edge transitions
## (DESIGN.md's "no portals, zones connect at their edges").
const ZONE_TWO_X := 1700.0

var _party: PartyState
var _guest_body: Node2D = null
var _party_bodies: Array[PartyMember2D] = []
var _camera: Camera2D
var _talent_screen: TalentScreen


func _ready() -> void:
	GameDB.ensure_loaded()
	_build_zone_one()
	_build_zone_two()

	_party = SaveSystem.load_party() if SaveSystem.has_save() else _default_party()
	var player: PartyMember2D = _build_combat_body(PartyMember2D, Vector2(-300, GROUND_Y - 100), _party.members[0], {"controlled": true})
	_camera = Camera2D.new()
	_camera.zoom = Vector2(1.3, 1.3)
	player.add_child(_camera)

	var companion: PartyMember2D = _build_combat_body(PartyMember2D, Vector2(-350, GROUND_Y - 100), _party.members[1])
	_party_bodies = [player, companion]

	_build_combat_body(Enemy2D, Vector2(250, GROUND_Y - 200), null, {"monster_id": "goblin"})
	_build_combat_body(Enemy2D, Vector2(600, GROUND_Y - 200), null, {"monster_id": "goblin_brute"})

	_build_combat_body(Enemy2D, Vector2(ZONE_TWO_X, GROUND_Y - 100), null, {"monster_id": "forest_wolf"})
	_build_combat_body(Enemy2D, Vector2(ZONE_TWO_X + 300, GROUND_Y - 100), null, {"monster_id": "forest_wolf"})

	_talent_screen = TalentScreen.new()
	_talent_screen.combatant = player.combatant
	add_child(_talent_screen)


func _default_party() -> PartyState:
	var p := PartyState.new()
	p.members.append(Combatant.from_class("warrior", 1))
	p.members.append(Combatant.from_class("cleric", 1))
	return p


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_guest"):
		_toggle_guest()
	elif event.is_action_pressed("swap_character"):
		_try_swap_character()
	elif event.is_action_pressed("quicksave"):
		SaveSystem.save_party(_party)
	elif event.is_action_pressed("quickload") and SaveSystem.has_save():
		get_tree().reload_current_scene()


## Adds or dismisses a single temporary guest party member -- additive,
## never part of `_party.members`, so it's never written by SaveSystem and
## never disrupts the real roster, and never a swap target (it's an
## NPC-only slot -- see DESIGN.md's guest-slot concept).
func _toggle_guest() -> void:
	if _guest_body != null and is_instance_valid(_guest_body):
		_party.clear_guests()
		_guest_body.queue_free()
		_guest_body = null
		return
	var guest := Combatant.from_class(GUEST_CLASS_ID, 1)
	_party.add_guest(guest)
	_guest_body = _build_combat_body(PartyMember2D, Vector2(-400, GROUND_Y - 100), guest)


## Cycles which party member is directly controlled, unless a living enemy
## is near enough to the currently controlled one to count as "in combat"
## -- DESIGN.md's "swappable outside combat only, locked once a fight
## starts". Moves the camera and the talent screen's subject along with
## control; TalentScreen.refresh() already rebuilds everything from
## whatever `combatant` it's pointed at, so just reassigning it is enough.
func _try_swap_character() -> void:
	if _party_bodies.size() < 2:
		return
	var current := _controlled_member()
	if current == null or _is_in_combat(current):
		return
	var idx := _party_bodies.find(current)
	var next: PartyMember2D = _party_bodies[(idx + 1) % _party_bodies.size()]

	current.set_controlled(false)
	next.set_controlled(true)

	_camera.get_parent().remove_child(_camera)
	next.add_child(_camera)
	_talent_screen.combatant = next.combatant


func _controlled_member() -> PartyMember2D:
	for member in _party_bodies:
		if member.controlled:
			return member
	return null


func _is_in_combat(member: PartyMember2D) -> bool:
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as CombatBody2D
		if enemy == null or not enemy.combatant.is_alive():
			continue
		if member.global_position.distance_to(enemy.global_position) <= COMBAT_LOCK_RANGE:
			return true
	return false


## Two platforms with an actual gap between them (a 200px-wide, 400px-deep
## death zone) -- the player has to jump it, and falling in respawns them;
## companions just teleport to the player instead of dying. The right
## edge of the raised platform is a ZoneTransition2D into Zone Two.
func _build_zone_one() -> void:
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

	_add_zone_transition(Vector2(690, GROUND_Y - 100), Vector2(20, 300), Vector2(ZONE_TWO_X - 200, GROUND_Y - 100))


## A single ground-level platform far off to the right of Zone One, with
## its own pair of enemies (see _ready()). Its left edge is a
## ZoneTransition2D back into Zone One -- there's nothing physically
## connecting the two, same as DESIGN.md's "no portals, zones connect at
## their edges" (walking off one map's edge just *is* arriving at the
## next one's).
func _build_zone_two() -> void:
	_add_platform(Vector2(ZONE_TWO_X, GROUND_Y), Vector2(700, 32)) # spans 1350..2050
	_add_zone_transition(Vector2(ZONE_TWO_X - 340, GROUND_Y - 100), Vector2(20, 300), Vector2(450, GROUND_Y - 200))


func _add_platform(pos: Vector2, size: Vector2) -> void:
	var p := Platform.new()
	p.size = size
	p.position = pos
	add_child(p)


func _add_zone_transition(pos: Vector2, size: Vector2, destination: Vector2) -> void:
	var t := ZoneTransition2D.new()
	t.size = size
	t.destination = destination
	t.position = pos
	add_child(t)


## Builds a CharacterBody2D with a body collision shape + a named
## "AttackHitbox" Area2D child, then attaches `script` -- @onready vars in
## the script resolve correctly since the children exist before it enters
## the tree. Pass `combatant` to reuse an existing one (loaded from a save,
## or a freshly made guest); otherwise the body makes its own default on
## _ready(). Pass `properties` (e.g. {"monster_id": "goblin_brute"}) for
## anything else the subclass's own _ready() needs to already see --
## add_child() below runs _ready() immediately, so setting a property on
## the returned node afterward (as callers used to do for monster_id) is
## too late to affect what _ready() built from it.
func _build_combat_body(script: Script, pos: Vector2, combatant: Combatant = null, properties: Dictionary = {}) -> Variant:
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
	for key in properties:
		body.set(key, properties[key])
	body.position = pos
	add_child(body)
	return body
