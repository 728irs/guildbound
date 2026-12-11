class_name SkeletalCharacterPOC
extends Node2D
## ISOLATED PROOF-OF-CONCEPT -- not wired into CombatBody2D, CharacterVisual,
## or game_world.gd, and must not be until the project owner has reviewed
## and approved it (see DESIGN.md's dated POC entry). Demonstrates Godot
## 4.5's native Skeleton2D/Bone2D/Sprite2D/AnimationPlayer/AnimationTree as
## an alternative to CharacterVisual's current per-frame sprite-sheet
## compositing, with the explicit goal of cutting how many individually
## drawn equipment animation frames real art ever needs (rotate one static
## part per piece of gear instead of hand-drawing it into every frame of
## every state).
##
## Root origin is the foot/ground-contact point (y=0 = feet), matching
## CharacterVisual's existing foot-anchor convention -- NOT CombatBody2D's
## own collision-centered origin (CombatBody2D's placeholder rect is drawn
## centered on its node, half above/half below). Wiring this rig onto a
## real CombatBody2D later would need the same vertical offset
## CharacterVisual itself would need; that offset isn't invented here.
##
## Bones are named by front/back -- which arm/leg is nearer vs. farther
## from the camera in this side view -- not left/right, so draw order
## falls directly out of the name and survives set_facing()'s horizontal
## mirror for free. All lengths below sum to HEIGHT (72px), matching the
## project's established 72px character-height convention.

const HEIGHT := 72.0

const LEG_UPPER := 18.0
const LEG_LOWER := 12.0
const FOOT_LEN := 4.0
const SPINE_LEN := 10.0
const CHEST_LEN := 8.0
const NECK_LEN := 4.0
const HEAD_LEN := 16.0
const ARM_UPPER := 12.0
const ARM_LOWER := 10.0
const HAND_LEN := 6.0

## Extra padding baked into every placeholder body-part texture's length so
## adjoining parts still overlap at the joint when a bone rotates -- the
## same technique real art needs (see the art spec this POC ships with).
const OVERLAP_PAD := 6.0

## Back-to-front z_index bands. Equipment overlays sit one above the body
## part they cover; weapons sit one above the hand that holds them.
const Z_LEG_BACK := -40
const Z_ARM_BACK := -30
const Z_TORSO := -10
const Z_HEAD := -5
const Z_LEG_FRONT := 10
const Z_ARM_FRONT := 20

## Which bones an armor slot's overlay sprite(s) attach to.
const ARMOR_SLOT_BONES := {
	"head": ["head"],
	"chest": ["chest"],
	"legs": ["upper_leg_front", "lower_leg_front", "upper_leg_back", "lower_leg_back"],
	"feet": ["foot_front", "foot_back"],
}

@export var pixel_snap: bool = true

var skeleton: Skeleton2D
var bones: Dictionary = {}          # bone name -> Bone2D
var body_sprites: Dictionary = {}   # bone name -> Sprite2D (the skin/base part)
var main_hand_socket: Node2D
var off_hand_socket: Node2D

var anim_player: AnimationPlayer
var anim_tree: AnimationTree

var _weapon_sprites: Dictionary = {}   # "main_hand"/"off_hand" -> Sprite2D
var _two_handed_main: bool = false
var _armor_sprites: Dictionary = {}    # slot -> Array[Sprite2D]
var _speed: float = 0.0


func _ready() -> void:
	build()


## Builds the whole rig: skeleton, body-part sprites, equipment sockets,
## and animations. Callable directly without adding this node to a live
## scene tree first -- same convention CharacterVisual.configure() uses --
## so headless tests can exercise it with plain `.new()` + `build()`.
func build() -> void:
	_build_skeleton()
	_build_sockets()
	_build_animations()
	if pixel_snap:
		position = position.round()


func _process(_delta: float) -> void:
	if pixel_snap:
		global_position = global_position.round()


## -- Construction ---------------------------------------------------------

