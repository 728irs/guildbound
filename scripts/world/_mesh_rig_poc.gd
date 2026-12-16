extends Node2D
## Full-body mesh-deformation rig test -- isolated experiment, NOT part of
## the real game. Lives only on the claude/mesh-rig-poc branch.
##
## Extends the single-joint waist test (torso/pelvis, see git history on
## this branch) to the whole Calibrated_TPose mannequin kit (pulled from
## claude/mannequin-rig-poc's assets/_mannequin_rig_poc/, including its
## already seam-fixed male/female torso+pelvis art): every part gets its
## own Bone2D and its own weighted Polygon2D mesh built from that part's
## own texture, instead of one flattened composite image.
##
## Blend rule (generalizes the validated torso/pelvis result): a part's
## mesh is 100% weighted to its own bone except in a band near its
## PROXIMAL joint (where it attaches to its parent), where weight blends
## linearly toward the parent's bone -- 0.5/0.5 exactly at the joint,
## ramping to 100% own bone a few pixels into the part's own body. Each
## part only blends toward its own parent; a parent's mesh is not pulled
## by its children (mirrors how, in the waist test, pelvis stayed 100%
## rigid while torso alone blended toward it).

const MANIFEST_PATH := "res://assets/_mesh_rig_poc/rig_manifest.json"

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
const ROOT_PART := "pelvis"

const BUILD_ORDER := [
	"pelvis", "upper_leg_L", "upper_leg_R", "lower_leg_L", "lower_leg_R",
	"foot_L", "foot_R", "torso", "upper_arm_L", "upper_arm_R",
	"lower_arm_L", "lower_arm_R", "hand_L", "hand_R", "head",
]

## Half-width (canvas px) of the blend band around each part's proximal
## joint. Hand-picked from the overlap-cap sizes visible in the art;
## approximate, same spirit as the waist test's BLEND_TOP/BLEND_BOTTOM.
const BLEND_RADIUS := {
	"torso": 17.0, "head": 8.0,
	"upper_leg_L": 12.0, "upper_leg_R": 12.0,
	"lower_leg_L": 9.0, "lower_leg_R": 9.0,
	"foot_L": 7.0, "foot_R": 7.0,
	"upper_arm_L": 10.0, "upper_arm_R": 10.0,
	"lower_arm_L": 8.0, "lower_arm_R": 8.0,
	"hand_L": 6.0, "hand_R": 6.0,
}

## Target cell size (canvas px) for each part's mesh grid.
const CELL_SIZE := 6.0

var skeleton: Skeleton2D
var _bones: Dictionary = {}   # part name -> Bone2D
var _manifest: Dictionary = {}
var _asset_root: String = ""

static var _manifest_cache: Dictionary = {}   # manifest path -> parsed Dictionary


static func _load_manifest(manifest_path: String) -> Dictionary:
	if not _manifest_cache.has(manifest_path):
		var f := FileAccess.open(manifest_path, FileAccess.READ)
		_manifest_cache[manifest_path] = JSON.parse_string(f.get_as_text())
	return _manifest_cache[manifest_path]


## `manifest_path` defaults to the real mannequin kit's manifest; pass a
## different one (e.g. a profile-view placeholder manifest) to build a
## differently-posed/oriented rig with the same part topology.
func build(gender: String, manifest_path: String = MANIFEST_PATH) -> void:
	_manifest = _load_manifest(manifest_path)
	_asset_root = manifest_path.get_base_dir()
	var scale_factor: float = 1.0 / float(_manifest["source_scale"])
	var parts: Dictionary = _manifest["characters"][gender]["parts"]
	var draw_order: Array = _manifest["characters"][gender]["draw_order"]

	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)

	for part_name in BUILD_ORDER:
		var p: Dictionary = parts[part_name]
		var rest_joint: Array = p["rest_joint"]
		var bone := Bone2D.new()
		bone.name = "%s_bone" % part_name
		if part_name == ROOT_PART:
			skeleton.add_child(bone)
			bone.position = Vector2(rest_joint[0], rest_joint[1])
		else:
			var parent_name: String = PARENT[part_name]
			var parent_rest_joint: Array = parts[parent_name]["rest_joint"]
			_bones[parent_name].add_child(bone)
			bone.position = Vector2(
				rest_joint[0] - parent_rest_joint[0],
				rest_joint[1] - parent_rest_joint[1]
			)
		bone.rest = bone.transform
		_bones[part_name] = bone

	for part_name in BUILD_ORDER:
		_build_part_mesh(part_name, parts[part_name], scale_factor, draw_order)


