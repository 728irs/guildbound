extends Node2D
## EXPERIMENT, not production code -- see claude/skeleton-rig-poc branch.
## Answers "can we share one animation across skins instead of baking a
## full frame set per skin" by cutting the already-approved Kael/Lyra
## idle_00 art into 6 rigid parts (head+hair, torso, two arms, two legs)
## and driving them with one procedural pivot-hierarchy "rig" + one
## formula-driven motion, then swapping which character's parts are
## mounted on that exact same rig/motion with zero new animation data.
##
## Deliberately plain Node2D pivots, not Godot's Skeleton2D/Bone2D/
## BoneAttachment2D -- those add IK/modifier machinery this rig has no
## use for (no inverse kinematics here, just independently-rotating
## joints), so a plain parent/child Node2D hierarchy is the simpler,
## equally valid way to build a 2D cutout puppet.
##
## Joint offsets below are read off each character's own idle_00.png
## (240x240 canvas) part bounding boxes -- see
## /tmp/.../scratchpad/skeleton_poc/segment.py in that session's
## scratchpad for how the parts were cut. The shared rig uses KAEL's
## joint layout; Lyra's parts are mounted on it as-is to test how much
## mismatch that causes (her joints sit a few px off Kael's), rather
## than rebuilding a second skeleton per character -- a real version of
## this would need art drawn to one shared joint convention, not just a
## shared canvas/anchor.

const PART_DIR := "res://assets/_skeleton_poc/"

## Kael's joint coordinates in the original 240x240 canvas -- the shared
## rig's rest pose. (hip is the root; neck/shoulders are relative to it.)
const HIP := Vector2(126, 172)
const NECK := Vector2(126, 120)
const SHOULDER_L := Vector2(103, 122)
const SHOULDER_R := Vector2(148, 121)
const HIP_L := Vector2(113, 172)
const HIP_R := Vector2(141, 172)

## Each part's cropped-PNG top-left corner in that same canvas space --
## printed by segment.py. Needed to offset each Sprite2D so the rest
## pose reconstructs the original flattened art exactly.
const BBOX_TL := {
	"kael_head_hair": Vector2(77, 44), "kael_torso": Vector2(112, 120),
	"kael_arm_left": Vector2(93, 122), "kael_arm_right": Vector2(140, 121),
	"kael_leg_left": Vector2(98, 172), "kael_leg_right": Vector2(128, 172),
	"lyra_head_hair": Vector2(76, 44), "lyra_torso": Vector2(112, 118),
	"lyra_arm_left": Vector2(80, 118), "lyra_arm_right": Vector2(142, 116),
	"lyra_leg_left": Vector2(103, 172), "lyra_leg_right": Vector2(128, 172),
}

var _skin := "kael"
var _torso: Node2D
var _neck: Node2D
var _shoulder_l: Node2D
var _shoulder_r: Node2D
var _hip_l: Node2D
var _hip_r: Node2D
var _sprites: Dictionary = {}   # part name ("head_hair","torso",...) -> Sprite2D
var _t := 0.0
var _mode := "idle"   # "idle" / "walk" / "extreme" (the honest-gap demo)
var _label: Label


func _ready() -> void:
	_build_background()
	_build_rig()
	_build_hud()
	_apply_skin("kael")
	_build_camera()


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.2, 0.22, 0.26)
	bg.position = Vector2(-2000, -2000)
	bg.size = Vector2(4000, 4000)
	bg.z_index = -10
	add_child(bg)


func _build_camera() -> void:
	var cam := Camera2D.new()
	cam.position = Vector2(0, -70)
	cam.zoom = Vector2(2.6, 2.6)
	add_child(cam)
	cam.make_current()


func _part_sprite(parent: Node2D, part: String, pivot_canvas_pos: Vector2) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = part
	sprite.centered = false
	parent.add_child(sprite)
	sprite.set_meta("part", part)
	sprite.set_meta("pivot_canvas_pos", pivot_canvas_pos)
	return sprite


