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

## Maps each of the 15 canonical skeleton bones to its joint-label name in
## the manifest's top-level "rest_joints" dict (shared, identically-valued,
## across every skin manifest seen so far -- verified against both the
## segmented gameplay/Ren manifests and the continuous-mesh manifest).
## Lets build() construct the skeleton purely from rest_joints, independent
## of whichever subset of parts a given skin's "parts" dict happens to
## texture -- a continuous-mesh skin that only ships one "leg_R" texture
## (no separate "upper_leg_R"/"lower_leg_R" parts) still gets both bones.
const BONE_JOINT := {
	"pelvis": "pelvis", "torso": "torso", "head": "head",
	"upper_arm_L": "shoulder_L", "lower_arm_L": "elbow_L", "hand_L": "wrist_L",
	"upper_arm_R": "shoulder_R", "lower_arm_R": "elbow_R", "hand_R": "wrist_R",
	"upper_leg_L": "hip_L", "lower_leg_L": "knee_L", "foot_L": "ankle_L",
	"upper_leg_R": "hip_R", "lower_leg_R": "knee_R", "foot_R": "ankle_R",
}
## Inverse of BONE_JOINT -- which existing skeleton bone a manifest joint
## label refers to. Used to resolve a continuous-mesh part's own "bones"
## list (joint labels, per the illustrative naming the art was calibrated
## against) to the real Bone2D nodes to skin its mesh to.
const JOINT_BONE := {
	"pelvis": "pelvis", "torso": "torso", "head": "head",
	"shoulder_L": "upper_arm_L", "elbow_L": "lower_arm_L", "wrist_L": "hand_L",
	"shoulder_R": "upper_arm_R", "elbow_R": "lower_arm_R", "wrist_R": "hand_R",
	"hip_L": "upper_leg_L", "knee_L": "lower_leg_L", "ankle_L": "foot_L",
	"hip_R": "upper_leg_R", "knee_R": "lower_leg_R", "ankle_R": "foot_R",
}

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
	# Continuous multi-bone parts (single mesh spanning two real skeleton
	# bones -- see _assign_continuous_bones): half-width of the blend band
	# around the embedded elbow/knee/waist point. Starting guesses based on
	# each texture's own size; tune visually against elbow/knee deformation.
	"arm_L": 10.0, "arm_R": 10.0,
	"leg_L": 13.0, "leg_R": 13.0,
	"body": 16.0,
}

## Target cell size (canvas px) for each part's mesh grid.
const CELL_SIZE := 6.0

## Parts to build 100% rigid to their own bone, with NO parent-blend band
## at all (overrides BLEND_RADIUS). Set before calling build(). Intended
## for head/hands/feet, where a soft blend toward the parent would distort
## a silhouette that needs to stay crisp. Leaving this empty (the default)
## reproduces the original all-parts-blend behavior unchanged, so existing
## front-facing/placeholder-profile demos are unaffected.
var rigid_parts: Array = []

var skeleton: Skeleton2D
var _bones: Dictionary = {}      # part name -> Bone2D
var _polygons: Dictionary = {}   # part name -> Polygon2D
var _base_z: Dictionary = {}     # part name -> float (draw_order index)
var _manifest: Dictionary = {}
var _asset_root: String = ""

static var _manifest_cache: Dictionary = {}   # manifest path -> parsed Dictionary

