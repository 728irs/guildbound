class_name CharacterSelectScreen
extends CanvasLayer
## Replaces the old CharacterCreationScreen: no more name field or
## hair/eyes/face/body-type pickers. There are now exactly two static
## protagonists -- each with a fixed name and fixed appearance (see
## PRESETS) -- and the only real choices left are which of the two to
## play as and which of the 5 classes to start as. The fixed story
## companion still has no creation step of its own (unchanged -- see
## DESIGN.md's Cast).
##
## GameWorld builds this once, before the rest of the world, whenever
## there's no save file yet -- same wiring the old screen used.

signal confirmed(player_combatant: Combatant)

const STARTING_LEVEL := 1

## Placeholder names/appearance -- a content decision, not an engine one,
## so swapping either is just editing these two dictionaries. hair_id/
## body_type_id must each be a real GameDB.hair_styles()/body_types()
## entry; skin_id must be a real GameDB.skin_def() entry (DESIGN.md's
## Skins & Visual Identity) -- each preset starts with its own default
## skin unlocked and active. No eye_id/face_id anymore (Phase 22 merged
## face/eyes into CharacterVisual's single render layer, so there's
## nothing left for those to independently select).
const PRESETS := [
	{"name": "Kael", "hair_id": "short", "body_type_id": "athletic", "skin_id": "kael_default"},
	{"name": "Lyra", "hair_id": "ponytail", "body_type_id": "slim", "skin_id": "lyra_default"},
]

var _preset_buttons: Array[Button] = []
var _selected_preset := 0

var _class_option: OptionButton
var _class_ids: Array = []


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
	header.text = "Choose Your Hero"
	header.add_theme_font_size_override("font_size", 22)
	root.add_child(header)

	var preset_row := HBoxContainer.new()
	root.add_child(preset_row)
	for i in PRESETS.size():
		var btn := Button.new()
		btn.text = String(PRESETS[i]["name"])
		btn.toggle_mode = true
		btn.button_pressed = (i == 0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_preset_pressed.bind(i))
		preset_row.add_child(btn)
		_preset_buttons.append(btn)

	_class_ids = GameDB.classes.keys()
	_class_ids.sort()
	_class_option = _add_option_row(root, "Class:", _class_ids.map(func(id): return GameDB.classes[id]["name"]))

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


## Keeps the preset buttons acting like a radio group (toggle_mode means
## Godot won't do that for us automatically without a ButtonGroup).
func _on_preset_pressed(index: int) -> void:
	_selected_preset = index
	for i in _preset_buttons.size():
		_preset_buttons[i].button_pressed = (i == index)


func _on_confirm_pressed() -> void:
	var class_id: String = _class_ids[_class_option.selected]
	var preset: Dictionary = PRESETS[_selected_preset]

	var c := Combatant.from_class(class_id, STARTING_LEVEL, String(preset["name"]), String(preset["hair_id"]), String(preset["body_type_id"]), String(preset["skin_id"]))
	confirmed.emit(c)
	queue_free()