func _build_part_mesh(part_name: String, p: Dictionary, scale_factor: float, draw_order: Array) -> void:
	var source_rect: Array = p["source_rect"]
	var rest_top_left: Array = p["rest_top_left"]
	var tex_w: float = source_rect[2]
	var tex_h: float = source_rect[3]
	var canvas_w: float = tex_w * scale_factor
	var canvas_h: float = tex_h * scale_factor

	var cols: int = clampi(roundi(canvas_w / CELL_SIZE), 1, 14)
	var rows: int = clampi(roundi(canvas_h / CELL_SIZE), 1, 14)

	var has_parent: bool = part_name != ROOT_PART
	var parent_name: String = PARENT.get(part_name, "")
	var rest_joint: Array = p["rest_joint"]
	# Which canvas axis the limb runs along at this joint -- whichever of
	# the part's own width/height is larger (a limb capsule is elongated
	# along its own length). Works for both the front-facing manifest
	# (arms horizontal -> x) and a profile manifest (arms hang down -> y)
	# with no per-pose-type hardcoding.
	var axis: String = "x" if canvas_w > canvas_h else "y"
	var radius: float = BLEND_RADIUS.get(part_name, 10.0)
	var joint_axis_val: float = rest_joint[0] if axis == "x" else rest_joint[1]
	var center_axis_val: float = (
		(rest_top_left[0] + canvas_w * 0.5) if axis == "x"
		else (rest_top_left[1] + canvas_h * 0.5)
	)
	var direction_sign: float = 1.0 if center_axis_val >= joint_axis_val else -1.0

	var polygon := Polygon2D.new()
	polygon.name = "mesh_%s" % part_name
	polygon.texture = load("%s/%s" % [_asset_root, p["file"]])
	polygon.z_as_relative = false
	polygon.z_index = draw_order.find(part_name)
	add_child(polygon)

	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var own_weights := PackedFloat32Array()
	var parent_weights := PackedFloat32Array()

	for row in range(rows + 1):
		var v: float = float(row) / rows
		var canvas_y: float = lerp(rest_top_left[1], rest_top_left[1] + canvas_h, v)
		for col in range(cols + 1):
			var u: float = float(col) / cols
			var canvas_x: float = lerp(rest_top_left[0], rest_top_left[0] + canvas_w, u)
			points.append(Vector2(canvas_x, canvas_y))
			uvs.append(Vector2(u * tex_w, v * tex_h))

			if has_parent:
				var axis_val: float = canvas_x if axis == "x" else canvas_y
				var d: float = (axis_val - joint_axis_val) * direction_sign
				var own_w: float = clampf(0.5 + 0.5 * d / radius, 0.0, 1.0)
				own_weights.append(own_w)
				parent_weights.append(1.0 - own_w)

	var faces: Array = []
	var stride := cols + 1
	for row in range(rows):
		for col in range(cols):
			var i0 := row * stride + col
			var i1 := i0 + 1
			var i2 := i0 + stride
			var i3 := i2 + 1
			faces.append(PackedInt32Array([i0, i2, i1]))
			faces.append(PackedInt32Array([i1, i2, i3]))

	polygon.polygon = points
	polygon.uv = uvs
	polygon.polygons = faces
	polygon.skeleton = polygon.get_path_to(skeleton)

	if has_parent:
		polygon.bones = [
			polygon.get_path_to(_bones[part_name]), own_weights,
			polygon.get_path_to(_bones[parent_name]), parent_weights,
		]
	else:
		var all_ones := PackedFloat32Array()
		all_ones.resize(points.size())
		all_ones.fill(1.0)
		polygon.bones = [polygon.get_path_to(_bones[part_name]), all_ones]


## The Bone2D whose rotation_degrees poses that joint (and everything
## distal to it). Valid names: pelvis, torso, head, upper_arm_L/R,
## lower_arm_L/R, hand_L/R, upper_leg_L/R, lower_leg_L/R, foot_L/R.
func bone(name: String) -> Bone2D:
	return _bones[name]


func apply_pose(rotations: Dictionary) -> void:
	for part_name in rotations:
		_bones[part_name].rotation_degrees = rotations[part_name]


func reset_pose() -> void:
	for part_name in _bones:
		_bones[part_name].rotation_degrees = 0.0