func _build_skeleton() -> void:
	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)

	# Each bone's own origin is its PROXIMAL joint (the end nearer the hip);
	# a child attaches at local (0, +-PARENT's own length) -- i.e. you walk
	# past the whole parent segment to reach where the child starts. hip
	# itself has ~0 length, so its direct children (spine, both upper_legs)
	# all start right at hip's own origin, offset (0, 0).
	var hip := _add_bone("hip", skeleton, Vector2(0, -(LEG_UPPER + LEG_LOWER + FOOT_LEN)))

	# Spine chain (up): hip -> spine -> chest -> neck -> head.
	var spine := _add_bone("spine", hip, Vector2(0, 0))
	var chest := _add_bone("chest", spine, Vector2(0, -SPINE_LEN))
	var neck := _add_bone("neck", chest, Vector2(0, -CHEST_LEN))
	_add_bone("head", neck, Vector2(0, -NECK_LEN))

	# Leg chains (down), front and back, both rooted at the hip.
	for side in ["front", "back"]:
		var upper := _add_bone("upper_leg_%s" % side, hip, Vector2(0, 0))
		var lower := _add_bone("lower_leg_%s" % side, upper, Vector2(0, LEG_UPPER))
		_add_bone("foot_%s" % side, lower, Vector2(0, LEG_LOWER))

	# Arm chains (down from the shoulder line -- chest's far end, the same
	# point neck attaches at), front and back.
	for side in ["front", "back"]:
		var upper_arm := _add_bone("upper_arm_%s" % side, chest, Vector2(0, -CHEST_LEN))
		var lower_arm := _add_bone("lower_arm_%s" % side, upper_arm, Vector2(0, ARM_UPPER))
		_add_bone("hand_%s" % side, lower_arm, Vector2(0, ARM_LOWER))

	_add_body_sprite("upper_leg_back", LEG_UPPER, 10, Color(0.75, 0.6, 0.48), 1, Z_LEG_BACK)
	_add_body_sprite("lower_leg_back", LEG_LOWER, 9, Color(0.75, 0.6, 0.48), 1, Z_LEG_BACK)
	_add_body_sprite("foot_back", FOOT_LEN, 10, Color(0.2, 0.15, 0.1), 1, Z_LEG_BACK)

	_add_body_sprite("upper_arm_back", ARM_UPPER, 8, Color(0.85, 0.68, 0.55), 1, Z_ARM_BACK)
	_add_body_sprite("lower_arm_back", ARM_LOWER, 7, Color(0.85, 0.68, 0.55), 1, Z_ARM_BACK)
	_add_body_sprite("hand_back", HAND_LEN, 7, Color(0.85, 0.68, 0.55), 1, Z_ARM_BACK)

	_add_body_sprite("hip", LEG_UPPER * 0.4, 20, Color(0.3, 0.35, 0.55), -1, Z_TORSO - 1, true)
	_add_body_sprite("spine", SPINE_LEN, 22, Color(0.3, 0.35, 0.55), -1, Z_TORSO)
	_add_body_sprite("chest", CHEST_LEN, 24, Color(0.35, 0.4, 0.6), -1, Z_TORSO)
	_add_body_sprite("neck", NECK_LEN, 10, Color(0.85, 0.68, 0.55), -1, Z_TORSO)
	_add_body_sprite("head", HEAD_LEN, 20, Color(0.85, 0.68, 0.55), -1, Z_HEAD)

	_add_body_sprite("upper_leg_front", LEG_UPPER, 11, Color(0.8, 0.65, 0.52), 1, Z_LEG_FRONT)
	_add_body_sprite("lower_leg_front", LEG_LOWER, 10, Color(0.8, 0.65, 0.52), 1, Z_LEG_FRONT)
	_add_body_sprite("foot_front", FOOT_LEN, 11, Color(0.25, 0.18, 0.12), 1, Z_LEG_FRONT)

	_add_body_sprite("upper_arm_front", ARM_UPPER, 9, Color(0.9, 0.72, 0.58), 1, Z_ARM_FRONT)
	_add_body_sprite("lower_arm_front", ARM_LOWER, 8, Color(0.9, 0.72, 0.58), 1, Z_ARM_FRONT)
	_add_body_sprite("hand_front", HAND_LEN, 8, Color(0.9, 0.72, 0.58), 1, Z_ARM_FRONT)


## Adds a Bone2D named `bone_name` under `parent` (another Bone2D or the
## Skeleton2D) at `local_pos`, registers it in `bones`, and returns it.
func _add_bone(bone_name: String, parent: Node2D, local_pos: Vector2) -> Bone2D:
	var bone := Bone2D.new()
	bone.name = bone_name
	bone.position = local_pos
	parent.add_child(bone)
	bones[bone_name] = bone
	return bone


