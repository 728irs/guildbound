extends Node2D
## Interactive/capture demo for the full-body mesh-deformation rig
## (see _mesh_rig_poc.gd). Builds a male and a female mannequin side by
## side and plays real keyframed idle/walk animations through an
## AnimationPlayer, instead of snapping between static test poses like
## the single-joint waist demo did. Standalone scene, not wired into the
## real game.
##
## Run directly: godot --path . scenes/_mesh_rig_poc.tscn
## Keys: 1 = idle, 2 = walk, SPACE pauses/resumes.

const RigScript := preload("res://scripts/world/_mesh_rig_poc.gd")

## The T-pose has arms spread straight out to the sides; a resting/walking
## stance needs them brought down first. upper_arm_L's rest orientation
## points away from the body in +x, upper_arm_R in -x, so they get
## opposite-signed 90-degree base rotations to hang down, then a small
## elbow bend. Everything else (legs, torso, head) starts at its T-pose
## rotation (already close to a natural standing pose).
const BASE_POSE := {
	"upper_arm_L": 90.0, "lower_arm_L": -20.0,
	"upper_arm_R": -90.0, "lower_arm_R": 20.0,
}

const ANIM_NAMES := ["idle", "walk"]

var _male: Node2D
var _female: Node2D
var _male_player: AnimationPlayer
var _female_player: AnimationPlayer
var _anim_index := 0
var _paused := false
var _auto_cycle := true
var _timer := 0.0
const AUTO_CYCLE_SECONDS := 3.6

var _camera: Camera2D
var _hud: Label


func _ready() -> void:
	var ground_anchor := Vector2(120, 220)

	_male = _spawn_rig("male", Vector2(-70, 0) - ground_anchor)
	_female = _spawn_rig("female", Vector2(70, 0) - ground_anchor)

	_male_player = _build_player(_male)
	_female_player = _build_player(_female)

	_camera = Camera2D.new()
	_camera.position = Vector2(0, -90)
	_camera.zoom = Vector2(2.6, 2.6)
	add_child(_camera)

	_hud = Label.new()
	_hud.position = Vector2(-300, -260)
	add_child(_hud)

	_play(ANIM_NAMES[_anim_index])


func _spawn_rig(gender: String, root_position: Vector2) -> Node2D:
	var root := Node2D.new()
	root.name = "rig_%s" % gender
	root.position = root_position
	add_child(root)

	var rig := Node2D.new()
	rig.set_script(RigScript)
	root.add_child(rig)
	rig.build(gender)
	rig.apply_pose(BASE_POSE)
	return rig


func _build_player(rig: Node2D) -> AnimationPlayer:
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	rig.get_parent().add_child(player)
	player.root_node = player.get_path_to(rig.get_parent())

	var library := AnimationLibrary.new()
	library.add_animation("idle", _build_idle_animation(rig))
	library.add_animation("walk", _build_walk_animation(rig))
	player.add_animation_library("", library)
	return player


func _track(anim: Animation, rig: Node2D, part_name: String, keys: Array) -> void:
	var track := anim.add_track(Animation.TYPE_VALUE)
	var path := rig.get_parent().get_path_to(rig.bone(part_name))
	anim.track_set_path(track, "%s:rotation_degrees" % str(path))
	for kf in keys:
		anim.track_insert_key(track, kf[0], kf[1])


func _build_idle_animation(rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 2.4
	anim.loop_mode = Animation.LOOP_LINEAR

	_track(anim, rig, "torso", [[0.0, 0.0], [1.2, -2.0], [2.4, 0.0]])
	_track(anim, rig, "head", [[0.0, 0.0], [1.2, 1.5], [2.4, 0.0]])
	_track(anim, rig, "upper_arm_L", [
		[0.0, BASE_POSE["upper_arm_L"]],
		[1.2, BASE_POSE["upper_arm_L"] + 3.0],
		[2.4, BASE_POSE["upper_arm_L"]],
	])
	_track(anim, rig, "upper_arm_R", [
		[0.0, BASE_POSE["upper_arm_R"]],
		[1.2, BASE_POSE["upper_arm_R"] - 3.0],
		[2.4, BASE_POSE["upper_arm_R"]],
	])
	return anim


func _build_walk_animation(rig: Node2D) -> Animation:
	var anim := Animation.new()
	anim.length = 1.0
	anim.loop_mode = Animation.LOOP_LINEAR

	# This mannequin kit is drawn strictly front-facing (a T-pose
	# calibration reference, not a side-profile sprite), so a full
	# forward/back walking stride -- which only reads correctly in
	# profile -- would swing each leg sideways into a scissor-split
	# when rotated in this flat front view. Keeping the amplitude modest
	# gives a front-facing "marching in place" motion instead, which
	# still meaningfully exercises the hip/knee/shoulder mesh joints
	# without that visual artifact. A true platformer walk cycle would
	# need profile or 3/4-view art, a separate art decision from
	# whether the mesh-deformation technique itself works.
	_track(anim, rig, "upper_leg_R", [
		[0.0, -12.0], [0.25, 0.0], [0.5, 12.0], [0.75, 0.0], [1.0, -12.0],
	])
	_track(anim, rig, "lower_leg_R", [
		[0.0, 0.0], [0.25, 0.0], [0.5, 8.0], [0.75, 22.0], [1.0, 0.0],
	])
	_track(anim, rig, "upper_leg_L", [
		[0.0, 12.0], [0.25, 0.0], [0.5, -12.0], [0.75, 0.0], [1.0, 12.0],
	])
	_track(anim, rig, "lower_leg_L", [
		[0.0, 8.0], [0.25, 22.0], [0.5, 0.0], [0.75, 0.0], [1.0, 8.0],
	])

	# Arms counter-swing opposite-side legs (left arm forward with right
	# leg forward), smaller amplitude, layered on the BASE_POSE hang-down
	# angle rather than replacing it.
	var base_l: float = BASE_POSE["upper_arm_L"]
	var base_r: float = BASE_POSE["upper_arm_R"]
	_track(anim, rig, "upper_arm_L", [
		[0.0, base_l - 10.0], [0.25, base_l], [0.5, base_l + 10.0],
		[0.75, base_l], [1.0, base_l - 10.0],
	])
	_track(anim, rig, "upper_arm_R", [
		[0.0, base_r + 10.0], [0.25, base_r], [0.5, base_r - 10.0],
		[0.75, base_r], [1.0, base_r + 10.0],
	])

	_track(anim, rig, "torso", [
		[0.0, -2.0], [0.25, 0.0], [0.5, 2.0], [0.75, 0.0], [1.0, -2.0],
	])
	return anim


func _play(anim_name: String) -> void:
	_male_player.play(anim_name)
	_female_player.play(anim_name)
	if _hud:
		_hud.text = "Mesh rig POC -- anim: %s  (1=idle, 2=walk, SPACE pauses)" % anim_name


func _process(delta: float) -> void:
	if _auto_cycle:
		_timer += delta
		if _timer >= AUTO_CYCLE_SECONDS:
			_timer = 0.0
			_anim_index = (_anim_index + 1) % ANIM_NAMES.size()
			_play(ANIM_NAMES[_anim_index])


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_1:
			_anim_index = 0
			_play(ANIM_NAMES[_anim_index])
		KEY_2:
			_anim_index = 1
			_play(ANIM_NAMES[_anim_index])
		KEY_SPACE:
			_paused = not _paused
			_male_player.playback_active = not _paused
			_female_player.playback_active = not _paused
