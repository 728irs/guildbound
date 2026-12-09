extends Node2D
## Standalone demo scene for SkeletalCharacterPOC -- NOT part of the real
## game (scenes/game.tscn / game_world.gd are untouched by this), same
## spirit as scripts/world/visual_scale_test.gd. Run it directly
## (`godot --path . scenes/skeletal_poc.tscn`, or open it in the editor
## and press F6) to see the rig move and judge it yourself -- this
## container has no GPU/display, so nothing here has been screenshotted;
## only the headless logic (tests/run_tests.gd's SkeletalCharacterPOC
## tests) has actually been verified from this session.
##
## Two rigs stand side by side, tinted to stand in for Kael and Lyra
## (CharacterSelectScreen's two presets) while sharing the exact same
## Skeleton2D/Bone2D structure -- demonstrating "one shared humanoid
## skeleton for both playable characters" directly, even with flat-color
## placeholder art instead of real "Style #10" textures.

const GROUND_Y := 0.0
const WALK_SPEED := 1.0
const RUN_SPEED := 2.0
const AUTO_CYCLE_PERIOD := 6.0

var _rigs: Array[SkeletalCharacterPOC] = []
var _rig_labels: Array[Label] = []
var _controlled_index := 0
var _auto_demo := true
var _auto_t := 0.0
var _camera: Camera2D
var _hud: Label

var _main_hand_on := false
var _off_hand_on := false
var _two_handed_on := false
var _chest_armor_on := false
var _head_armor_on := false


func _ready() -> void:
	_build_ground()
	_build_rigs()
	_build_camera()
	_build_hud()
	_refresh_hud()


func _build_ground() -> void:
	var ground := Node2D.new()
	ground.z_index = -100
	var draw := func(n: Node2D):
		n.draw_rect(Rect2(Vector2(-260, GROUND_Y), Vector2(520, 6)), Color(0.3, 0.45, 0.25))
		n.draw_line(Vector2(-260, GROUND_Y), Vector2(260, GROUND_Y), Color(1, 1, 1, 0.3), 1.0)
	ground.draw.connect(draw.bind(ground))
	ground.call_deferred("queue_redraw")
	add_child(ground)


func _build_rigs() -> void:
	var specs := [
		{"name": "Kael", "pos": Vector2(-70, GROUND_Y), "tint": Color(0.55, 0.7, 1.0)},
		{"name": "Lyra", "pos": Vector2(70, GROUND_Y), "tint": Color(1.0, 0.65, 0.8)},
	]
	for spec in specs:
		var rig := SkeletalCharacterPOC.new()
		rig.position = spec["pos"]
		rig.modulate = spec["tint"]
		add_child(rig)
		_rigs.append(rig)

		var lbl := Label.new()
		lbl.text = spec["name"]
		lbl.position = spec["pos"] + Vector2(-20, -90)
		add_child(lbl)
		_rig_labels.append(lbl)


func _build_camera() -> void:
	_camera = Camera2D.new()
	_camera.zoom = Vector2(3, 3)
	_camera.position = Vector2(0, -36)
	add_child(_camera)


func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	_hud = Label.new()
	_hud.position = Vector2(12, 12)
	_hud.add_theme_color_override("font_color", Color.WHITE)
	canvas.add_child(_hud)


func _process(delta: float) -> void:
	if _auto_demo:
		_auto_t += delta
		var phase := fmod(_auto_t, AUTO_CYCLE_PERIOD) / AUTO_CYCLE_PERIOD  # 0..1
		# Triangle wave 0 -> 2 -> 0 over the cycle, so idle/walk/run all
		# play automatically without any input.
		var speed: float = (phase * 4.0) if phase < 0.5 else ((1.0 - phase) * 4.0)
		for rig in _rigs:
			rig.set_speed(speed)
	else:
		_drive_controlled_rig()
		for i in range(_rigs.size()):
			if i != _controlled_index:
				_rigs[i].set_speed(0.0)
	_refresh_hud()


func _drive_controlled_rig() -> void:
	var rig: SkeletalCharacterPOC = _rigs[_controlled_index]
	var dir := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir += 1.0
	if dir != 0.0:
		rig.set_facing(dir > 0.0)
		var running := Input.is_key_pressed(KEY_SHIFT)
		rig.set_speed(RUN_SPEED if running else WALK_SPEED)
	else:
		rig.set_speed(0.0)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var rig: SkeletalCharacterPOC = _rigs[_controlled_index]
	match event.keycode:
		KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT, KEY_SHIFT:
			_auto_demo = false
		KEY_TAB:
			_controlled_index = (_controlled_index + 1) % _rigs.size()
			_auto_demo = false
		KEY_SPACE:
			_auto_demo = not _auto_demo
			_auto_t = 0.0
		KEY_1:
			_main_hand_on = not _main_hand_on
			if _main_hand_on:
				rig.equip_weapon("main_hand", Color(0.8, 0.8, 0.85))
				_two_handed_on = false
			else:
				rig.unequip_weapon("main_hand")
		KEY_2:
			_off_hand_on = not _off_hand_on
			if _off_hand_on:
				rig.equip_weapon("off_hand", Color(0.8, 0.8, 0.85))
			else:
				rig.unequip_weapon("off_hand")
		KEY_3:
			_two_handed_on = not _two_handed_on
			if _two_handed_on:
				rig.equip_weapon("main_hand", Color(0.6, 0.45, 0.2), true)
				_main_hand_on = true
				_off_hand_on = false
			else:
				rig.unequip_weapon("main_hand")
				_main_hand_on = false
		KEY_4:
			_chest_armor_on = not _chest_armor_on
			if _chest_armor_on:
				rig.equip_armor("chest", Color(0.5, 0.5, 0.6))
			else:
				rig.unequip_armor("chest")
		KEY_5:
			_head_armor_on = not _head_armor_on
			if _head_armor_on:
				rig.equip_armor("head", Color(0.5, 0.5, 0.6))
			else:
				rig.unequip_armor("head")
		KEY_MINUS:
			_camera.zoom = (_camera.zoom - Vector2(0.3, 0.3)).clamp(Vector2(1, 1), Vector2(8, 8))
		KEY_EQUAL:
			_camera.zoom = (_camera.zoom + Vector2(0.3, 0.3)).clamp(Vector2(1, 1), Vector2(8, 8))
	_refresh_hud()


func _refresh_hud() -> void:
	var rig: SkeletalCharacterPOC = _rigs[_controlled_index]
	_hud.text = (
		"Guildbound -- SkeletalCharacterPOC demo (isolated, unreviewed)\n"
		+ "Mode: %s (Space to toggle; auto-cycles idle/walk/run until you move the controlled rig)\n" % ("AUTO-DEMO" if _auto_demo else "MANUAL")
		+ "Controlling: %s (Tab to switch)   A/D or arrows to walk, hold Shift to run\n" % _rig_labels[_controlled_index].text
		+ "1: main-hand weapon [%s]   2: off-hand weapon [%s]   3: two-handed weapon [%s]\n" % [
			"on" if _main_hand_on and not _two_handed_on else "off",
			"on" if _off_hand_on else "off",
			"on" if _two_handed_on else "off",
		]
		+ "4: chest armor [%s]   5: head armor [%s]\n" % [
			"on" if _chest_armor_on else "off",
			"on" if _head_armor_on else "off",
		]
		+ "Dual wielding: %s   Two-handed: %s\n" % [rig.is_dual_wielding(), rig.is_two_handed()]
		+ "-/= to zoom camera (currently %.1fx)" % _camera.zoom.x
	)
