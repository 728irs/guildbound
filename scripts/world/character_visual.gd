class_name CharacterVisual
extends Node2D
## Renders a character's current **skin** -- one complete, flattened
## sprite set, entirely independent of equipped gear (DESIGN.md's Skins &
## Visual Identity, 2026-12-11). Replaces the earlier modular-equipment-
## layer compositor (body/hair_front/hair_back/clothing_default plus 10
## equipment layers) and the isolated Skeleton2D rig POC -- both abandoned
## after repeated "Frankenstein" alignment/consistency problems assembling
## a character from independently-produced pieces at runtime. A skin has
## no pieces to assemble: it's one image per frame, so there's nothing
## left for this node to composite.
##
## Purely cosmetic: no collision shape of its own, so a parent body's
## collision dimensions stay completely independent of whatever this
## draws (DESIGN.md's "keep visual sprite dimensions independent from
## gameplay collision dimensions"). Not wired into CombatBody2D/real
## gameplay yet -- this is the calibration-scene-facing half of the art-
## integration prep pass; see DESIGN.md's reconciliation notes.
##
## Gracefully draws nothing (not an error) for any state/frame whose PNG
## doesn't exist yet -- safe to use today, before any real art has landed
## for a given skin, and starts rendering incrementally as files land.

const FRAME_SIZE := Vector2(240, 240)
const FRAME_FOOT_MARGIN := 20.0
## "attack" and "attack_left" are both Fist Weapons punches (right/left
## hook); trigger_fist_attack() below alternates between them.
## "attack_slash1h" is Dagger/One-Handed Sword/One-Handed Axe/Mace's
## shared single swing, played by trigger_slash1h_attack(). Other
## weapon-category attack animation groups (DESIGN.md's Skins & Visual
## Identity weapon grips addendum) get their own "attack_<group>" entries
## here as they're produced and approved -- see trigger_basic_attack()
## for which attack_group values currently resolve to one.
const STATES: Array[String] = ["idle", "run", "jump", "attack", "attack_left", "attack_slash1h", "hurt", "death", "knockback"]

var gender: String = "male"            # "male" / "female" -- GameDB.SKIN_GENDERS
## "" resolves to GameDB.default_skin_id(gender) at configure()/_ready()
## time -- see assets/characters/README.md for the on-disk convention
## this reads (assets/characters/<gender>/skins/<skin_id>/...).
var skin_id: String = ""
var fps: float = 12.0                  # DESIGN.md's "default playback rate 12-15 FPS"

var _state: String = "idle"
var _elapsed: float = 0.0
var _facing: int = 1
var _sprite: Sprite2D
var _frame_counts: Dictionary = {}     # state -> int
var _resolved_skin_id: String = ""     # skin_id, or the resolved default when skin_id == ""
var _next_fist_attack_is_left: bool = false    # see trigger_fist_attack()


func _ready() -> void:
	_rebuild()


## Re-points at a new gender/skin and rediscovers its frame counts. Call
## again any time either changes -- e.g. a different unlocked skin
## selected, or the character's gender (shouldn't normally change, but
## the calibration scene swaps it live to prove the renderer handles it).
func configure(p_gender: String = gender, p_skin_id: String = skin_id) -> void:
	gender = p_gender
	skin_id = p_skin_id
	_rebuild()


## Switching state resets to frame 0 of the new state in the same tick.
func set_state(state: String) -> void:
	if state == _state:
		return
	_state = state
	_elapsed = 0.0


## Fist Weapons' basic attack alternates right punch ("attack") and left
## hook ("attack_left") -- the README's "play once then idle or alternate
## on next attack" -- starting on the right and flipping every call
## regardless of whether the previous swing finished, matching a
## mashable real-time basic attack rather than a strict turn-taking
## combo. Returns the state name actually started so a caller can size
## its own attack-timer off frame_count() without hardcoding which one
## just played.
func trigger_fist_attack() -> String:
	var state := "attack_left" if _next_fist_attack_is_left else "attack"
	_next_fist_attack_is_left = not _next_fist_attack_is_left
	set_state(state)
	return state


