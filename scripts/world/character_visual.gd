class_name CharacterVisual
extends Node2D
## Reusable modular character renderer -- composites body/hair/clothing
## plus the 10 approved equipment layers onto the shared 96x96 foot-
## anchored frame (DESIGN.md's Rendering, Camera & Sprite Standards /
## sprite-animation spec; see assets/characters/README.md for the on-disk
## convention this reads). `body` includes face and eyes (Phase 22 --
## merged once Phase 21 made appearance fully fixed per preset, since
## nothing swaps them independently anymore); hair stays split into
## hair_front/hair_back regardless, since that split is for equipment
## z-ordering (a helmet sitting between the two), not customization.
## Purely cosmetic: no
## collision shape of its own, so a parent body's collision dimensions
## stay completely independent of whatever this draws (DESIGN.md's
## "keep visual sprite dimensions independent from gameplay collision
## dimensions"). Not wired into CombatBody2D/real gameplay yet -- this
## is the calibration-scene-facing half of the art-integration prep
## pass; see DESIGN.md's reconciliation notes.
##
## Every Sprite2D child shares the exact same `offset`, so any one
## layer's asset set can be swapped (configure() again) without moving
## anything else, and every layer reads frames off one shared elapsed-
## time clock (_process()) rather than its own independent timer, so
## layers can never drift out of sync with each other even when they
## have different per-state frame counts (a 1-frame accessory layer
## just holds its frame while a 6-frame run cycle plays underneath it).
## Gracefully draws nothing (not an error) for any layer/state/frame
## whose PNG doesn't exist yet -- safe to use today, before any real art
## has been produced, and starts rendering incrementally as files land.

const FRAME_SIZE := Vector2(96, 96)
const FRAME_FOOT_MARGIN := 8.0

## Bottom-to-top draw order -- sibling order IS draw order in 2D, so
## building children in exactly this order is the whole mechanism.
## DESIGN.md locks the 10 equipment layers' own relative order (Head
## through Off-hand equipment) and where hair/body/clothing sit relative
## to each other is this component's own reasonable default, not a
## locked design -- DESIGN.md itself flags "Cape/hair/helmet/.../layer
## ordering is pose-dependent" and "hide-helmet/hide-cape options are
## all still open" as unresolved, so a real per-pose/hide-layer rule is
## future work, not invented here.
const LAYER_ORDER: Array[String] = [
	"hair_back", "body", "clothing_default",
	"head", "shoulders", "chest", "gloves", "legs", "boots", "cape", "belt",
	"main_hand", "off_hand",
	"hair_front",
]
const BASE_LAYERS: Array[String] = ["body", "hair_front", "hair_back", "clothing_default"]
const EQUIPMENT_LAYERS: Array[String] = ["head", "shoulders", "chest", "gloves", "legs", "boots", "cape", "belt", "main_hand", "off_hand"]
## Layers DESIGN.md's mirroring note calls out as needing care -- a
## weapon/off-hand item can look wrong simply flipped (hilt orientation,
## an off-hand shield's insignia). These look for a dedicated
## "<state>_<frame>_facing_left.png" asset before falling back to the
## geometric mirror every other layer always uses.
const ASYMMETRIC_LAYERS: Array[String] = ["main_hand", "off_hand"]
const STATES: Array[String] = ["idle", "run", "jump", "attack", "hurt", "death", "knockback"]

var gender: String = "male"            # "male" / "female"
var char_height: int = 72              # 64 / 72
var fps: float = 12.0                  # DESIGN.md's "default playback rate 12-15 FPS"
## layer -> variant id (BASE_LAYERS only; "default" if a layer is unset).
var variants: Dictionary = {}
## slot -> visual id (EQUIPMENT_LAYERS only) -- an item id for an armor
## slot, a weapon-category id for a main_hand/off_hand weapon, or an
## item id for a non-weapon off-hand (shield/focus). Resolving which one
## applies is the caller's job (it has GameDB; this node doesn't need to
## stay reusable outside this project's data).
var equipped_visual_ids: Dictionary = {}

var _state: String = "idle"
var _elapsed: float = 0.0
var _facing: int = 1
var _sprites: Dictionary = {}          # layer -> Sprite2D
var _frame_counts: Dictionary = {}     # layer -> {state: int}


func _ready() -> void:
	_rebuild()