func _build_rig() -> void:
	_torso = Node2D.new()
	_torso.name = "Torso"
	_torso.position = Vector2.ZERO   # hip is the rig's local origin
	add_child(_torso)
	_sprites["torso"] = _part_sprite(_torso, "torso", HIP)

	_neck = Node2D.new()
	_neck.name = "Neck"
	_neck.position = NECK - HIP
	_torso.add_child(_neck)
	_sprites["head_hair"] = _part_sprite(_neck, "head_hair", NECK)

	_shoulder_l = Node2D.new()
	_shoulder_l.position = SHOULDER_L - NECK
	_neck.add_child(_shoulder_l)
	_sprites["arm_left"] = _part_sprite(_shoulder_l, "arm_left", SHOULDER_L)

	_shoulder_r = Node2D.new()
	_shoulder_r.position = SHOULDER_R - NECK
	_neck.add_child(_shoulder_r)
	_sprites["arm_right"] = _part_sprite(_shoulder_r, "arm_right", SHOULDER_R)

	_hip_l = Node2D.new()
	_hip_l.position = HIP_L - HIP
	_torso.add_child(_hip_l)
	_sprites["leg_left"] = _part_sprite(_hip_l, "leg_left", HIP_L)

	_hip_r = Node2D.new()
	_hip_r.position = HIP_R - HIP
	_torso.add_child(_hip_r)
	_sprites["leg_right"] = _part_sprite(_hip_r, "leg_right", HIP_R)


## Swaps every part's texture to `skin`'s ("kael"/"lyra") cut, offsetting
## each sprite by THAT skin's own bbox top-left relative to the SHARED
## (Kael-based) rig joints -- the one place Lyra's slightly different
## proportions actually show up as positional drift, not new animation.
func _apply_skin(skin: String) -> void:
	_skin = skin
	for part in _sprites.keys():
		var sprite: Sprite2D = _sprites[part]
		var tex_path := "%s%s_%s.png" % [PART_DIR, skin, part]
		## load() needs Godot's editor-generated .import metadata, which a
		## raw PNG dropped straight into assets/ doesn't have yet -- same
		## reason CharacterVisual._load_frame_texture() reads via Image
		## directly instead. See that function's own comment.
		var image := Image.new()
		image.load(tex_path)
		sprite.texture = ImageTexture.create_from_image(image)
		var pivot_canvas_pos: Vector2 = sprite.get_meta("pivot_canvas_pos")
		var bbox_tl: Vector2 = BBOX_TL["%s_%s" % [skin, part]]
		sprite.position = bbox_tl - pivot_canvas_pos


func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	_label = Label.new()
	_label.position = Vector2(12, 12)
	_label.add_theme_color_override("font_color", Color.WHITE)
	canvas.add_child(_label)
	_refresh_hud()


func _refresh_hud() -> void:
	_label.text = (
		"Skeleton rig POC (experiment, not production)\n"
		+ "Skin: %s (1=kael, 2=lyra)\n" % _skin
		+ "Mode: %s (Q=idle, W=walk, E=extreme-rotation gap demo)" % _mode
	)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_apply_skin("kael")
			KEY_2:
				_apply_skin("lyra")
			KEY_Q:
				_mode = "idle"
			KEY_W:
				_mode = "walk"
			KEY_E:
				_mode = "extreme"
		_refresh_hud()


func _process(delta: float) -> void:
	_t += delta
	match _mode:
		"idle":
			_pose_idle()
		"walk":
			_pose_walk()
		"extreme":
			_pose_extreme()


## Subtle breathing sway -- small rotations, so the missing-art-behind-
## the-joint gap stays essentially invisible. This is the case a shared
## rig is realistically good for.
func _pose_idle() -> void:
	var breathe := sin(_t * 2.0)
	_torso.rotation = deg_to_rad(breathe * 1.0)
	_neck.rotation = deg_to_rad(breathe * 1.5)
	_shoulder_l.rotation = deg_to_rad(2.0 + breathe * 2.0)
	_shoulder_r.rotation = deg_to_rad(-2.0 - breathe * 2.0)
	_hip_l.rotation = 0.0
	_hip_r.rotation = 0.0


## A real walk cycle -- moderate rotations. Where seams start to show.
func _pose_walk() -> void:
	var swing := sin(_t * 8.0)
	_torso.rotation = deg_to_rad(swing * 2.0)
	_neck.rotation = deg_to_rad(-swing * 1.0)
	_shoulder_l.rotation = deg_to_rad(swing * 30.0)
	_shoulder_r.rotation = deg_to_rad(-swing * 30.0)
	_hip_l.rotation = deg_to_rad(-swing * 35.0)
	_hip_r.rotation = deg_to_rad(swing * 35.0)


## Deliberately pushes rotations far past anything a real animation would
## use, to make the "nothing was ever drawn behind this joint" gap
## obvious on purpose -- the honest limitation, not hidden.
func _pose_extreme() -> void:
	var swing := sin(_t * 1.5)
	_shoulder_l.rotation = deg_to_rad(90.0 * swing)
	_shoulder_r.rotation = deg_to_rad(-90.0 * swing)
	_hip_l.rotation = deg_to_rad(70.0 * swing)
	_hip_r.rotation = deg_to_rad(-70.0 * swing)