## Adds the base skin/clothing Sprite2D for `bone_name`, a flat-color
## placeholder sized `length` (+ joint overlap) by `width`, offset along
## the bone's own direction (`dir` = +1 down, -1 up) so it spans from the
## bone's origin to roughly where its child attaches. `centered_on_origin`
## is for the zero-length hip anchor, which has no "far end" to reach for.
func _add_body_sprite(bone_name: String, length: float, width: float, color: Color, dir: int, z: int, centered_on_origin: bool = false) -> void:
	var bone: Bone2D = bones[bone_name]
	var sprite := Sprite2D.new()
	sprite.name = "body"
	var h: float = (length if not centered_on_origin else maxf(length, 10.0)) + OVERLAP_PAD
	sprite.texture = _make_placeholder_texture(int(width), int(h), color)
	sprite.offset = Vector2(0, 0 if centered_on_origin else dir * length / 2.0)
	sprite.z_index = z
	sprite.z_as_relative = false
	bone.add_child(sprite)
	body_sprites[bone_name] = sprite


func _build_sockets() -> void:
	main_hand_socket = Node2D.new()
	main_hand_socket.name = "main_hand_socket"
	main_hand_socket.position = Vector2(0, HAND_LEN)
	bones["hand_front"].add_child(main_hand_socket)

	off_hand_socket = Node2D.new()
	off_hand_socket.name = "off_hand_socket"
	off_hand_socket.position = Vector2(0, HAND_LEN)
	bones["hand_back"].add_child(off_hand_socket)