## Re-points every layer at a new gender/height/variant/equipment config
## and rediscovers each layer's frame counts. Call again any time one of
## these changes -- e.g. a different hairstyle, or gear being equipped.
func configure(p_gender: String = gender, p_char_height: int = char_height, p_variants: Dictionary = variants, p_equipped_visual_ids: Dictionary = equipped_visual_ids) -> void:
	gender = p_gender
	char_height = p_char_height
	variants = p_variants
	equipped_visual_ids = p_equipped_visual_ids
	_rebuild()


## Switching state resets every layer to frame 0 of the new state in the
## same tick, so a state change itself can never desync layers either.
func set_state(state: String) -> void:
	if state == _state:
		return
	_state = state
	_elapsed = 0.0


func set_facing(facing: int) -> void:
	_facing = 1 if facing >= 0 else -1
	scale.x = float(_facing)


func layer_texture(layer: String) -> Texture2D:
	var sprite: Sprite2D = _sprites.get(layer)
	return sprite.texture if sprite != null else null


## The layer's own local x-scale (as opposed to this whole node's,
## which set_facing() controls) -- only ever -1 when a dedicated
## "_facing_left" asset was found and used for an asymmetric layer, to
## cancel this node's geometric mirror for that one layer. See
## _update_layer_frame().
func layer_scale_x(layer: String) -> float:
	var sprite: Sprite2D = _sprites.get(layer)
	return sprite.scale.x if sprite != null else 1.0


func frame_count(layer: String, state: String) -> int:
	return int(_frame_counts.get(layer, {}).get(state, 0))


func _process(delta: float) -> void:
	_elapsed += delta
	for layer in LAYER_ORDER:
		_update_layer_frame(layer)


func _rebuild() -> void:
	for layer in _sprites.values():
		(layer as Sprite2D).queue_free()
	_sprites.clear()
	_frame_counts.clear()
	for layer in LAYER_ORDER:
		var sprite := Sprite2D.new()
		sprite.name = layer.capitalize().replace(" ", "")
		sprite.centered = true
		## Same offset for every layer, always -- the whole point of a
		## shared foot anchor is that no per-layer offset table exists.
		sprite.offset = Vector2(0, -(FRAME_SIZE.y / 2.0 - FRAME_FOOT_MARGIN))
		add_child(sprite)
		_sprites[layer] = sprite
		_frame_counts[layer] = {}
		for state in STATES:
			_frame_counts[layer][state] = _count_frames(layer, state)
	_elapsed = 0.0
	for layer in LAYER_ORDER:
		_update_layer_frame(layer)


## The res://assets/characters/... directory this layer's frames live in
## for the current config -- see assets/characters/README.md. Empty
## string means "nothing equipped in this slot", not an error.
func _layer_dir(layer: String) -> String:
	if layer in BASE_LAYERS:
		var variant: String = String(variants.get(layer, "default"))
		return "res://assets/characters/%s/%d/%s/%s" % [gender, char_height, layer, variant]
	var visual_id: String = String(equipped_visual_ids.get(layer, ""))
	if visual_id == "":
		return ""
	var gendered := "res://assets/characters/equipment/%s/%s_%s/%d" % [layer, visual_id, gender, char_height]
	if DirAccess.dir_exists_absolute(gendered):
		return gendered
	return "res://assets/characters/equipment/%s/%s/%d" % [layer, visual_id, char_height]


func _count_frames(layer: String, state: String) -> int:
	var dir_path := _layer_dir(layer)
	if dir_path == "":
		return 0
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return 0
	var count := 0
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with(state + "_") and entry.ends_with(".png") and not entry.ends_with("_facing_left.png"):
			count += 1
		entry = dir.get_next()
	dir.list_dir_end()
	return count


func _update_layer_frame(layer: String) -> void:
	var sprite: Sprite2D = _sprites[layer]
	var counts: Dictionary = _frame_counts.get(layer, {})
	var count := int(counts.get(_state, 0))
	if count == 0:
		sprite.texture = null
		sprite.scale.x = 1.0
		return
	var frame := int(_elapsed * fps) % count
	var dir_path := _layer_dir(layer)
	var base_path := "%s/%s_%02d" % [dir_path, _state, frame]
	var use_left := false
	if _facing == -1 and layer in ASYMMETRIC_LAYERS:
		var left_texture := _load_frame_texture(base_path + "_facing_left.png")
		if left_texture != null:
			sprite.texture = left_texture
			use_left = true
	if not use_left:
		sprite.texture = _load_frame_texture(base_path + ".png")
	## The parent node's own scale.x already mirrors every layer by
	## default (set_facing()); a layer using dedicated pre-drawn left-
	## facing art cancels that mirror locally so it isn't flipped twice.
	sprite.scale.x = -1.0 if use_left else 1.0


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