## Dagger/One-Handed Sword/One-Handed Axe/Mace's shared basic attack --
## one swing ("attack_slash1h"), no alternating left/right variant like
## Fist Weapons since only a single grip-calibrated animation exists.
func trigger_slash1h_attack() -> String:
	set_state("attack_slash1h")
	return "attack_slash1h"


## The real entry point a caller holding an equipped weapon's category
## should use -- DESIGN.md's "Weapon-category -> attack animation
## grouping": `attack_group` is GameDB.weapon_category_def()'s optional
## field (e.g. Combatant.weapon_category("main_hand").get("attack_group",
## "")), not a CharacterVisual state name. "fist" and "slash1h" are the
## only approved animation groups so far, so every other value (including
## "" for an empty/non-weapon slot) is a no-op that leaves the current
## state alone and returns "" -- there's nothing else to play yet. Extend
## this match as each further group lands and is approved the same way.
func trigger_basic_attack(attack_group: String) -> String:
	match attack_group:
		"fist":
			return trigger_fist_attack()
		"slash1h":
			return trigger_slash1h_attack()
		_:
			return ""


func set_facing(facing: int) -> void:
	_facing = 1 if facing >= 0 else -1
	scale.x = float(_facing)


func texture() -> Texture2D:
	return _sprite.texture if _sprite != null else null


func frame_count(state: String) -> int:
	return int(_frame_counts.get(state, 0))


## "idle_00"-style key for whatever frame is currently showing -- lets a
## sibling/child node (e.g. WeaponVisual) look up per-frame data (a grip
## point, say) keyed the same way frame files themselves are named,
## without duplicating _update_frame()'s own frame-index math. "" while
## there's no art for the current state yet (frame_count() == 0).
func current_frame_name() -> String:
	var count := int(_frame_counts.get(_state, 0))
	if count == 0:
		return ""
	var frame := int(_elapsed * fps) % count
	return "%s_%02d" % [_state, frame]


## The res://assets/characters/... directory this skin's frames live in
## -- exposed so WeaponVisual can find that same skin's grip.json
## alongside them without re-deriving GameDB's default-skin fallback
## itself.
func skin_dir() -> String:
	return _skin_dir()


func _process(delta: float) -> void:
	_elapsed += delta
	_update_frame()


func _rebuild() -> void:
	if _sprite != null:
		_sprite.queue_free()
	_sprite = Sprite2D.new()
	_sprite.name = "Skin"
	_sprite.centered = true
	_sprite.offset = Vector2(0, -(FRAME_SIZE.y / 2.0 - FRAME_FOOT_MARGIN))
	add_child(_sprite)
	_resolved_skin_id = skin_id if skin_id != "" else GameDB.default_skin_id(gender)
	_frame_counts.clear()
	for state in STATES:
		_frame_counts[state] = _count_frames(state)
	_elapsed = 0.0
	_update_frame()


## The res://assets/characters/... directory this skin's frames live in --
## see assets/characters/README.md.
func _skin_dir() -> String:
	return "res://assets/characters/%s/skins/%s" % [gender, _resolved_skin_id]


func _count_frames(state: String) -> int:
	var dir := DirAccess.open(_skin_dir())
	if dir == null:
		return 0
	var count := 0
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with(state + "_") and entry.ends_with(".png"):
			count += 1
		entry = dir.get_next()
	dir.list_dir_end()
	return count


func _update_frame() -> void:
	var count := int(_frame_counts.get(_state, 0))
	if count == 0:
		_sprite.texture = null
		return
	var frame := int(_elapsed * fps) % count
	var path := "%s/%s_%02d.png" % [_skin_dir(), _state, frame]
	_sprite.texture = _load_frame_texture(path)


## Loads a frame straight off disk via Image rather than load()/
## ResourceLoader, which require Godot's editor-generated `.import`
## metadata to exist first -- a raw PNG an artist just dropped into
## assets/characters/ has none yet, and this project has no step that
## reliably regenerates it outside the editor. Returns null (not an
## error) for a frame that doesn't exist yet.
func _load_frame_texture(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var image := Image.new()
	if image.load(path) != OK:
		return null
	return ImageTexture.create_from_image(image)
