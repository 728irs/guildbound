extends Node2D
## Interactive/capture demo for the mesh-deformation rig test (see
## _mesh_rig_poc.gd). Bends the torso bone through the same angle range
## used to stress-test the rigid cutout rig (mannequin-rig-poc branch:
## +/-35 degrees bend, plus a combined extreme lean), so the two can be
## compared directly. Standalone scene, not wired into the real game.
##
## Run directly: godot --path . scenes/_mesh_rig_poc.tscn
## Keys: 1/2/3/4 pick a pose, SPACE toggles auto-cycle.

const RigScript := preload("res://scripts/world/_mesh_rig_poc.gd")

const POSES := {
	"rest": 0.0,
	"bend_forward": -35.0,
	"bend_back": 35.0,
	"extreme_lean": -45.0,
}
const POSE_ORDER := ["rest", "bend_forward", "bend_back", "extreme_lean"]

var _rig: Node2D
var _pose_index := 0
var _auto_cycle := true
var _timer := 0.0
const AUTO_CYCLE_SECONDS := 1.6

var _camera: Camera2D
var _hud: Label


func _ready() -> void:
	var root := Node2D.new()
	root.name = "rig_male"
	root.position = Vector2(0, 0) - Vector2(120, 151)
	add_child(root)

	_rig = Node2D.new()
	_rig.set_script(RigScript)
	root.add_child(_rig)
	_rig.build()

	_camera = Camera2D.new()
	_camera.position = Vector2(0, 0)
	_camera.zoom = Vector2(4.0, 4.0)
	add_child(_camera)

	_hud = Label.new()
	_hud.position = Vector2(-300, -260)
	add_child(_hud)

	_apply_pose(POSE_ORDER[_pose_index])


func _apply_pose(pose_name: String) -> void:
	_rig.set_torso_bend(POSES[pose_name])
	if _hud:
		_hud.text = "Mesh rig POC -- pose: %s  (1-4 to pick, SPACE toggles auto-cycle)" % pose_name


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
		KEY_4:
			_auto_cycle = false
			_pose_index = 3
			_apply_pose(POSE_ORDER[_pose_index])
		KEY_SPACE:
			_auto_cycle = not _auto_cycle
			_timer = 0.0