## Limb chains for dynamic draw-order purposes: whole chain moves together
## in z when the chain's root (shoulder/hip) bone swings past a threshold,
## simulating a limb crossing in front of / behind the torso. Sign of
## "forward" is per-part (FORWARD_SIGN) since rest-pose bone orientation
## differs between the near (R) and far (L) side rigs.
const CHAINS := {
	"arm_L": ["upper_arm_L", "lower_arm_L", "hand_L"],
	"arm_R": ["upper_arm_R", "lower_arm_R", "hand_R"],
	"leg_L": ["upper_leg_L", "lower_leg_L", "foot_L"],
	"leg_R": ["upper_leg_R", "lower_leg_R", "foot_R"],
}
const CHAIN_ROOT := {
	"arm_L": "upper_arm_L", "arm_R": "upper_arm_R",
	"leg_L": "upper_leg_L", "leg_R": "upper_leg_R",
}
## Multiplies a chain root's rotation_degrees so that a positive result
## always means "swung toward the front" regardless of which side of the
## rig the part sits on. Calibrated empirically against the gameplay-view
## manifest's rest pose (rendered single-joint-rotation test frames and
## compared resulting hand/foot world position against rest): for every
## joint on both the near (R) and far (L) side, NEGATIVE rotation_degrees
## swings the limb toward +x (forward) and POSITIVE swings it toward -x
## (backward) -- a direct consequence of all four limb roots hanging
## nearly straight down/forward in this manifest's rest pose, so a small
## rotation of any of them moves its tip the same way regardless of side.
## Do not assume this generalizes to a different manifest's rest pose.
const FORWARD_SIGN := {
	"upper_arm_L": -1.0, "upper_arm_R": -1.0,
	"upper_leg_L": -1.0, "upper_leg_R": -1.0,
}
const ARM_BACK_THRESHOLD := -35.0
const ARM_FRONT_THRESHOLD := 35.0
const LEG_FRONT_THRESHOLD := 20.0
const LEG_BACK_THRESHOLD := -20.0
## Minimum (forward_L - forward_R) separation required before the legs are
## treated as scissored past each other (walk/run gait, where the legs
## move opposite directions). Without this, a pose where both legs swing
## the SAME way by a large amount -- e.g. both tucking up together in a
## jump -- would still cross LEG_FRONT_THRESHOLD/LEG_BACK_THRESHOLD on
## their own and make the far leg pop in front of the near leg for no
## reason, even though nothing is actually crossing.
const LEG_SCISSOR_MARGIN := 25.0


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
	var char_data: Dictionary = _manifest["characters"][gender]
	var parts: Dictionary = char_data["parts"]
	var draw_order: Array = char_data["draw_order"]
	var rest_joints: Dictionary = char_data["rest_joints"]

	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)

	# The skeleton's bone hierarchy is always the full canonical 15-joint
	# topology, built from rest_joints -- independent of which parts a
	# skin's own manifest happens to provide textures for. A continuous
	# mesh skin (one "leg_R" texture spanning hip-to-ankle, no separate
	# "upper_leg_R"/"lower_leg_R" parts) still poses through both bones;
	# see _assign_continuous_bones.
	var build_order: Array = BUILD_ORDER.duplicate()
	# Old-style skins may define extra named parts beyond the base topology
	# (e.g. hair), each carrying its own "parent" field naming which
	# already-known part it attaches to -- append them after BUILD_ORDER in
	# manifest-dictionary order, same as before. A part using the new
	# "bones" (multi-bone skin weight) schema never needs an extra bone of
	# its own, since its mesh is woven directly onto the bones above.
	for part_name in parts:
		if not (part_name in build_order) and not parts[part_name].has("bones"):
			build_order.append(part_name)

	for part_name in build_order:
		var rest_joint: Array = _rest_joint_of(part_name, parts, rest_joints)
		var bone := Bone2D.new()
		bone.name = "%s_bone" % part_name
		if part_name == ROOT_PART:
			skeleton.add_child(bone)
			bone.position = Vector2(rest_joint[0], rest_joint[1])
		else:
			var parent_name: String = PARENT.get(part_name, ROOT_PART)
			if parts.has(part_name):
				parent_name = parts[part_name].get("parent", parent_name)
			var parent_rest_joint: Array = _rest_joint_of(parent_name, parts, rest_joints)
			_bones[parent_name].add_child(bone)
			bone.position = Vector2(
				rest_joint[0] - parent_rest_joint[0],
				rest_joint[1] - parent_rest_joint[1]
			)
		bone.rest = bone.transform
		_bones[part_name] = bone

	for part_name in parts:
		_build_part_mesh(part_name, parts[part_name], scale_factor, draw_order)

	for hand_name in ["hand_L", "hand_R"]:
		if parts.has(hand_name):
			_add_weapon_attachment(hand_name, parts[hand_name], scale_factor)


