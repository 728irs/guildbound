class_name CharacterCreationScreen
extends CanvasLayer
## The one-time "new game" character creator: name, starting class, and
## four purely-cosmetic appearance picks -- hair, eyes, a single holistic
## face choice (no separate nose/mouth sliders), and body type. Built
## entirely in code, same pattern as TalentScreen. Body type is the only
## pick with a visible effect right now (it resizes CombatBody2D's
## placeholder rect via Combatant.body_type_id); hair/eyes/face are just
## stored and saved, waiting on real art -- see DESIGN.md's Presentation
## & Art.
##
## GameWorld builds this once, before the rest of the world, whenever
## there's no save file yet; it has no purpose once a save exists, since
## only your own character is ever created this way -- the fixed
## companion has no creation step (DESIGN.md's Cast).

signal confirmed(player_combatant: Combatant)

const STARTING_LEVEL := 1

var _name_edit: LineEdit
var _class_option: OptionButton
var _hair_option: OptionButton
var _eye_option: OptionButton
var _face_option: OptionButton
var _body_option: OptionButton

var _class_ids: Array = []
var _hair_ids: Array = []
var _eye_ids: Array = []
var _face_ids: Array = []
var _body_ids: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10

	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.85)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(420, 0)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -210
	panel.offset_right = 210
	add_child(panel)

	var root := VBoxContainer.new()
	panel.add_child(root)

	var header := Label.new()
	header.text = "Create Your Character"
	header.add_theme_font_size_override("font_size", 22)
	root.add_child(header)

	var name_row := HBoxContainer.new()
	root.add_child(name_row)
	var name_label := Label.new()
	name_label.text = "Name:"
	name_label.custom_minimum_size = Vector2(100, 0)
	name_row.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Leave blank to use your class name"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name_edit)

	_class_ids = GameDB.classes.keys()
	_class_ids.sort()
	_class_option = _add_option_row(root, "Class:", _class_ids.map(func(id): return GameDB.classes[id]["name"]))

	_hair_ids = GameDB.hair_styles().map(func(h): return h["id"])
	_hair_option = _add_option_row(root, "Hair:", GameDB.hair_styles().map(func(h): return h["name"]))

	_eye_ids = GameDB.eye_styles().map(func(e): return e["id"])
	_eye_option = _add_option_row(root, "Eyes:", GameDB.eye_styles().map(func(e): return e["name"]))

	_face_ids = GameDB.face_styles().map(func(f): return f["id"])
	_face_option = _add_option_row(root, "Face:", GameDB.face_styles().map(func(f): return f["name"]))

	_body_ids = GameDB.body_types().map(func(b): return b["id"])
	_body_option = _add_option_row(root, "Body type:", GameDB.body_types().map(func(b): return b["name"]))

	var confirm_btn := Button.new()
	confirm_btn.text = "Begin"
	confirm_btn.pressed.connect(_on_confirm_pressed)
	root.add_child(confirm_btn)


func _add_option_row(parent: VBoxContainer, label_text: String, option_names: Array) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(100, 0)
	row.add_child(label)
	var option := OptionButton.new()
	for n in option_names:
		option.add_item(n)
	row.add_child(option)
	return option


func _on_confirm_pressed() -> void:
	var class_id: String = _class_ids[_class_option.selected]
	var hair_id: String = _hair_ids[_hair_option.selected]
	var eye_id: String = _eye_ids[_eye_option.selected]
	var face_id: String = _face_ids[_face_option.selected]
	var body_type_id: String = _body_ids[_body_option.selected]
	var name := _name_edit.text.strip_edges()

	var c := Combatant.from_class(class_id, STARTING_LEVEL, name, hair_id, eye_id, face_id, body_type_id)
	confirmed.emit(c)
	queue_free()