func _make_placeholder_texture(w: int, h: int, color: Color) -> ImageTexture:
	var image := Image.create(maxi(1, w), maxi(1, h), false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


## -- Facing / speed --------------------------------------------------------

## Right-facing (scale.x = 1) is the default orientation; this mirrors the
## whole rig horizontally like CharacterVisual already does. Draw order
## stays correct either way since it's z_index-driven, not tree-order- or
## facing-driven. NOTE (same caveat CharacterVisual's own docs already
## flag for main_hand/off_hand): a geometrically mirrored weapon can look
## wrong for an asymmetric design (e.g. a curved blade) -- fine for this
## POC's flat-color placeholders, but real weapon art may want a dedicated
## flipped variant the same way CharacterVisual's ASYMMETRIC_LAYERS do.
func set_facing(facing_right: bool) -> void:
	scale.x = absf(scale.x) * (1.0 if facing_right else -1.0)


## 0 = idle, 1 = walk, 2 = run. Values in between blend smoothly via the
## AnimationTree's BlendSpace1D.
func set_speed(normalized_speed: float) -> void:
	_speed = clampf(normalized_speed, 0.0, 2.0)
	if anim_tree:
		anim_tree.set("parameters/blend_position", _speed)


## -- Equipment --------------------------------------------------------------

## Equips a weapon into "main_hand" or "off_hand". `two_handed` clears
## off_hand the same way Combatant.equip() does today -- mirrored here,
## not imported, to keep this POC isolated from the real equip system.
func equip_weapon(slot: String, placeholder_color: Color, two_handed: bool = false, texture: Texture2D = null) -> void:
	assert(slot == "main_hand" or slot == "off_hand")
	unequip_weapon(slot)
	var socket: Node2D = main_hand_socket if slot == "main_hand" else off_hand_socket
	var sprite := Sprite2D.new()
	sprite.name = "weapon"
	sprite.texture = texture if texture != null else _make_placeholder_texture(6, 32, placeholder_color)
	sprite.offset = Vector2(0, -14)
	sprite.z_index = (Z_ARM_FRONT + 1) if slot == "main_hand" else (Z_ARM_BACK - 1)
	sprite.z_as_relative = false
	socket.add_child(sprite)
	_weapon_sprites[slot] = sprite

	if slot == "main_hand":
		_two_handed_main = two_handed
		if two_handed:
			unequip_weapon("off_hand")


func unequip_weapon(slot: String) -> void:
	if _weapon_sprites.has(slot):
		var sprite: Sprite2D = _weapon_sprites[slot]
		sprite.get_parent().remove_child(sprite)
		sprite.queue_free()
		_weapon_sprites.erase(slot)
	if slot == "main_hand":
		_two_handed_main = false


func is_dual_wielding() -> bool:
	return not _two_handed_main and _weapon_sprites.has("main_hand") and _weapon_sprites.has("off_hand")


func is_two_handed() -> bool:
	return _two_handed_main


## Equips armor into "head"/"chest"/"legs"/"feet", overlaying every bone
## that slot covers (see ARMOR_SLOT_BONES) one z_index above that bone's
## base body sprite.
func equip_armor(slot: String, placeholder_color: Color, texture: Texture2D = null) -> void:
	assert(ARMOR_SLOT_BONES.has(slot))
	unequip_armor(slot)
	var overlays: Array[Sprite2D] = []
	for bone_name in ARMOR_SLOT_BONES[slot]:
		var base: Sprite2D = body_sprites[bone_name]
		var overlay := Sprite2D.new()
		overlay.name = "armor_%s" % slot
		var size := base.texture.get_size()
		overlay.texture = texture if texture != null else _make_placeholder_texture(int(size.x) + 2, int(size.y), placeholder_color)
		overlay.offset = base.offset
		overlay.z_index = base.z_index + 1
		overlay.z_as_relative = false
		(bones[bone_name] as Bone2D).add_child(overlay)
		overlays.append(overlay)
	_armor_sprites[slot] = overlays


func unequip_armor(slot: String) -> void:
	if _armor_sprites.has(slot):
		for overlay in _armor_sprites[slot]:
			var sprite := overlay as Sprite2D
			sprite.get_parent().remove_child(sprite)
			sprite.queue_free()
		_armor_sprites.erase(slot)


## -- Animation ---------------------------------------------------------------

func _build_animations() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)

	var library := AnimationLibrary.new()
	library.add_animation("idle", _make_idle_animation())
	library.add_animation("walk", _make_walk_animation())
	library.add_animation("run", _make_run_animation())
	anim_player.add_animation_library("", library)

	anim_tree = AnimationTree.new()
	anim_tree.name = "AnimationTree"
	# Siblings under this node (both added below) -- fixed relative path,
	# not Node.get_path_to(), so this works before either is inside a tree.
	anim_tree.anim_player = NodePath("../AnimationPlayer")

	var blend := AnimationNodeBlendSpace1D.new()
	var idle_node := AnimationNodeAnimation.new()
	idle_node.animation = "idle"
	var walk_node := AnimationNodeAnimation.new()
	walk_node.animation = "walk"
	var run_node := AnimationNodeAnimation.new()
	run_node.animation = "run"
	blend.add_blend_point(idle_node, 0.0)
	blend.add_blend_point(walk_node, 1.0)
	blend.add_blend_point(run_node, 2.0)
	blend.min_space = 0.0
	blend.max_space = 2.0

	anim_tree.tree_root = blend
	add_child(anim_tree)
	anim_tree.active = true
	anim_tree.set("parameters/blend_position", 0.0)


## Bone2D tracks are keyed by the bone's path *relative to the
## AnimationPlayer's own parent* (this node), e.g. "Skeleton2D/hip:rotation".
func _bone_track(anim: Animation, bone_name: String, property: String) -> int:
	var path := NodePath("%s:%s" % [_relative_path_to(bones[bone_name]), property])
	var idx := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(idx, path)
	return idx


## bone's path relative to this node, built by walking parent links
## rather than Node.get_path() -- works whether or not this node is
## actually inside a live scene tree yet, since it only follows the
## parent/child references add_child() already set up.
func _relative_path_to(node: Node) -> String:
	var parts: Array[String] = []
	var n := node
	while n != self and n != null:
		parts.push_front(n.name as String)
		n = n.get_parent()
	return "/".join(parts)


func _make_idle_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 2.0
	anim.loop_mode = Animation.LOOP_LINEAR

	var hip_y := _bone_track(anim, "hip", "position:y")
	var base_hip_y: float = bones["hip"].position.y
	anim.track_insert_key(hip_y, 0.0, base_hip_y)
	anim.track_insert_key(hip_y, 1.0, base_hip_y - 1.0)
	anim.track_insert_key(hip_y, 2.0, base_hip_y)

	var chest_rot := _bone_track(anim, "chest", "rotation")
	anim.track_insert_key(chest_rot, 0.0, 0.0)
	anim.track_insert_key(chest_rot, 1.0, deg_to_rad(1.5))
	anim.track_insert_key(chest_rot, 2.0, 0.0)

	return anim