## The canvas-space rest position of a bone/part's proximal joint, however
## the active manifest happens to supply it: via the shared top-level
## rest_joints dict for any of the 15 canonical bones (used regardless of
## whether the skin's own "parts" dict textures that bone directly), or via
## the part's own "rest_joint" field for an old-style extra part (e.g. hair)
## that isn't one of the 15.
func _rest_joint_of(part_name: String, parts: Dictionary, rest_joints: Dictionary) -> Array:
	if BONE_JOINT.has(part_name):
		return rest_joints[BONE_JOINT[part_name]]
	return parts[part_name]["rest_joint"]


func _build_part_mesh(part_name: String, p: Dictionary, scale_factor: float, draw_order: Array) -> void:
	var source_rect: Array = p["source_rect"]
	var rest_top_left: Array = p["rest_top_left"]
	var tex_w: float = source_rect[2]
	var tex_h: float = source_rect[3]
	var canvas_w: float = tex_w * scale_factor
	var canvas_h: float = tex_h * scale_factor

	var cols: int = clampi(roundi(canvas_w / CELL_SIZE), 1, 14)
	var rows: int = clampi(roundi(canvas_h / CELL_SIZE), 1, 14)

	var polygon := Polygon2D.new()
	polygon.name = "mesh_%s" % part_name
	polygon.texture = load("%s/%s" % [_asset_root, p["file"]])
	polygon.z_as_relative = false
	var base_z: float = float(draw_order.find(part_name))
	polygon.z_index = roundi(base_z)
	add_child(polygon)
	_polygons[part_name] = polygon
	_base_z[part_name] = base_z

	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for row in range(rows + 1):
		var v: float = float(row) / rows
		var canvas_y: float = lerp(rest_top_left[1], rest_top_left[1] + canvas_h, v)
		for col in range(cols + 1):
			var u: float = float(col) / cols
			var canvas_x: float = lerp(rest_top_left[0], rest_top_left[0] + canvas_w, u)
			points.append(Vector2(canvas_x, canvas_y))
			uvs.append(Vector2(u * tex_w, v * tex_h))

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

	if p.has("bones"):
		_assign_continuous_bones(polygon, part_name, p, points, rest_top_left, scale_factor)
	else:
		_assign_legacy_bones(polygon, part_name, p, points, rest_top_left, canvas_w, canvas_h)


## Original single-bone-or-blend-toward-parent weighting, unchanged in
## substance from the pre-skinning-generalization version -- each part is
## its own Bone2D, 100% weighted to it except in a band near its proximal
## joint where weight blends toward the parent's bone.
func _assign_legacy_bones(
	polygon: Polygon2D, part_name: String, p: Dictionary,
	points: PackedVector2Array, rest_top_left: Array, canvas_w: float, canvas_h: float
) -> void:
	var has_parent: bool = part_name != ROOT_PART
	var should_blend: bool = has_parent and not (part_name in rigid_parts)

	if not should_blend:
		var all_ones := PackedFloat32Array()
		all_ones.resize(points.size())
		all_ones.fill(1.0)
		polygon.bones = [polygon.get_path_to(_bones[part_name]), all_ones]
		return

	var parent_name: String = p.get("parent", PARENT.get(part_name, ""))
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

	var own_weights := PackedFloat32Array()
	var parent_weights := PackedFloat32Array()
	for pt in points:
		var axis_val: float = pt.x if axis == "x" else pt.y
		var d: float = (axis_val - joint_axis_val) * direction_sign
		var own_w: float = clampf(0.5 + 0.5 * d / radius, 0.0, 1.0)
		own_weights.append(own_w)
		parent_weights.append(1.0 - own_w)

	polygon.bones = [
		polygon.get_path_to(_bones[part_name]), own_weights,
		polygon.get_path_to(_bones[parent_name]), parent_weights,
	]


