extends Node2D
## Gameplay-view mesh-rig demo -- isolated experiment, NOT part of the real
## game. Lives only on the claude/mesh-rig-poc branch. Builds male+female
## rigs from the three-quarter right-facing gameplay-view mannequin kit
## (ChatGPT handoff, assets/_mesh_rig_poc/gameplay/) and drives them
## through the full gameplay animation test list: standing, walking,
## running, jumping, sliding, alternating punches, a one-handed slash and
## a two-handed slash.
##
## Rotation sign convention for THIS manifest (calibrated empirically by
## rendering single-joint test frames and reading back hand/foot world
## position): for every joint (hip, knee, shoulder, elbow), on both the
## near (R) and far (L) side, NEGATIVE rotation_degrees swings the limb
## forward (+x) and POSITIVE swings it backward (-x). This is the
## opposite-looking convention from the earlier front-facing/placeholder
## profile rigs -- it's a property of this manifest's particular rest
## pose, not a universal rule.

const RigScript := preload("res://scripts/world/_mesh_rig_poc.gd")
const MANIFEST := "res://assets/_mesh_rig_poc/gameplay/rig_manifest_gameplay.json"
const RIGID_PARTS := ["head", "hand_L", "hand_R", "foot_L", "foot_R"]

## Per-scene overrides so a different skin (different manifest/art, same
## skeleton and animations) can be tested by instancing this same script
## with different export values, instead of duplicating the whole demo.
## Defaults reproduce the original mannequin-only behavior exactly.
@export var skin_manifest_path: String = MANIFEST
@export var skin_extra_rigid_parts: PackedStringArray = []
## Set true for a skin whose manifest only defines "male" (e.g. a
## male-only art test) -- skips spawning/animating the female rig instead
## of crashing on a missing characters.female entry.
@export var skip_female: bool = false

const ANIM_NAMES := [
	"idle", "walk", "run", "jump", "slide",
	"punch_alt", "slash_one_handed", "slash_two_handed",
]

var _male: Node2D
var _female: Node2D
var _male_player: AnimationPlayer
var _female_player: AnimationPlayer
var _rigs: Array = []

var _anim_index := 0
var _paused := false
var _auto_cycle := true
var _face_right := true
var _timer := 0.0
const AUTO_CYCLE_SECONDS := 2.4

var _camera: Camera2D
var _hud: Label


func _ready() -> void:
	var ground_anchor := Vector2(120, 220)
	_male = _spawn_rig("male", Vector2(0 if skip_female else -90, 0) - ground_anchor)
	_male_player = _build_player(_male)
	if not skip_female:
		_female = _spawn_rig("female", Vector2(90, 0) - ground_anchor)
		_female_player = _build_player(_female)

	_camera = Camera2D.new()
	_camera.position = Vector2(0, -90)
	_camera.zoom = Vector2(2.0, 2.0)
	add_child(_camera)

	_hud = Label.new()
	_hud.position = Vector2(-320, -260)
	add_child(_hud)

	_play(ANIM_NAMES[_anim_index])


func _spawn_rig(gender: String, root_position: Vector2) -> Node2D:
	var root := Node2D.new()
	root.name = "rig_%s" % gender
	root.position = root_position
	add_child(root)

	var rig := Node2D.new()
	rig.name = "rig"
	rig.set_script(RigScript)
	rig.rigid_parts = RIGID_PARTS + Array(skin_extra_rigid_parts)
	root.add_child(rig)
	rig.build(gender, skin_manifest_path)

	_add_attachment_marker(rig, "hand_R", Color(0.9, 0.2, 0.2))
	_add_attachment_marker(rig, "hand_L", Color(0.2, 0.4, 0.9))

	_rigs.append(rig)
	return root


## Small colored diamond parented to the hand's weapon-attach marker, so
## captured frames can visually confirm the attach point tracks the hand
## correctly through every animation (not part of the rig itself -- a
## real weapon sprite would be parented here instead).
func _add_attachment_marker(rig: Node2D, hand_name: String, color: Color) -> void:
	var gizmo := Polygon2D.new()
	gizmo.polygon = PackedVector2Array([
		Vector2(0, -3), Vector2(3, 0), Vector2(0, 3), Vector2(-3, 0),
	])
	gizmo.color = color
	gizmo.z_as_relative = false
	gizmo.z_index = 20
	rig.attachment_point(hand_name).add_child(gizmo)


