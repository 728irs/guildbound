extends Node2D
## Profile-view mesh-rig test. The Calibrated_TPose mannequin kit used by
## _mesh_rig_poc_demo.gd is drawn strictly front-facing (a T-pose
## calibration reference), so a true forward/back walking stride --
## which only reads correctly when the character faces sideways --
## swings each leg sideways into a scissor-split when rotated in that
## flat front view. That's an art-orientation limitation, not a
## mesh-system one: rotating a bone always moves it within the 2D
## screen plane, and only a side-facing silhouette puts "forward/back"
## inside that plane.
##
## This demo builds a throwaway placeholder profile-view mannequin
## (assets/_mesh_rig_poc/profile/, generated with PIL, NOT production
## art) using the exact same _mesh_rig_poc.gd builder and blend
## technique, just with a different manifest: front/back limb pairs
## share (almost) the same hip/shoulder joint instead of being spread
## left-right, matching how a real side view works. Most of the game
## will run in this profile orientation, so this is the one that needs
## to prove out a real walk cycle.
##
## Run directly: godot --path . scenes/_mesh_rig_poc_profile.tscn
## Keys: 1 = idle, 2 = walk, SPACE pauses/resumes.

const RigScript := preload("res://scripts/world/_mesh_rig_poc.gd")
const PROFILE_MANIFEST := "res://assets/_mesh_rig_poc/profile/rig_manifest_profile.json"

const ANIM_NAMES := ["idle", "walk"]

var _root: Node2D
var _rig: Node2D
var _player: AnimationPlayer
var _anim_index := 0
var _paused := false
var _auto_cycle := true
var _timer := 0.0
const AUTO_CYCLE_SECONDS := 3.6

var _camera: Camera2D
var _hud: Label


func _ready() -> void:
	var ground_anchor := Vector2(120, 222)

	_root = Node2D.new()
	_root.name = "rig_profile"
	_root.position = Vector2(0, 0) - ground_anchor
	add_child(_root)

	_rig = Node2D.new()
	_rig.name = "rig"
	_rig.set_script(RigScript)
	_root.add_child(_rig)
	_rig.build("profile", PROFILE_MANIFEST)

	_player = AnimationPlayer.new()
	_player.name = "AnimationPlayer"
	_root.add_child(_player)

	var library := AnimationLibrary.new()
	library.add_animation("idle", _build_idle_animation())
	library.add_animation("walk", _build_walk_animation())
	_player.add_animation_library("", library)

	_camera = Camera2D.new()
	_camera.position = Vector2(0, -90)
	_camera.zoom = Vector2(3.2, 3.2)
	add_child(_camera)

	_hud = Label.new()
	_hud.position = Vector2(-300, -260)
	add_child(_hud)

	_play(ANIM_NAMES[_anim_index])


func _track(anim: Animation, part_name: String, keys: Array) -> void:
	var track := anim.add_track(Animation.TYPE_VALUE)
	# AnimationPlayer.root_node defaults to its own parent ("..", here
	# _root), so track paths must be relative to _root, NOT to _player
	# itself -- using _player.get_path_to(...) here would compute a path
	# one level off and silently fail to resolve the track.
	var path := _root.get_path_to(_rig.bone(part_name))
	anim.track_set_path(track, "%s:rotation_degrees" % str(path))
	for kf in keys:
		anim.track_insert_key(track, kf[0], kf[1])


func _build_idle_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 2.4
	anim.loop_mode = Animation.LOOP_LINEAR

	_track(anim, "torso", [[0.0, 0.0], [1.2, -1.5], [2.4, 0.0]])
	_track(anim, "head", [[0.0, 0.0], [1.2, 1.0], [2.4, 0.0]])
	_track(anim, "upper_arm_L", [[0.0, 0.0], [1.2, 3.0], [2.4, 0.0]])
	_track(anim, "upper_arm_R", [[0.0, 0.0], [1.2, -2.0], [2.4, 0.0]])
	return anim


func _build_walk_animation() -> Animation:
	var anim := Animation.new()
	anim.length = 1.0
	anim.loop_mode = Animation.LOOP_LINEAR

	# upper_leg_L is the near/front leg, upper_leg_R the far/back leg
	# (see rig_manifest_profile.json). A real forward/back stride --
	# positive rotation swings the leg forward (+x, the direction the
	# character faces), negative swings it back. The far leg is the
	# same shape phase-shifted half a cycle. Knee bends during the
	# swing (airborne) half for ground clearance; stays near-straight
	# during the stance (planted) half.
	_track(anim, "upper_leg_L", [
		[0.0, 26.0], [0.25, 0.0], [0.5, -26.0], [0.75, 0.0], [1.0, 26.0],
	])
	_track(anim, "lower_leg_L", [
		[0.0, 0.0], [0.25, 0.0], [0.5, -10.0], [0.75, -40.0], [1.0, 0.0],
	])
	_track(anim, "upper_leg_R", [
		[0.0, -26.0], [0.25, 0.0], [0.5, 26.0], [0.75, 0.0], [1.0, -26.0],
	])
	_track(anim, "lower_leg_R", [
		[0.0, -10.0], [0.25, -40.0], [0.5, 0.0], [0.75, 0.0], [1.0, -10.0],
	])

	# Arms counter-swing the opposite-side leg (natural gait: forward
	# leg pairs with the opposite-side arm swinging back).
	_track(anim, "upper_arm_L", [
		[0.0, -18.0], [0.25, 0.0], [0.5, 18.0], [0.75, 0.0], [1.0, -18.0],
	])
	_track(anim, "upper_arm_R", [
		[0.0, 18.0], [0.25, 0.0], [0.5, -18.0], [0.75, 0.0], [1.0, 18.0],
	])
	_track(anim, "lower_arm_L", [
		[0.0, 10.0], [0.25, 20.0], [0.5, 10.0], [0.75, 0.0], [1.0, 10.0],
	])
	_track(anim, "lower_arm_R", [
		[0.0, 10.0], [0.25, 0.0], [0.5, 10.0], [0.75, 20.0], [1.0, 10.0],
	])

	_track(anim, "torso", [
		[0.0, -2.0], [0.25, 0.0], [0.5, 2.0], [0.75, 0.0], [1.0, -2.0],
	])
	return anim


func _play(anim_name: String) -> void:
	_player.play(anim_name)
	if _hud:
		_hud.text = "Profile mesh rig POC -- anim: %s  (1=idle, 2=walk, SPACE pauses)" % anim_name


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
			_player.playback_active = not _paused