## New schema: a part declares the joint labels it was illustrated/
## calibrated against via "bones" (+ their positions in the part's own
## native-pixel space via "bone_points_local_4x"), instead of owning a
## bone itself. A single label means a rigid part (e.g. a hand bound 100%
## to the existing wrist bone); more than one means a single continuous
## mesh skinned across the first two real skeleton bones those labels
## resolve to (e.g. a one-piece leg texture skinned across
## upper_leg_R/lower_leg_R), blended in a band around the embedded
## bend point -- same weighting math as _assign_legacy_bones, generalized
## from "own bone vs. parent bone" to "proximal bone vs. distal bone",
## with the blend center taken from the art's own elbow/knee/waist point
## instead of inferred from the part's silhouette. Any further labels
## (e.g. "wrist_R" on an arm, or the shoulder/hip/head anchors on "body")
## are reference-only -- they mark where a rigid child part or a sibling
## limb's mesh should overlap, not an additional skin-weight target.
func _assign_continuous_bones(
	polygon: Polygon2D, part_name: String, p: Dictionary,
	points: PackedVector2Array, rest_top_left: Array, scale_factor: float
) -> void:
	var bones_list: Array = p["bones"]

	if bones_list.size() == 1:
		var bone_name: String = JOINT_BONE[bones_list[0]]
		var all_ones := PackedFloat32Array()
		all_ones.resize(points.size())
		all_ones.fill(1.0)
		polygon.bones = [polygon.get_path_to(_bones[bone_name]), all_ones]
		return

	var bone_points: Dictionary = p["bone_points_local_4x"]
	var proximal_joint: String = bones_list[0]
	var distal_joint: String = bones_list[1]
	var proximal_bone: String = JOINT_BONE[proximal_joint]
	var distal_bone: String = JOINT_BONE[distal_joint]

	var proximal_canvas: Vector2 = _local_to_canvas(bone_points[proximal_joint], rest_top_left, scale_factor)
	var distal_canvas: Vector2 = _local_to_canvas(bone_points[distal_joint], rest_top_left, scale_factor)
	var delta: Vector2 = distal_canvas - proximal_canvas
	var axis: String = "x" if absf(delta.x) > absf(delta.y) else "y"
	var joint_axis_val: float = distal_canvas.x if axis == "x" else distal_canvas.y
	var proximal_axis_val: float = proximal_canvas.x if axis == "x" else proximal_canvas.y
	var direction_sign: float = 1.0 if proximal_axis_val >= joint_axis_val else -1.0
	var radius: float = BLEND_RADIUS.get(part_name, 14.0)

	var proximal_weights := PackedFloat32Array()
	var distal_weights := PackedFloat32Array()
	for pt in points:
		var axis_val: float = pt.x if axis == "x" else pt.y
		var d: float = (axis_val - joint_axis_val) * direction_sign
		var proximal_w: float = clampf(0.5 + 0.5 * d / radius, 0.0, 1.0)
		proximal_weights.append(proximal_w)
		distal_weights.append(1.0 - proximal_w)

	polygon.bones = [
		polygon.get_path_to(_bones[proximal_bone]), proximal_weights,
		polygon.get_path_to(_bones[distal_bone]), distal_weights,
	]


## Maps a point in a part's own native (4x source) pixel space -- as given
## by local_pivot/bone_points_local_4x -- into this part's canvas-space
## position, the same convention the mesh grid itself is built with.
func _local_to_canvas(local_point: Array, rest_top_left: Array, scale_factor: float) -> Vector2:
	return Vector2(
		rest_top_left[0] + local_point[0] * scale_factor,
		rest_top_left[1] + local_point[1] * scale_factor,
	)


## Places a small Node2D named "weapon_attach" on the given hand bone, at
## the hand canvas rect's geometric center (a reasonable stand-in grip
## point absent any dedicated manifest field). Purely additive -- it
## renders nothing and does not affect mesh weighting.
func _add_weapon_attachment(hand_name: String, p: Dictionary, scale_factor: float) -> void:
	var source_rect: Array = p["source_rect"]
	var rest_top_left: Array = p["rest_top_left"]
	var rest_joint: Array = p["rest_joint"]
	var canvas_w: float = source_rect[2] * scale_factor
	var canvas_h: float = source_rect[3] * scale_factor
	var center := Vector2(
		rest_top_left[0] + canvas_w * 0.5,
		rest_top_left[1] + canvas_h * 0.5
	)
	var marker := Node2D.new()
	marker.name = "weapon_attach"
	marker.position = center - Vector2(rest_joint[0], rest_joint[1])
	_bones[hand_name].add_child(marker)


