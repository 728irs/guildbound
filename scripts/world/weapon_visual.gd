class_name WeaponVisual
extends Node2D
## Draws one weapon sprite tracking a hand's grip point across whatever
## frame a sibling/parent CharacterVisual is currently showing, instead
## of baking the weapon into every frame of every skin -- see DESIGN.md's
## Skins & Visual Identity (weapon alignment grips). The weapon art
## itself is a single static image, drawn once and reused across every
## skin/animation; only its *position and rotation* change, read off a
## per-skin, per-frame grip-point manifest (grip.json, alongside that
## skin's frames). Gracefully hides (not an error) for any frame with no
## grip entry yet -- same "draws nothing until the data exists" spirit
## as CharacterVisual itself.
##
## Must be parented under the CharacterVisual it tracks (or otherwise
## share its exact transform) so facing-flip (CharacterVisual.set_facing()
## -> scale.x) mirrors the weapon along with the character for free, and
## so grip points -- authored in CharacterVisual's own local space, which
## already maps 1:1 onto that skin's canvas pixels -- land in the right
## place with no extra conversion here.

var character_visual: CharacterVisual = null
var hand: String = "main_hand"   # "main_hand" / "off_hand" -- grip.json's own keys

var _sprite: Sprite2D
var _grip: Dictionary = {}       # "idle_00" -> {"main_hand": {"x","y","angle_deg"}, ...}
var _loaded_skin_dir: String = ""


func _ready() -> void:
	## CharacterVisual rebuilds its own Skin sprite as a fresh child any
	## time configure() runs (including a redundant extra rebuild from
	## its own _ready(), and again on a live skin/gender change) -- that
	## new sprite always lands as the LAST child, so sibling order alone
	## can't be trusted to keep the weapon drawn in front. An explicit
	## z_index does, regardless of however many times the parent rebuilds
	## around this node.
	z_index = 1
	_sprite = Sprite2D.new()
	_sprite.name = "WeaponSprite"
	_sprite.centered = false
	add_child(_sprite)
	queue_redraw()


## While no real weapon texture is set, draws a simple placeholder blade
## (hilt at this node's origin, i.e. right at the grip point) so the
## tracking mechanism itself -- position/rotation following the hand
## through a swing -- can be demonstrated and reviewed without needing
## any new art from the skin/weapon pipeline. Mirrors CharacterVisual's
## own "draw nothing real, but something, until art exists" shape: once
## set_weapon() supplies a real texture this stops drawing entirely (the
## Sprite2D child takes over).
func _draw() -> void:
	if _sprite != null and _sprite.texture != null:
		return
	draw_line(Vector2.ZERO, Vector2(38, 0), Color(0.8, 0.8, 0.85), 4.0)
	draw_circle(Vector2(38, 0), 3.0, Color(0.9, 0.75, 0.2))
	draw_circle(Vector2.ZERO, 3.0, Color(0.9, 0.75, 0.2))


## `hold_offset` is the weapon image's own grip pixel (where its hand
## should be) -- e.g. a sword drawn hilt-first wants this near the
## bottom of the hilt, not the image's (0,0) corner. Offsetting the
## sprite by `-hold_offset` makes this node's own origin line up with
## that pixel, so positioning/rotating *this node* positions/rotates the
## weapon correctly around the hand rather than around a corner of the
## image.
func set_weapon(texture: Texture2D, hold_offset: Vector2 = Vector2.ZERO) -> void:
	_sprite.texture = texture
	_sprite.position = -hold_offset


## Loads `skin_dir`'s grip.json (same directory CharacterVisual.skin_dir()
## returns for the character this is tracking) -- [] (no entries) if that
## skin has no grip data yet, same graceful-absence pattern as everywhere
## else in this art pipeline.
func load_grip_data(skin_dir: String) -> void:
	_loaded_skin_dir = skin_dir
	_grip.clear()
	var path := skin_dir + "/grip.json"
	if not FileAccess.file_exists(path):
		return
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		_grip = parsed


func _process(_delta: float) -> void:
	if character_visual == null:
		visible = false
		return
	var skin_dir := character_visual.skin_dir()
	if skin_dir != _loaded_skin_dir:
		load_grip_data(skin_dir)
	var frame_name := character_visual.current_frame_name()
	var entry: Dictionary = _grip.get(frame_name, {})
	var point: Dictionary = entry.get(hand, {})
	if point.is_empty():
		visible = false
		return
	visible = true
	## CharacterVisual's own local space already has its origin at the
	## foot anchor (its Sprite2D's centered offset puts it there) -- see
	## character_visual.gd's _rebuild(). A grip point authored in that
	## skin's 240x240 canvas pixel space converts the same way: subtract
	## the canvas center (for x) and the foot-anchor-from-top distance
	## (for y).
	var canvas := Vector2(float(point.get("x", 0.0)), float(point.get("y", 0.0)))
	position = canvas - Vector2(CharacterVisual.FRAME_SIZE.x / 2.0, CharacterVisual.FRAME_SIZE.y - CharacterVisual.FRAME_FOOT_MARGIN)
	rotation = deg_to_rad(float(point.get("angle_deg", 0.0)))
