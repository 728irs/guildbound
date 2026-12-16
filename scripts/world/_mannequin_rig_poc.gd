extends Node2D
## Third skeletal-rig attempt -- isolated experiment, NOT part of the real
## game. See DESIGN.md's Resolved log for why the first two attempts
## (scripts/experimental/ Skeleton2D rig, and the claude/skeleton-rig-poc
## branch's flattened-cutout rig) were rejected: both had nothing drawn
## for what's hidden behind a limb once it rotates away from its single
## source pose, producing hard transparent gaps at larger rotations.
##
## This attempt uses assets/_mannequin_rig_poc/ -- a T-pose, per-limb
## mannequin kit with every joint end drawn as a rounded, overlapping cap
## (shoulder/elbow/wrist/hip/knee/ankle), cut from one shared coordinate
## space at one shared scale (see rig_manifest.json), so rotating a joint
## reveals more of that same drawn cap instead of empty canvas. Builds a
## plain Node2D parent/child pivot hierarchy (not Skeleton2D/Bone2D --
## no IK need, and real Skeleton2D errors under headless rendering).
##
## Usage: instance this scene/script per character, call build(gender),
## then drive the pose by setting rotation_degrees on the Node2D returned
## by joint(name) -- Godot's own scene-tree transform composition handles
## parent/child propagation, so one set of rotation values drives both
## the male and female rig identically (DESIGN.md: "reusable animations
## across both mannequins").

const MANIFEST_PATH := "res://assets/_mannequin_rig_poc/rig_manifest.json"

## Anatomical parent for each part; inferred from rig_manifest.json's
## rest_joint/rest_child chains (see scratch notes -- every single-child
## chain's rest_child exactly matches its child's rest_joint).
const PARENT := {
	"torso": "pelvis",
	"upper_leg_L": "pelvis", "upper_leg_R": "pelvis",
	"lower_leg_L": "upper_leg_L", "lower_leg_R": "upper_leg_R",
	"foot_L": "lower_leg_L", "foot_R": "lower_leg_R",
	"upper_arm_L": "torso", "upper_arm_R": "torso",
	"lower_arm_L": "upper_arm_L", "lower_arm_R": "upper_arm_R",
	"hand_L": "lower_arm_L", "hand_R": "lower_arm_R",
	"head": "torso",
}
## pelvis is the root and has no entry above.
const ROOT_PART := "pelvis"

const BUILD_ORDER := [
	"pelvis", "upper_leg_L", "upper_leg_R", "lower_leg_L", "lower_leg_R",
	"foot_L", "foot_R", "torso", "upper_arm_L", "upper_arm_R",
	"lower_arm_L", "lower_arm_R", "hand_L", "hand_R", "head",
]

var _manifest: Dictionary = {}
var _joints: Dictionary = {}   # part name -> Node2D
var _weapon_grip: Dictionary = {}   # "L"/"R" -> Node2D (child of the hand joint)

static var _manifest_cache: Dictionary = {}


static func _load_manifest() -> Dictionary:
	if _manifest_cache.is_empty():
		var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
		var parsed = JSON.parse_string(f.get_as_text())
		_manifest_cache = parsed
	return _manifest_cache


## Builds the rig for `gender` ("male" or "female") as children of this
## node. Call once per instance.
func build(gender: String) -> void:
	_manifest = _load_manifest()
	var scale_factor: float = 1.0 / float(_manifest["source_scale"])
	var parts: Dictionary = _manifest["characters"][gender]["parts"]
	var draw_order: Array = _manifest["characters"][gender]["draw_order"]

	for part_name in BUILD_ORDER:
		var p: Dictionary = parts[part_name]
		var rest_joint: Array = p["rest_joint"]
		var joint := Node2D.new()
		joint.name = "joint_%s" % part_name

		var parent_node: Node2D
		if part_name == ROOT_PART:
			parent_node = self
			joint.position = Vector2(rest_joint[0], rest_joint[1])
		else:
			var parent_name: String = PARENT[part_name]
			parent_node = _joints[parent_name]
			var parent_rest_joint: Array = parts[parent_name]["rest_joint"]
			joint.position = Vector2(rest_joint[0] - parent_rest_joint[0], rest_joint[1] - parent_rest_joint[1])
		parent_node.add_child(joint)
		_joints[part_name] = joint

		var sprite := Sprite2D.new()
		sprite.name = "sprite_%s" % part_name
		sprite.texture = load("res://assets/_mannequin_rig_poc/%s" % p["file"])
		sprite.centered = false
		var local_pivot: Array = p["local_pivot"]
		sprite.position = Vector2(-local_pivot[0] * scale_factor, -local_pivot[1] * scale_factor)
		sprite.scale = Vector2(scale_factor, scale_factor)
		# Scene-tree nesting order (parent/child chains of uneven depth)
		# does not match rig_manifest.json's intended front-to-back
		# layering, so z-index is set explicitly and made absolute
		# (ignoring ancestor z-index) to follow draw_order exactly.
		sprite.z_as_relative = false
		sprite.z_index = draw_order.find(part_name)
		joint.add_child(sprite)

	for side in ["L", "R"]:
		var grip := Node2D.new()
		grip.name = "weapon_grip_%s" % side
		_joints["hand_%s" % side].add_child(grip)
		_weapon_grip[side] = grip


## The Node2D whose rotation_degrees drives that joint (and everything
## distal to it). Valid names: pelvis, torso, head, upper_arm_L/R,
## lower_arm_L/R, hand_L/R, upper_leg_L/R, lower_leg_L/R, foot_L/R.
func joint(name: String) -> Node2D:
	return _joints[name]


## Attachment point for a weapon sprite at the given hand ("L"/"R") --
## independent of the hand's own sprite, so a weapon can be swapped or
## hidden without touching the body rig.
func weapon_grip(side: String) -> Node2D:
	return _weapon_grip[side]


## Applies a dictionary of {joint_name: degrees} to this rig; joints not
## present keep their current rotation. Degrees are relative to the rest
## pose (T-pose), matching sim_rig.py's convention during calibration.
func apply_pose(rotations: Dictionary) -> void:
	for part_name in rotations:
		_joints[part_name].rotation_degrees = rotations[part_name]


func reset_pose() -> void:
	for part_name in _joints:
		_joints[part_name].rotation_degrees = 0.0
