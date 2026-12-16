extends Node2D
## Interactive/capture demo for the mannequin-rig POC (see
## _mannequin_rig_poc.gd). Builds a male and a female rig side by side,
## drives BOTH with the exact same pose dictionary each frame (proving
## "one animation, many skins" against real art), and attaches a plain
## placeholder weapon sprite at each rig's right-hand grip (proving
## weapon attachment is independent of the body sprite).
##
## Standalone scene, same pattern as visual_scale_test.gd -- not
## run/main_scene, does not touch CombatBody2D/CharacterVisual/the real
## frame-animation skins. Run directly:
##   godot --path . scenes/_mannequin_rig_poc.tscn
## Keys: 1=rest(T-pose) 2=walk-sweep 3=extreme stress-test, SPACE pauses
## auto-cycling. With no input (headless capture), auto-cycles through
## all three on a timer so --write-movie captures the full range.

const RigScript := preload("res://scripts/world/_mannequin_rig_poc.gd")

## Test pose dictionaries, in Godot's rotation_degrees convention
## (positive = clockwise with Godot's y-down 2D axes). Signs chosen by
## visual inspection, NOT copied from sim_rig.py's PIL-convention values
## (PIL rotates counter-clockwise for positive angles -- the opposite
## sign convention).
const POSES := {
	"rest": {},
	"walk": {
		"upper_arm_L": -60.0, "lower_arm_L": -70.0, "hand_L": 20.0,
		"upper_arm_R": 45.0, "lower_arm_R": 80.0, "hand_R": -25.0,
		"upper_leg_L": -25.0, "lower_leg_L": 40.0, "foot_L": -15.0,
		"upper_leg_R": 20.0, "lower_leg_R": -55.0, "foot_R": 20.0,
	},
	# Torso joint is the pelvis->torso pivot -- the exact seam the waist
	# patch targets. Rotating it alone (no limb motion) isolates the
	# waist seam from everything else while bending both directions.
	"bend_forward": {"torso": -35.0},
	"bend_back": {"torso": 35.0},
	"extreme": {
		"torso": -20.0,
		"upper_arm_L": -150.0, "lower_arm_L": -130.0, "hand_L": 60.0,
		"upper_arm_R": 150.0, "lower_arm_R": 140.0, "hand_R": -70.0,
		"upper_leg_L": -80.0, "lower_leg_L": 120.0, "foot_L": -45.0,
		"upper_leg_R": 85.0, "lower_leg_R": -130.0, "foot_R": 50.0,
	},
}
const POSE_ORDER := ["rest", "walk", "bend_forward", "bend_back", "extreme"]

var _rigs: Array = []   # Array[Node2D] wrapping each built rig root
var _weapons: Array = []
var _pose_index := 0
var _auto_cycle := true
var _timer := 0.0
const AUTO_CYCLE_SECONDS := 1.6

var _camera: Camera2D
var _hud: Label


## rig_manifest.json's rest_joint/rest_top_left values live in a 240x240
## "reference_canvas" space, with the pelvis (rig root) at local
## (120, 151) inside it -- not centered on (0, 0). Offsets below convert
## that into world positions so the two mannequins sit side by side,
## vertically centered on the camera.
const PELVIS_LOCAL := Vector2(120, 151)

func _ready() -> void:
	_build_rig("male", Vector2(-150, 19) - PELVIS_LOCAL)
	_build_rig("female", Vector2(150, 19) - PELVIS_LOCAL)

	_camera = Camera2D.new()
	_camera.position = Vector2(0, 0)
	_camera.zoom = Vector2(2.5, 2.5)
	add_child(_camera)

	_hud = Label.new()
	_hud.position = Vector2(-300, -260)
	add_child(_hud)

	_apply_pose(POSE_ORDER[_pose_index])


func _build_rig(gender: String, offset: Vector2) -> void:
	var root := Node2D.new()
	root.name = "rig_%s" % gender
	root.position = offset
	add_child(root)

	var rig := Node2D.new()
	rig.set_script(RigScript)
	root.add_child(rig)
	rig.build(gender)
	_rigs.append(rig)

	# Placeholder weapon: a plain colored rect, grip-anchored at the hand,
	# never aliased to a real weapon asset -- the point is to prove the
	# attachment point moves/rotates correctly with the hand, independent
	# of the body sprite.
	var weapon := ColorRect.new()
	weapon.size = Vector2(6, 40)
	weapon.position = Vector2(-3, -34)
	weapon.color = Color(0.75, 0.1, 0.1)
	# Draw on top of every body part regardless of the hand's own
	# z-index (see _mannequin_rig_poc.gd's draw_order note).
	weapon.z_as_relative = false
	weapon.z_index = 100
	rig.weapon_grip("R").add_child(weapon)
	_weapons.append(weapon)


func _apply_pose(pose_name: String) -> void:
	for rig in _rigs:
		rig.reset_pose()
		rig.apply_pose(POSES[pose_name])
	if _hud:
		_hud.text = "Mannequin rig POC -- pose: %s  (1/2/3 to pick, SPACE toggles auto-cycle)" % pose_name


func _process(delta: float) -> void:
	if _auto_cycle:
		_timer += delta
		if _timer >= AUTO_CYCLE_SECONDS:
			_timer = 0.0
			_pose_index = (_pose_index + 1) % POSE_ORDER.size()
			_apply_pose(POSE_ORDER[_pose_index])


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	match event.keycode:
		KEY_1:
			_auto_cycle = false
			_pose_index = 0
			_apply_pose(POSE_ORDER[_pose_index])
		KEY_2:
			_auto_cycle = false
			_pose_index = 1
			_apply_pose(POSE_ORDER[_pose_index])
		KEY_3:
			_auto_cycle = false
			_pose_index = 2
			_apply_pose(POSE_ORDER[_pose_index])
		KEY_SPACE:
			_auto_cycle = not _auto_cycle
			_timer = 0.0
