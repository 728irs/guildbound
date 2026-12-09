extends Node2D
## The first playable slice of the real-time platformer: two small test
## zones (each with a gap/death zone to jump), the fixed two-person party
## (one directly controlled, the other autonomous -- DESIGN.md's Cast),
## a follower pet that auto-collects dropped gear, and a handful of
## enemies to fight. Proves movement/jumping/real-time combat/companion
## AI/death-zone handling/zone-to-zone traversal/free character-swapping
## all work together for real, not just in data. Built entirely in code
## (scenes/game.tscn is just this script on a bare Node2D), same pattern
## this project has used throughout.
##
## On a fresh game (no save yet), the world isn't built until
## CharacterSelectScreen confirms -- see _ready()/_start_game().
##
## Also owns persistence (quicksave/quickload, F5/F9).

const GROUND_Y := 400.0

## Where Zone Two's ground sits along the x axis, in the same world space
## as Zone One -- there's no scene change/loading screen, just a big gap
## between them that's only reachable via the edge transitions
## (DESIGN.md's "no portals, zones connect at their edges").
const ZONE_TWO_X := 1700.0

var _party: PartyState
var _party_bodies: Array[PartyMember2D] = []
var _town_zones: Array[Area2D] = []
var _camera: Camera2D
var _talent_screen: TalentScreen


func _ready() -> void:
	GameDB.ensure_loaded()
	if SaveSystem.has_save():
		_start_game(SaveSystem.load_party())
		return
	var select_screen := CharacterSelectScreen.new()
	select_screen.confirmed.connect(_on_character_created)
	add_child(select_screen)


func _on_character_created(player_combatant: Combatant) -> void:
	var p := PartyState.new()
	p.members.append(player_combatant)
	p.members.append(_default_companion())
	_start_game(p)


## Builds the two test zones, the fixed two-person party, the follower
## pet, and the enemies -- the actual "start playing" moment, reached
## either straight from a save or right after CharacterSelectScreen
## confirms.
func _start_game(party: PartyState) -> void:
	_party = party
	CombatBody2D.active_party_state = _party
	_build_zone_one()
	_build_zone_two()

	var player: PartyMember2D = _build_combat_body(PartyMember2D, Vector2(-300, GROUND_Y - 100), _party.members[0], {"controlled": true})
	_camera = Camera2D.new()
	_camera.zoom = Vector2(1.3, 1.3)
	player.add_child(_camera)

	var companion: PartyMember2D = _build_combat_body(PartyMember2D, Vector2(-350, GROUND_Y - 100), _party.members[1])
	_party_bodies = [player, companion]
	player.died.connect(_on_party_member_died)
	companion.died.connect(_on_party_member_died)

	add_child(LootPet2D.new())

	_build_combat_body(Enemy2D, Vector2(250, GROUND_Y - 200), null, {"monster_id": "goblin"})
	_build_combat_body(Enemy2D, Vector2(600, GROUND_Y - 200), null, {"monster_id": "goblin_brute"})

	_build_combat_body(Enemy2D, Vector2(ZONE_TWO_X, GROUND_Y - 100), null, {"monster_id": "forest_wolf"})
	_build_combat_body(Enemy2D, Vector2(ZONE_TWO_X + 300, GROUND_Y - 100), null, {"monster_id": "forest_wolf"})

	_talent_screen = TalentScreen.new()
	_talent_screen.combatant = player.combatant
	_talent_screen.body = player
	_talent_screen.town_zones = _town_zones
	_talent_screen.party = _party
	add_child(_talent_screen)

	## Guarantees has_save() is true from the very start of a session, so
	## a full-party wipe before ever crossing a zone transition or
	## sanctuary still has a checkpoint to reload rather than hitting an
	## undefined "no save yet" edge case -- see _reload_from_last_save().
	SaveSystem.save_party(_party)


## The one fixed story companion -- see DESIGN.md's Cast section. No
## character-creation step for them; a reasonable fixed default class
## standing in until their actual identity is written.
func _default_companion() -> Combatant:
	return Combatant.from_class("cleric", 1)