func _build_player(rig_root: Node2D) -> AnimationPlayer:
	var rig: Node2D = rig_root.get_node("rig")
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	rig_root.add_child(player)
	# AnimationPlayer.root_node defaults to ".." (its own parent, here
	# rig_root), so track paths below are computed relative to rig_root,
	# NOT relative to player -- see _mesh_rig_poc_profile_demo.gd for the
	# bug this avoids.
	var library := AnimationLibrary.new()
	library.add_animation("idle", _build_idle(rig_root, rig))
	library.add_animation("walk", _build_walk(rig_root, rig))
	library.add_animation("run", _build_run(rig_root, rig))
	library.add_animation("jump", _build_jump(rig_root, rig))
	library.add_animation("slide", _build_slide(rig_root, rig))
	library.add_animation("punch_alt", _build_punch_alt(rig_root, rig))
	library.add_animation("slash_one_handed", _build_slash_one_handed(rig_root, rig))
	library.add_animation("slash_two_handed", _build_slash_two_handed(rig_root, rig))
	player.add_animation_library("", library)
	return player


func _track(anim: Animation, rig_root: Node2D, rig: Node2D, part_name: String, keys: Array) -> void:
	var track := anim.add_track(Animation.TYPE_VALUE)
	var path := rig_root.get_path_to(rig.bone(part_name))
	anim.track_set_path(track, "%s:rotation_degrees" % str(path))
	for kf in keys:
		anim.track_insert_key(track, kf[0], kf[1])


## Keys the whole rig's vertical offset (via the pelvis bone's own
## position, since pelvis is the skeleton root) -- used where a pose needs
## to visibly drop toward the ground (e.g. a slide), which a rotation-only
## pose can't convey on its own.
func _track_pelvis_drop(anim: Animation, rig_root: Node2D, rig: Node2D, keys: Array) -> void:
	var pelvis: Bone2D = rig.bone("pelvis")
	var rest_pos: Vector2 = pelvis.position
	var track := anim.add_track(Animation.TYPE_VALUE)
	var path := rig_root.get_path_to(pelvis)
	anim.track_set_path(track, "%s:position" % str(path))
	for kf in keys:
		anim.track_insert_key(track, kf[0], rest_pos + Vector2(0, kf[1]))