## Restrained arm swing during walking: small amplitude relative to the
## leg swing, per the brief's "natural, restrained arm movement" ask.
func _make_walk_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 0.8
	anim.loop_mode = Animation.LOOP_LINEAR
	_keyframe_gait(anim, 24.0, 35.0, 10.0, 1.0)
	return anim


func _make_run_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 0.5
	anim.loop_mode = Animation.LOOP_LINEAR
	_keyframe_gait(anim, 38.0, 55.0, 20.0, 1.6)
	return anim


## Shared gait keyframing for walk/run -- only the amplitudes and hip-bob
## scale differ between them. `leg_amp`/`knee_amp` are in degrees for the
## upper/lower leg swing, `arm_amp` in degrees for the arm swing (front and
## back limbs run in opposite phase, exactly like a real gait), and
## `bob_scale` scales how much the hip rises/falls over the cycle.
func _keyframe_gait(anim: Animation, leg_amp: float, knee_amp: float, arm_amp: float, bob_scale: float) -> void:
	var t := anim.length
	var half := t / 2.0
	var leg_a := deg_to_rad(leg_amp)
	var knee_a := deg_to_rad(knee_amp)
	var arm_a := deg_to_rad(arm_amp)

	var leg_front_rot := _bone_track(anim, "upper_leg_front", "rotation")
	anim.track_insert_key(leg_front_rot, 0.0, -leg_a)
	anim.track_insert_key(leg_front_rot, half, leg_a)
	anim.track_insert_key(leg_front_rot, t, -leg_a)

	var leg_back_rot := _bone_track(anim, "upper_leg_back", "rotation")
	anim.track_insert_key(leg_back_rot, 0.0, leg_a)
	anim.track_insert_key(leg_back_rot, half, -leg_a)
	anim.track_insert_key(leg_back_rot, t, leg_a)

	var knee_front_rot := _bone_track(anim, "lower_leg_front", "rotation")
	anim.track_insert_key(knee_front_rot, 0.0, knee_a * 0.6)
	anim.track_insert_key(knee_front_rot, half * 0.5, 0.0)
	anim.track_insert_key(knee_front_rot, half, knee_a)
	anim.track_insert_key(knee_front_rot, t, knee_a * 0.6)

	var knee_back_rot := _bone_track(anim, "lower_leg_back", "rotation")
	anim.track_insert_key(knee_back_rot, 0.0, knee_a)
	anim.track_insert_key(knee_back_rot, half * 0.5, knee_a * 0.6)
	anim.track_insert_key(knee_back_rot, half, knee_a * 0.6)
	anim.track_insert_key(knee_back_rot, t, knee_a)

	var arm_front_rot := _bone_track(anim, "upper_arm_front", "rotation")
	anim.track_insert_key(arm_front_rot, 0.0, arm_a)
	anim.track_insert_key(arm_front_rot, half, -arm_a)
	anim.track_insert_key(arm_front_rot, t, arm_a)

	var arm_back_rot := _bone_track(anim, "upper_arm_back", "rotation")
	anim.track_insert_key(arm_back_rot, 0.0, -arm_a)
	anim.track_insert_key(arm_back_rot, half, arm_a)
	anim.track_insert_key(arm_back_rot, t, -arm_a)

	var hip_y := _bone_track(anim, "hip", "position:y")
	var base_hip_y: float = bones["hip"].position.y
	anim.track_insert_key(hip_y, 0.0, base_hip_y - 1.0 * bob_scale)
	anim.track_insert_key(hip_y, half, base_hip_y - 1.0 * bob_scale)
	anim.track_insert_key(hip_y, half * 0.5, base_hip_y)
	anim.track_insert_key(hip_y, half * 1.5, base_hip_y)
	anim.track_insert_key(hip_y, t, base_hip_y - 1.0 * bob_scale)

	var chest_rot := _bone_track(anim, "chest", "rotation")
	var lean := deg_to_rad(2.0 * bob_scale)
	anim.track_insert_key(chest_rot, 0.0, lean)
	anim.track_insert_key(chest_rot, t, lean)