func _process(delta: float) -> void:
	_party.tick_combat_state(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("swap_character"):
		_try_swap_character()
	elif event.is_action_pressed("quicksave"):
		SaveSystem.save_party(_party)
	elif event.is_action_pressed("quickload") and SaveSystem.has_save():
		get_tree().reload_current_scene()
	elif event.is_action_pressed("companion_engage"):
		_set_companion_command("engage")
	elif event.is_action_pressed("companion_assist"):
		_set_companion_command("assist")
	elif event.is_action_pressed("companion_defend"):
		_set_companion_command("defend")
	elif event.is_action_pressed("companion_recall"):
		_set_companion_command("recall")
	elif event.is_action_pressed("companion_hold"):
		_set_companion_command("hold_position")


## DESIGN.md's companion commands -- how you issue them is still TBD, so
## this pass just binds each to its own input action (keys 6-0). See
## PartyMember2D.set_command().
func _set_companion_command(cmd: String) -> void:
	for member in _party_bodies:
		member.set_command(cmd)


## Cycles which party member is directly controlled, unless the shared
## DESIGN.md combat-engagement state (PartyState.is_in_combat()) is
## currently active -- "swappable outside combat only, locked once a fight
## starts". Moves the camera and the talent screen's subject along with
## control; TalentScreen.refresh() already rebuilds everything from
## whatever `combatant` it's pointed at, so just reassigning it is enough.
func _try_swap_character() -> void:
	if _party_bodies.size() < 2:
		return
	var current := _controlled_member()
	if current == null or _party.is_in_combat():
		return
	var idx := _party_bodies.find(current)
	var next: PartyMember2D = _party_bodies[(idx + 1) % _party_bodies.size()]
	if not next.combatant.is_alive():
		return
	current.set_controlled(false)
	_make_controlled(next)


func _controlled_member() -> PartyMember2D:
	for member in _party_bodies:
		if member.controlled:
			return member
	return null


## Moves camera + talent-screen subject onto `member` and marks it
## controlled -- the one place both the manual swap and the automatic
## on-death handoff actually change who you're piloting.
func _make_controlled(member: PartyMember2D) -> void:
	member.set_controlled(true)
	_camera.get_parent().remove_child(_camera)
	member.add_child(_camera)
	_talent_screen.combatant = member.combatant
	_talent_screen.body = member


## DESIGN.md's Death, Saves, and Resurrection: "When your controlled
## member dies, control automatically passes to the surviving member... If
## both die, you reload." Connected to every PartyMember2D's `died` signal
## in _start_game().
func _on_party_member_died(member: PartyMember2D) -> void:
	if _all_party_members_down():
		_reload_from_last_save()
		return
	if not member.controlled:
		return
	var survivor := _other_party_member(member)
	if survivor == null:
		return
	member.set_controlled(false)
	_make_controlled(survivor)


func _all_party_members_down() -> bool:
	for member in _party_bodies:
		if member.combatant.is_alive():
			return false
	return true


func _other_party_member(member: PartyMember2D) -> PartyMember2D:
	for m in _party_bodies:
		if m != member:
			return m
	return null


## "No planned corpse run" -- just the last autosave (zone transition,
## sanctuary, or session start; see _start_game()), same mechanism as the
## manual F9 quickload.
func _reload_from_last_save() -> void:
	if SaveSystem.has_save():
		get_tree().reload_current_scene()


## Two platforms with an actual gap between them (a 200px-wide, 400px-deep
## death zone) -- the player has to jump it, and falling in is a real KO
## (DESIGN.md's Death, Saves, and Resurrection), same as dying in combat;
## companions just teleport to the player instead of dying. The right
## edge of the raised platform is a ZoneTransition2D into Zone Two. The
## spawn platform doubles as the one placeholder "town": a RespecZone2D
## covers it, since there's no real settlement content yet.
func _build_zone_one() -> void:
	_add_platform(Vector2(-300, GROUND_Y), Vector2(400, 32))     # spans -500..-100
	_add_platform(Vector2(400, GROUND_Y - 100), Vector2(600, 32)) # spans 100..700
	var zone := DeathZone.new()
	zone.size = Vector2(220, 400)
	zone.position = Vector2(0, GROUND_Y + 150)
	add_child(zone)

	var town := RespecZone2D.new()
	town.position = Vector2(-300, GROUND_Y - 100)
	add_child(town)
	_town_zones.append(town)

	_add_zone_transition(Vector2(690, GROUND_Y - 100), Vector2(20, 300), Vector2(ZONE_TWO_X - 200, GROUND_Y - 100))


## A single ground-level platform far off to the right of Zone One, with
## its own pair of enemies (see _ready()). Its left edge is a
## ZoneTransition2D back into Zone One -- there's nothing physically
## connecting the two, same as DESIGN.md's "no portals, zones connect at
## their edges" (walking off one map's edge just *is* arriving at the
## next one's). A SanctuaryZone2D sits right at the landing spot, before
## its own fights -- standing in for "a sanctuary room... before boss
## fights" since no boss fight exists yet (see SanctuaryZone2D).
func _build_zone_two() -> void:
	_add_platform(Vector2(ZONE_TWO_X, GROUND_Y), Vector2(700, 32)) # spans 1350..2050
	_add_zone_transition(Vector2(ZONE_TWO_X - 340, GROUND_Y - 100), Vector2(20, 300), Vector2(450, GROUND_Y - 200))

	var sanctuary := SanctuaryZone2D.new()
	sanctuary.party = _party
	sanctuary.position = Vector2(ZONE_TWO_X - 200, GROUND_Y - 100)
	add_child(sanctuary)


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
	t.crossed.connect(_on_zone_crossed)
	add_child(t)


## DESIGN.md's "autosave on every zone transition".
func _on_zone_crossed() -> void:
	SaveSystem.save_party(_party)


## Builds a CharacterBody2D with a body collision shape + a named
## "AttackHitbox" Area2D child, then attaches `script` -- @onready vars in
## the script resolve correctly since the children exist before it enters
## the tree. Pass `combatant` to reuse an existing one (loaded from a save,
## or freshly made); otherwise the body makes its own default on
## _ready(). If `combatant` has a body_type_id (player/companion; monsters
## don't), the collision shape and the script's own body_size are both
## sized from GameDB.body_type_def() instead of the shared default --
## that's character creation's "body type resizes the rect" effect.
## Pass `properties` (e.g. {"monster_id": "goblin_brute"}) for anything
## else the subclass's own _ready() needs to already see -- add_child()
## below runs _ready() immediately, so setting a property on the returned
## node afterward (as callers used to do for monster_id) is too late to
## affect what _ready() built from it.
func _build_combat_body(script: Script, pos: Vector2, combatant: Combatant = null, properties: Dictionary = {}) -> Variant:
	var body := CharacterBody2D.new()
	var size := CombatBody2D.DEFAULT_BODY_SIZE
	if combatant != null and combatant.body_type_id != "":
		var body_def := GameDB.body_type_def(combatant.body_type_id)
		size = Vector2(body_def["size"][0], body_def["size"][1])
	var shape := RectangleShape2D.new()
	shape.size = size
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
	body.body_size = size
	if combatant != null:
		body.combatant = combatant
	for key in properties:
		body.set(key, properties[key])
	body.position = pos
	add_child(body)
	return body