func _build_idle(rig_root: Node2D, rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 2.4
	anim.loop_mode = Animation.LOOP_LINEAR
	_track(anim, rig_root, rig, "torso", [[0.0, 0.0], [1.2, -2.0], [2.4, 0.0]])
	_track(anim, rig_root, rig, "head", [[0.0, 0.0], [1.2, 1.0], [2.4, 0.0]])
	_track(anim, rig_root, rig, "upper_arm_R", [[0.0, 0.0], [1.2, 3.0], [2.4, 0.0]])
	_track(anim, rig_root, rig, "upper_arm_L", [[0.0, 0.0], [1.2, -3.0], [2.4, 0.0]])
	return anim


func _build_walk(rig_root: Node2D, rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 1.0
	anim.loop_mode = Animation.LOOP_LINEAR
	# Hip amplitude 25 deg; negative = forward swing (+x), positive =
	# backward swing (-x), per the calibration note at the top of file.
	_track(anim, rig_root, rig, "upper_leg_R", [[0.0, -25.0], [0.25, 0.0], [0.5, 25.0], [0.75, 0.0], [1.0, -25.0]])
	_track(anim, rig_root, rig, "upper_leg_L", [[0.0, 25.0], [0.25, 0.0], [0.5, -25.0], [0.75, 0.0], [1.0, 25.0]])
	# Knee flexes (positive) only during that leg's swing/recovery phase,
	# to lift the foot clear of the ground; stays ~straight during stance.
	_track(anim, rig_root, rig, "lower_leg_R", [[0.0, 0.0], [0.5, 0.0], [0.75, 35.0], [1.0, 0.0]])
	_track(anim, rig_root, rig, "lower_leg_L", [[0.0, 0.0], [0.25, 35.0], [0.5, 0.0], [1.0, 0.0]])
	# Contralateral arm swing: right arm swings with left leg, and vice versa.
	_track(anim, rig_root, rig, "upper_arm_R", [[0.0, 18.0], [0.25, 0.0], [0.5, -18.0], [0.75, 0.0], [1.0, 18.0]])
	_track(anim, rig_root, rig, "upper_arm_L", [[0.0, -18.0], [0.25, 0.0], [0.5, 18.0], [0.75, 0.0], [1.0, -18.0]])
	_track(anim, rig_root, rig, "torso", [[0.0, 3.0], [0.25, 0.0], [0.5, -3.0], [0.75, 0.0], [1.0, 3.0]])
	return anim


func _build_run(rig_root: Node2D, rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 0.6
	anim.loop_mode = Animation.LOOP_LINEAR
	_track(anim, rig_root, rig, "upper_leg_R", [[0.0, -42.0], [0.15, 0.0], [0.3, 42.0], [0.45, 0.0], [0.6, -42.0]])
	_track(anim, rig_root, rig, "upper_leg_L", [[0.0, 42.0], [0.15, 0.0], [0.3, -42.0], [0.45, 0.0], [0.6, 42.0]])
	_track(anim, rig_root, rig, "lower_leg_R", [[0.0, 0.0], [0.3, 0.0], [0.45, 60.0], [0.6, 0.0]])
	_track(anim, rig_root, rig, "lower_leg_L", [[0.0, 0.0], [0.15, 60.0], [0.3, 0.0], [0.6, 0.0]])
	_track(anim, rig_root, rig, "upper_arm_R", [[0.0, 32.0], [0.15, 0.0], [0.3, -32.0], [0.45, 0.0], [0.6, 32.0]])
	_track(anim, rig_root, rig, "upper_arm_L", [[0.0, -32.0], [0.15, 0.0], [0.3, 32.0], [0.45, 0.0], [0.6, -32.0]])
	_track(anim, rig_root, rig, "lower_arm_R", [[0.0, 20.0], [0.3, -10.0], [0.6, 20.0]])
	_track(anim, rig_root, rig, "lower_arm_L", [[0.0, -10.0], [0.3, 20.0], [0.6, -10.0]])
	# Pronounced forward lean, sustained (not oscillating) while running.
	_track(anim, rig_root, rig, "torso", [[0.0, -8.0], [0.6, -8.0]])
	return anim


func _build_jump(rig_root: Node2D, rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 1.0
	anim.loop_mode = Animation.LOOP_LINEAR
	# Quick anticipation crouch -> explosive launch (fast, 0.0-0.18) -> long
	# airborne hang held near the apex (slow, 0.18-0.82 -- "slow in/slow
	# out" so the flight phase actually reads as floaty instead of rushing
	# through it like the rest of the cycle) -> quick absorbing landing and
	# recover (fast, 0.82-1.0). Previous version spaced all 6 keyframes
	# evenly across the full second, so the crouch/launch/land all took as
	# long as the hang -- the snappiest parts of a jump felt sluggish and
	# the airborne part didn't read as a hang at all.
	_track(anim, rig_root, rig, "upper_leg_R", [[0.0, 0.0], [0.08, 18.0], [0.18, -10.0], [0.35, -30.0], [0.65, -30.0], [0.82, -10.0], [0.92, 18.0], [1.0, 0.0]])
	_track(anim, rig_root, rig, "upper_leg_L", [[0.0, 0.0], [0.08, 18.0], [0.18, -10.0], [0.35, -30.0], [0.65, -30.0], [0.82, -10.0], [0.92, 18.0], [1.0, 0.0]])
	_track(anim, rig_root, rig, "lower_leg_R", [[0.0, 0.0], [0.08, 55.0], [0.18, 0.0], [0.35, 60.0], [0.65, 40.0], [0.82, 20.0], [0.92, 55.0], [1.0, 0.0]])
	_track(anim, rig_root, rig, "lower_leg_L", [[0.0, 0.0], [0.08, 55.0], [0.18, 0.0], [0.35, 60.0], [0.65, 40.0], [0.82, 20.0], [0.92, 55.0], [1.0, 0.0]])
	_track(anim, rig_root, rig, "upper_arm_R", [[0.0, 10.0], [0.08, 25.0], [0.18, -55.0], [0.35, -45.0], [0.65, -35.0], [0.82, -20.0], [0.92, 15.0], [1.0, 10.0]])
	_track(anim, rig_root, rig, "upper_arm_L", [[0.0, -10.0], [0.08, -25.0], [0.18, 55.0], [0.35, 45.0], [0.65, 35.0], [0.82, 20.0], [0.92, -15.0], [1.0, -10.0]])
	_track(anim, rig_root, rig, "torso", [[0.0, 0.0], [0.08, 6.0], [0.18, -6.0], [0.35, -3.0], [0.65, -1.0], [0.82, 4.0], [0.92, 8.0], [1.0, 0.0]])
	return anim


func _build_slide(rig_root: Node2D, rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 1.2
	anim.loop_mode = Animation.LOOP_LINEAR
	# Drop into a low slide (front leg R extended far forward and nearly
	# straight, back leg L tucked sharply under), hold, then recover back
	# to standing. Previous version's torso only reclined to 18 degrees
	# and dropped the pelvis 26 units -- nowhere near enough to read as
	# "body near-horizontal, sliding along the ground"; it read as a
	# mid-air kick instead. A first attempt at fixing this pushed torso
	# recline all the way to 68 degrees, but since torso rotates about the
	# pelvis-torso joint, that much swung the head down past horizontal on
	# the SAME side as the tucked-up legs -- it read as a folded backbend/
	# cannonball tuck, not a body laid back over extended legs. 42 degrees
	# plus the much larger pelvis drop keeps the torso recognizably a
	# torso (shoulders still clearly above the hips) while still reading
	# as laid back low to the ground.
	_track(anim, rig_root, rig, "upper_leg_R", [[0.0, 0.0], [0.2, -70.0], [0.7, -70.0], [1.0, -12.0], [1.2, 0.0]])
	_track(anim, rig_root, rig, "lower_leg_R", [[0.0, 0.0], [0.2, 8.0], [0.7, 8.0], [1.0, 4.0], [1.2, 0.0]])
	_track(anim, rig_root, rig, "upper_leg_L", [[0.0, 0.0], [0.2, 52.0], [0.7, 52.0], [1.0, 16.0], [1.2, 0.0]])
	_track(anim, rig_root, rig, "lower_leg_L", [[0.0, 0.0], [0.2, 90.0], [0.7, 90.0], [1.0, 32.0], [1.2, 0.0]])
	_track(anim, rig_root, rig, "upper_arm_R", [[0.0, 0.0], [0.2, 25.0], [0.7, 25.0], [1.0, 8.0], [1.2, 0.0]])
	_track(anim, rig_root, rig, "upper_arm_L", [[0.0, 0.0], [0.2, 32.0], [0.7, 32.0], [1.0, 12.0], [1.2, 0.0]])
	_track(anim, rig_root, rig, "torso", [[0.0, 0.0], [0.2, 42.0], [0.7, 42.0], [1.0, 14.0], [1.2, 0.0]])
	# Drop the whole rig toward the ground so the pose reads as a low
	# sliding stance instead of a mid-air kick (rotation alone can't
	# convey "closer to the ground").
	_track_pelvis_drop(anim, rig_root, rig, [[0.0, 0.0], [0.2, 46.0], [0.7, 46.0], [1.0, 15.0], [1.2, 0.0]])
	return anim


func _build_punch_alt(rig_root: Node2D, rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 1.2
	anim.loop_mode = Animation.LOOP_LINEAR
	# Chamber (fists near chest) -> R punch extends -> recoil -> L punch
	# extends -> recoil -> chamber.
	_track(anim, rig_root, rig, "upper_arm_R", [[0.0, 12.0], [0.3, -75.0], [0.6, 12.0], [0.9, 12.0], [1.2, 12.0]])
	_track(anim, rig_root, rig, "lower_arm_R", [[0.0, 65.0], [0.3, -5.0], [0.6, 65.0], [0.9, 65.0], [1.2, 65.0]])
	_track(anim, rig_root, rig, "upper_arm_L", [[0.0, -12.0], [0.3, -12.0], [0.6, -12.0], [0.9, -75.0], [1.2, -12.0]])
	_track(anim, rig_root, rig, "lower_arm_L", [[0.0, -65.0], [0.3, -65.0], [0.6, -65.0], [0.9, 5.0], [1.2, -65.0]])
	_track(anim, rig_root, rig, "torso", [[0.0, 0.0], [0.3, -6.0], [0.6, 0.0], [0.9, -6.0], [1.2, 0.0]])
	return anim


func _build_slash_one_handed(rig_root: Node2D, rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 1.0
	anim.loop_mode = Animation.LOOP_LINEAR
	# Near (weapon) arm R: windup raised behind -> wide diagonal slash
	# forward -> follow-through -> recover to windup. Windup swings the
	# arm far enough back (positive, past ARM_BACK_THRESHOLD) to exercise
	# the near-arm-goes-behind-torso dynamic z-order case.
	_track(anim, rig_root, rig, "upper_arm_R", [[0.0, 60.0], [0.3, -75.0], [0.6, -20.0], [1.0, 60.0]])
	_track(anim, rig_root, rig, "lower_arm_R", [[0.0, 30.0], [0.3, -20.0], [0.6, 10.0], [1.0, 30.0]])
	# Far (off-hand) arm L: small relaxed counter-sway, out of the way.
	_track(anim, rig_root, rig, "upper_arm_L", [[0.0, -8.0], [0.3, 5.0], [0.6, -8.0], [1.0, -8.0]])
	_track(anim, rig_root, rig, "torso", [[0.0, 8.0], [0.3, -10.0], [0.6, -2.0], [1.0, 8.0]])
	return anim


func _build_slash_two_handed(rig_root: Node2D, rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 1.0
	anim.loop_mode = Animation.LOOP_LINEAR
	# Both hands on one grip: both arms raised overhead behind on the
	# windup (both past ARM_BACK_THRESHOLD -> both chains dip behind the
	# torso), then swing down-forward together (both past
	# ARM_FRONT_THRESHOLD -> the far arm chain pops in front of the torso
	# to reach the shared grip, the classic "limbs cross" case).
	_track(anim, rig_root, rig, "upper_arm_R", [[0.0, 55.0], [0.3, -60.0], [0.6, -15.0], [1.0, 55.0]])
	_track(anim, rig_root, rig, "lower_arm_R", [[0.0, 25.0], [0.3, -10.0], [0.6, 5.0], [1.0, 25.0]])
	_track(anim, rig_root, rig, "upper_arm_L", [[0.0, 38.0], [0.3, -50.0], [0.6, -10.0], [1.0, 38.0]])
	_track(anim, rig_root, rig, "lower_arm_L", [[0.0, -20.0], [0.3, 15.0], [0.6, -5.0], [1.0, -20.0]])
	_track(anim, rig_root, rig, "torso", [[0.0, 10.0], [0.3, -12.0], [0.6, -3.0], [1.0, 10.0]])
	return anim


func _play(anim_name: String) -> void:
	_male_player.play(anim_name)
	if _female_player:
		_female_player.play(anim_name)
	if _hud:
		_hud.text = (
			"Gameplay mesh rig POC -- anim: %s  (1-8 select, SPACE pause, F flip)"
			% anim_name
		)


func _process(delta: float) -> void:
	if _auto_cycle and not _paused:
		_timer += delta
		if _timer >= AUTO_CYCLE_SECONDS:
			_timer = 0.0
			_anim_index = (_anim_index + 1) % ANIM_NAMES.size()
			_play(ANIM_NAMES[_anim_index])
	for rig in _rigs:
		rig.update_dynamic_z_order()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var key: int = event.keycode
		if key >= KEY_1 and key <= KEY_8:
			_auto_cycle = false
			_anim_index = key - KEY_1
			_play(ANIM_NAMES[_anim_index])
		elif key == KEY_SPACE:
			_paused = not _paused
			_male_player.playback_speed = 0.0 if _paused else 1.0
			if _female_player:
				_female_player.playback_speed = 0.0 if _paused else 1.0
		elif key == KEY_F:
			_face_right = not _face_right
			for rig in _rigs:
				rig.set_face_right(_face_right)