## The weapon-attachment Node2D on "hand_L" or "hand_R". Use its global
## transform to position/orient an equipped weapon sprite.
func attachment_point(hand_name: String) -> Node2D:
	return _bones[hand_name].get_node("weapon_attach")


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


## Horizontal flip for left-facing gameplay: mirrors the whole rig (and
## its weapon attachment points) about its own root. Standard Godot 2D
## sprite-flip technique -- every child transform is affine, so Polygon2D
## meshes, Bone2D rest poses and markers all mirror correctly together.
func set_face_right(face_right: bool) -> void:
	scale.x = absf(scale.x) * (1.0 if face_right else -1.0)


## Re-evaluates z_index for the arm/leg chains based on each chain root's
## current rotation, so a limb swinging far enough forward/back visually
## crosses in front of or behind the torso/other limb instead of always
## using the manifest's static draw_order. Call after posing (e.g. once
## per _process, or after apply_pose) -- cheap enough to run every frame.
## Opt-in: only affects rigs whose demo calls it, so old demos that never
## call this keep the original static draw_order exactly.
func update_dynamic_z_order() -> void:
	if not _base_z.has("torso"):
		return
	var torso_z: float = _base_z["torso"]
	var head_z: float = _base_z["head"]
	var behind_torso_z: float = torso_z - 0.5
	var front_of_near_leg_z: float = _base_z["foot_R"] + 0.5
	var above_head_z: float = head_z + 0.5

	for chain_name in ["arm_L", "arm_R"]:
		var root_part: String = CHAIN_ROOT[chain_name]
		var forward: float = _bones[root_part].rotation_degrees * FORWARD_SIGN[root_part]
		var target_z: float = _base_z[root_part]
		# Only take the override if it's actually a move in that direction
		# relative to THIS chain's own resting z -- not just a check against
		# an absolute target. behind_torso_z/above_head_z are fixed points
		# chosen for the near arm (upper_arm_R, whose resting z sits well in
		# FRONT of the torso, so dipping to behind_torso_z is a real
		# backward move); the far arm (upper_arm_L) already rests well
		# BEHIND the torso, so "swing far enough back -> behind_torso_z"
		# would actually pull it forward relative to its own resting
		# position, popping it in front of the far leg/pelvis for no
		# reason. Guarding on direction fixes that while leaving the far
		# arm's legitimate "swings far enough forward -> above_head_z"
		# crossing (the two-handed slash's reach-across-the-body case)
		# untouched, since that genuinely is a forward move for it.
		if forward < ARM_BACK_THRESHOLD and behind_torso_z < target_z:
			target_z = behind_torso_z
		elif forward > ARM_FRONT_THRESHOLD and above_head_z > target_z:
			target_z = above_head_z
		_set_chain_z(chain_name, target_z)

	var forward_leg_L: float = _bones["upper_leg_L"].rotation_degrees * FORWARD_SIGN["upper_leg_L"]
	var forward_leg_R: float = _bones["upper_leg_R"].rotation_degrees * FORWARD_SIGN["upper_leg_R"]
	var scissored: bool = forward_leg_L - forward_leg_R > LEG_SCISSOR_MARGIN
	var leg_L_z: float = _base_z["upper_leg_L"]
	var leg_R_z: float = _base_z["upper_leg_R"]
	if scissored and forward_leg_L > LEG_FRONT_THRESHOLD:
		leg_L_z = front_of_near_leg_z
	if scissored and forward_leg_R < LEG_BACK_THRESHOLD:
		leg_R_z = behind_torso_z
	_set_chain_z("leg_L", leg_L_z)
	_set_chain_z("leg_R", leg_R_z)


func _set_chain_z(chain_name: String, z: float) -> void:
	for i in range(CHAINS[chain_name].size()):
		var part_name: String = CHAINS[chain_name][i]
		# Preserve the chain's own internal draw order (e.g. hand above
		# lower_arm above upper_arm) by offsetting from the shared target.
		var offset: float = _base_z[part_name] - _base_z[CHAIN_ROOT[chain_name]]
		_polygons[part_name].z_index = roundi(z + offset)
