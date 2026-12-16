extends Node2D
## Mesh-deformation rig test -- isolated experiment, NOT part of the real
## game. Lives only on the claude/mesh-rig-poc branch.
##
## Tests Godot's NATIVE 2D mesh-skinning system (Skeleton2D + Bone2D +
## a weight-painted Polygon2D) as an alternative to the rigid cutout-
## sprite rig built in the mannequin-rig-poc branch. The idea: instead
## of two separate rigid images (torso, pelvis) that only line up at one
## rest angle, use ONE continuous piece of art and let the mesh itself
## bend/stretch across the waist as the torso bone rotates -- no seam to
## begin with, because there's no second piece to misalign.
##
## male_waist_composite.png is a single flattened PNG: the mannequin kit's
## own (already seam-fixed) torso + pelvis pieces, pasted together at
## their rest positions into one image. It is NOT hand-authored mesh art
## -- this script builds a plain rectangular grid mesh over it and
## assigns bone weights by a simple linear blend across the waist band.
## That is a crude, scripted approximation of what a real weight-painted
## mesh would look like; it's good enough to test whether the technique
## itself (continuous mesh instead of rigid cutouts) solves the seam
## problem, not meant to be production rigging.

const TEXTURE_PATH := "res://assets/_mesh_rig_poc/male_waist_composite.png"
const CANVAS_SIZE := Vector2(240, 240)

## Manifest-derived rest joints (see mannequin-rig-poc's rig_manifest.json,
## male section -- copied here as plain constants since this branch does
## not carry that asset).
const PELVIS_JOINT := Vector2(120, 151)
const TORSO_JOINT := Vector2(120, 148)

## Grid mesh bounding box in the composite's own 240x240 canvas space --
## loose enough to cover the torso+pelvis silhouette with margin.
const GRID_X0 := 88.0
const GRID_X1 := 152.0
const GRID_Y0 := 86.0
const GRID_Y1 := 188.0
const GRID_COLS := 10
const GRID_ROWS := 16

## Weight blend band: torso_weight is 1.0 at/above BLEND_TOP, 0.0 at/below
## BLEND_BOTTOM, linearly interpolated between. Centered roughly on the
## pelvis/torso joint so the bend pivots naturally in the middle of the
## soft zone, the way real 2D mesh skinning blends across a joint.
const BLEND_TOP := 128.0
const BLEND_BOTTOM := 162.0

var skeleton: Skeleton2D
var pelvis_bone: Bone2D
var torso_bone: Bone2D
var polygon: Polygon2D


func _torso_weight_for_y(y: float) -> float:
	if y <= BLEND_TOP:
		return 1.0
	if y >= BLEND_BOTTOM:
		return 0.0
	return 1.0 - (y - BLEND_TOP) / (BLEND_BOTTOM - BLEND_TOP)


func build() -> void:
	skeleton = Skeleton2D.new()
	skeleton.name = "Skeleton2D"
	add_child(skeleton)

	pelvis_bone = Bone2D.new()
	pelvis_bone.name = "pelvis_bone"
	pelvis_bone.position = PELVIS_JOINT
	skeleton.add_child(pelvis_bone)

	torso_bone = Bone2D.new()
	torso_bone.name = "torso_bone"
	torso_bone.position = TORSO_JOINT - PELVIS_JOINT
	pelvis_bone.add_child(torso_bone)

	# Capture each bone's current transform as its bind/rest pose BEFORE
	# any posing rotation is applied -- Polygon2D deforms relative to this.
	pelvis_bone.rest = pelvis_bone.transform
	torso_bone.rest = torso_bone.transform

	polygon = Polygon2D.new()
	polygon.name = "mesh"
	polygon.texture = load(TEXTURE_PATH)
	add_child(polygon)

	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var pelvis_weights := PackedFloat32Array()
	var torso_weights := PackedFloat32Array()

	for row in range(GRID_ROWS + 1):
		var y: float = lerp(GRID_Y0, GRID_Y1, float(row) / GRID_ROWS)
		for col in range(GRID_COLS + 1):
			var x: float = lerp(GRID_X0, GRID_X1, float(col) / GRID_COLS)
			points.append(Vector2(x, y))
			uvs.append(Vector2(x, y))  # texture is the same 240x240 canvas
			var tw := _torso_weight_for_y(y)
			torso_weights.append(tw)
			pelvis_weights.append(1.0 - tw)

	# Two triangles per grid cell. Polygon2D's "polygons" override expects
	# ONE separate PackedInt32Array per face (NOT one flat concatenated
	# array) -- passing a single 960-length array as "one polygon" makes
	# Godot try to interpret it as a single (degenerate, invisible)
	# 960-sided loop instead of 320 triangles. Confirmed via an isolated
	# throwaway test scene before fixing this.
	var faces: Array = []
	var stride := GRID_COLS + 1
	for row in range(GRID_ROWS):
		for col in range(GRID_COLS):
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
	# Polygon2D.bones is a FLAT array alternating [path, weights, path,
	# weights, ...] -- NOT an Array of {"path":..., "weights":...}
	# Dictionaries. Confirmed via an isolated test: the Dictionary form
	# silently produces zero bones and an "p_bones.size() & 1" engine
	# error (it expects an even-length flat array).
	polygon.bones = [
		polygon.get_path_to(pelvis_bone), pelvis_weights,
		polygon.get_path_to(torso_bone), torso_weights,
	]


func set_torso_bend(degrees: float) -> void:
	torso_bone.rotation_degrees = degrees
