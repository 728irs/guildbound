class_name TalentScreen
extends CanvasLayer
## In-game screen for spending the controlled character's talent points.
## Toggled with the "talents" action (T); pauses the rest of the game while
## open so a menu decision never costs you a hit. Built entirely in code,
## same pattern as scripts/ui/debug_browser.gd. Set `combatant` and `body`
## before this enters the tree, and again on every character swap
## (game_world.gd does both). Normal per-tier point spending is allowed
## anywhere; a full respec is gated to standing inside one of `town_zones`
## -- DESIGN.md's "respec only at select locations, like towns" -- and
## costs the approved switching fee (GameDB.respec_cost()), charged
## against the shared `party` wallet. The Loadouts tab manages
## Combatant.loadouts (view/save/rename/duplicate/delete are all free and
## work anywhere; only *activating* one is gated/charged the same way as
## a full respec).

var combatant: Combatant
var body: CombatBody2D
var town_zones: Array[Area2D] = []
## The shared party wallet the switching fee is charged against -- see
## PartyState.gold. Set alongside combatant/body/town_zones.
var party: PartyState

var _tier_tabs: TabContainer
var _tier_containers: Dictionary = {}   # tier -> VBoxContainer to rebuild on refresh
var _header: Label
var _respec_option: OptionButton
var _respec_button: Button
var _respec_cost_label: Label
var _respec_class_ids: Array = []

var _loadout_list: ItemList
var _loadout_name_edit: LineEdit
var _loadout_status_label: Label
var _activate_loadout_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	visible = false

	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.6)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(900, 600)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_left = -450
	panel.offset_top = -300
	panel.offset_right = 450
	panel.offset_bottom = 300
	add_child(panel)

	var root := VBoxContainer.new()
	panel.add_child(root)

	_header = Label.new()
	_header.add_theme_font_size_override("font_size", 22)
	root.add_child(_header)

	_tier_tabs = TabContainer.new()
	_tier_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tier_tabs.custom_minimum_size = Vector2(0, 460)
	root.add_child(_tier_tabs)
	for tier in GameDB.TREE_TIERS:
		var scroll := ScrollContainer.new()
		scroll.name = tier.capitalize()
		var content := VBoxContainer.new()
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(content)
		_tier_tabs.add_child(scroll)
		_tier_containers[tier] = content
	_tier_tabs.add_child(_build_loadouts_tab())

	var footer := HBoxContainer.new()
	root.add_child(footer)

	var respec_label := Label.new()
	respec_label.text = "Respec into:"
	footer.add_child(respec_label)

	_respec_option = OptionButton.new()
	footer.add_child(_respec_option)

	_respec_button = Button.new()
	_respec_button.text = "Respec"
	_respec_button.pressed.connect(_on_respec_pressed)
	footer.add_child(_respec_button)

	_respec_cost_label = Label.new()
	footer.add_child(_respec_cost_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	var close_btn := Button.new()
	close_btn.text = "Close (T)"
	close_btn.pressed.connect(close)
	footer.add_child(close_btn)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("talents"):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	get_tree().paused = true
	refresh()


func close() -> void:
	visible = false
	get_tree().paused = false


## Rebuilds every dynamic part of the screen from the current combatant
## state. Safe to call repeatedly (e.g. after every spend).
func refresh() -> void:
	if combatant == null:
		return
	var path: Dictionary = GameDB.path_def(combatant.class_id, combatant.archetype_id) if combatant.archetype_id != "" else {}
	_header.text = "%s -- Level %d %s%s%s" % [
		combatant.display_name,
		combatant.level,
		GameDB.class_def(combatant.class_id)["name"],
		(" / " + path["name"]) if combatant.archetype_id != "" else "",
		(" / " + path["specialization_name"]) if combatant.archetype_id != "" and combatant.level >= GameDB.specialization_unlock_level() else "",
	]
	for tier in GameDB.TREE_TIERS:
		_populate_tier(tier)
	_populate_respec()
	_populate_loadouts()


func _populate_tier(tier: String) -> void:
	var content: VBoxContainer = _tier_containers[tier]
	for child in content.get_children():
		child.queue_free()

	var unlock_level := _tier_unlock_level(tier)
	if combatant.level < unlock_level:
		var locked := Label.new()
		locked.text = "Unlocks at level %d." % unlock_level
		content.add_child(locked)
		return

	var points := Label.new()
	points.text = "%d / %d points spent (%d unspent)" % [
		combatant.spent_points(tier), combatant.available_points(tier), combatant.unspent_points(tier),
	]
	content.add_child(points)

	if tier == "archetype" and combatant.archetype_id == "":
		for branch_id in GameDB.path_ids(combatant.class_id):
			var p: Dictionary = GameDB.path_def(combatant.class_id, branch_id)
			var branch: Dictionary = {"id": p["id"], "name": p["name"], "nodes": p["archetype"]["nodes"]}
			_build_branch_row(content, tier, branch)
		return
	if tier in ["specialization", "mastery"] and combatant.archetype_id == "":
		content.add_child(_info_label("Choose an archetype first."))
		return

	var tree := _tree_def(tier)
	for node in tree.get("nodes", []):
		_build_node_row(content, tier, node)


func _tier_unlock_level(tier: String) -> int:
	match tier:
		"archetype":
			return GameDB.archetype_unlock_level()
		"specialization":
			return GameDB.specialization_unlock_level()
		"mastery":
			return GameDB.mastery_unlock_level()
	return 1


## The tree definition currently in scope for `tier` -- mirrors
## Combatant._tree_for(), which is private; this only runs once a branch
## choice (if any) has already been made, so it's always non-empty here.
func _tree_def(tier: String) -> Dictionary:
	match tier:
		"base":
			return GameDB.class_def(combatant.class_id)["trees"]["base"]
		"archetype", "specialization", "mastery":
			return GameDB.path_def(combatant.class_id, combatant.archetype_id)[tier]
	return {}


func _build_node_row(parent: VBoxContainer, tier: String, node: Dictionary) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)

	var name_label := Label.new()
	name_label.text = node["name"] + (" (entry)" if node.get("is_entry", false) else "")
	name_label.custom_minimum_size = Vector2(220, 0)
	row.add_child(name_label)

	var rank: int = combatant.node_rank(tier, node["id"])
	var max_rank: int = int(node["max_rank"])
	var rank_label := Label.new()
	rank_label.text = "%d/%d" % [rank, max_rank]
	rank_label.custom_minimum_size = Vector2(50, 0)
	row.add_child(rank_label)

	var desc_label := Label.new()
	desc_label.text = _node_description(node)
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(desc_label)

	var threshold: int = int(node["threshold"])
	if threshold > 0 and combatant.spent_points(tier) < threshold:
		var req_label := Label.new()
		req_label.text = "needs %d spent" % threshold
		req_label.add_theme_color_override("font_color", Color(0.85, 0.5, 0.3))
		row.add_child(req_label)

	var btn := Button.new()
	if rank >= max_rank:
		btn.text = "MAX"
		btn.disabled = true
	else:
		btn.text = "+"
		btn.disabled = not _can_spend(tier, node)
		var node_id: String = node["id"]
		btn.pressed.connect(func(): _on_spend(tier, node_id))
	row.add_child(btn)


func _build_branch_row(parent: VBoxContainer, tier: String, branch: Dictionary) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)

	var name_label := Label.new()
	name_label.text = branch["name"]
	name_label.custom_minimum_size = Vector2(220, 0)
	row.add_child(name_label)

	var entry_node := _entry_node(branch)
	var desc_label := Label.new()
	desc_label.text = "Grants: " + _node_description(entry_node) if not entry_node.is_empty() else ""
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(desc_label)

	var btn := Button.new()
	btn.text = "Choose"
	btn.disabled = combatant.unspent_points(tier) <= 0 or entry_node.is_empty()
	var branch_id: String = branch["id"]
	var entry_id: String = entry_node.get("id", "")
	btn.pressed.connect(func(): _on_choose(tier, branch_id, entry_id))
	row.add_child(btn)


func _entry_node(tree: Dictionary) -> Dictionary:
	for n in tree.get("nodes", []):
		if n.get("is_entry", false):
			return n
	return {}


func _node_description(node: Dictionary) -> String:
	if node.has("grants_skill"):
		var s: Dictionary = node["grants_skill"]
		return "Skill -- %s (%.1fs cooldown, %d MP)" % [s["name"], float(s["cooldown"]), int(s["mp_cost"])]
	var e: Dictionary = node["effect"]
	return "+%s %s per rank" % [str(e["per_rank"]), e["stat"]]


func _can_spend(tier: String, node: Dictionary) -> bool:
	if combatant.unspent_points(tier) <= 0:
		return false
	if combatant.node_rank(tier, node["id"]) >= int(node["max_rank"]):
		return false
	if int(node["threshold"]) > combatant.spent_points(tier):
		return false
	return true


func _info_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _on_spend(tier: String, node_id: String) -> void:
	combatant.spend_point(tier, node_id)
	refresh()


func _on_choose(tier: String, branch_id: String, entry_node_id: String) -> void:
	combatant.spend_point(tier, entry_node_id, branch_id)
	refresh()


func _populate_respec() -> void:
	if _respec_option.item_count == 0:
		var ids: Array = GameDB.classes.keys()
		ids.sort()
		_respec_class_ids = ids
		for id in ids:
			_respec_option.add_item(GameDB.classes[id]["name"])
	_respec_option.selected = _respec_class_ids.find(combatant.class_id)

	var in_town := _is_in_town()
	_respec_option.disabled = not in_town
	if in_town:
		var cost := combatant.respec_cost()
		var affordable := party != null and party.gold >= cost
		_respec_button.disabled = not affordable
		_respec_cost_label.text = "Cost: %d gold (party has %d)" % [cost, party.gold if party != null else 0]
		if not affordable:
			_respec_cost_label.text += " -- not enough gold"
	else:
		_respec_button.disabled = true
		_respec_cost_label.text = "Respec is only available in town."


func _on_respec_pressed() -> void:
	if not _is_in_town() or party == null:
		return
	var cost := combatant.respec_cost()
	if not party.spend_gold(cost):
		return
	var new_class_id: String = _respec_class_ids[_respec_option.selected]
	combatant.respec(new_class_id)
	refresh()


## Whether `body` is currently standing in one of `town_zones` --
## DESIGN.md's "respec only at select locations, like towns". No real
## town/settlement exists yet; GameWorld hands over a single placeholder
## RespecZone2D standing in for one.
func _is_in_town() -> bool:
	if body == null:
		return false
	for zone in town_zones:
		if is_instance_valid(zone) and zone.get_overlapping_bodies().has(body):
			return true
	return false


# --------------------------------------------------------- Talent loadouts
## DESIGN.md's "15 named, saved talent loadouts per character... search is
## case-insensitive... view/save/rename/duplicate/overwrite/delete are all
## free and available anywhere -- it's specifically activating a different
## loadout... that costs the switching fee above and requires the NPC."

func _build_loadouts_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Loadouts"
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)

	_loadout_list = ItemList.new()
	_loadout_list.custom_minimum_size = Vector2(0, 220)
	_loadout_list.item_selected.connect(func(_i): _populate_loadouts())
	content.add_child(_loadout_list)

	var name_row := HBoxContainer.new()
	content.add_child(name_row)
	var name_label := Label.new()
	name_label.text = "Name:"
	name_row.add_child(name_label)
	_loadout_name_edit = LineEdit.new()
	_loadout_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_loadout_name_edit)

	var action_row := HBoxContainer.new()
	content.add_child(action_row)

	var save_btn := Button.new()
	save_btn.text = "Save as new"
	save_btn.pressed.connect(_on_save_loadout_pressed)
	action_row.add_child(save_btn)

	var overwrite_btn := Button.new()
	overwrite_btn.text = "Overwrite selected"
	overwrite_btn.pressed.connect(_on_overwrite_loadout_pressed)
	action_row.add_child(overwrite_btn)

	var rename_btn := Button.new()
	rename_btn.text = "Rename selected"
	rename_btn.pressed.connect(_on_rename_loadout_pressed)
	action_row.add_child(rename_btn)

	var duplicate_btn := Button.new()
	duplicate_btn.text = "Duplicate selected"
	duplicate_btn.pressed.connect(_on_duplicate_loadout_pressed)
	action_row.add_child(duplicate_btn)

	var delete_btn := Button.new()
	delete_btn.text = "Delete selected"
	delete_btn.pressed.connect(_on_delete_loadout_pressed)
	action_row.add_child(delete_btn)

	var activate_row := HBoxContainer.new()
	content.add_child(activate_row)
	_activate_loadout_button = Button.new()
	_activate_loadout_button.text = "Activate selected"
	_activate_loadout_button.pressed.connect(_on_activate_loadout_pressed)
	activate_row.add_child(_activate_loadout_button)
	_loadout_status_label = Label.new()
	activate_row.add_child(_loadout_status_label)

	return scroll


func _selected_loadout_name() -> String:
	var selected := _loadout_list.get_selected_items()
	if selected.is_empty():
		return ""
	return _loadout_list.get_item_text(selected[0])


func _populate_loadouts() -> void:
	## Compared against the raw stored name below, not the displayed label
	## (which has a " (Class)" suffix appended) -- see _raw_selected_loadout_name().
	var keep_selected := _raw_selected_loadout_name()
	_loadout_list.clear()
	for loadout in combatant.loadouts:
		_loadout_list.add_item("%s (%s)" % [loadout["name"], GameDB.class_def(loadout["class_id"])["name"]])
	for i in combatant.loadouts.size():
		if String(combatant.loadouts[i]["name"]) == keep_selected:
			_loadout_list.select(i)
			break

	var in_town := _is_in_town()
	var selected_raw := _raw_selected_loadout_name()
	if selected_raw == "":
		_activate_loadout_button.disabled = true
		_loadout_status_label.text = "%d / %d loadouts saved" % [combatant.loadouts.size(), Combatant.MAX_LOADOUTS]
		return

	var cost := combatant.respec_cost()
	var affordable := party != null and party.gold >= cost
	_activate_loadout_button.disabled = not (in_town and affordable)
	if not in_town:
		_loadout_status_label.text = "Activating is only available in town."
	elif not affordable:
		_loadout_status_label.text = "Cost: %d gold (party has %d) -- not enough gold" % [cost, party.gold if party != null else 0]
	else:
		_loadout_status_label.text = "Cost: %d gold (party has %d)" % [cost, party.gold]


## The ItemList label includes the display class name (see
## _populate_loadouts()); the actual loadout name is a prefix up to the
## first " (" -- matches the format built above exactly.
func _raw_selected_loadout_name() -> String:
	var label := _selected_loadout_name()
	if label == "":
		return ""
	var paren := label.rfind(" (")
	return label.substr(0, paren) if paren != -1 else label


func _on_save_loadout_pressed() -> void:
	if combatant.save_loadout(_loadout_name_edit.text):
		_loadout_name_edit.text = ""
	_populate_loadouts()


func _on_overwrite_loadout_pressed() -> void:
	var target := _raw_selected_loadout_name()
	if target != "":
		combatant.save_loadout(target, true)
	_populate_loadouts()


func _on_rename_loadout_pressed() -> void:
	var target := _raw_selected_loadout_name()
	if target != "" and combatant.rename_loadout(target, _loadout_name_edit.text):
		_loadout_name_edit.text = ""
	_populate_loadouts()


func _on_duplicate_loadout_pressed() -> void:
	var target := _raw_selected_loadout_name()
	if target != "" and combatant.duplicate_loadout(target, _loadout_name_edit.text):
		_loadout_name_edit.text = ""
	_populate_loadouts()


func _on_delete_loadout_pressed() -> void:
	var target := _raw_selected_loadout_name()
	if target != "":
		combatant.delete_loadout(target)
	_populate_loadouts()


## Gated exactly like a full respec (_on_respec_pressed()) -- same town
## requirement, same switching fee charged against the shared party
## wallet -- since DESIGN.md calls out loadout activation as costing
## "the same switching fee as a full respec and requir[ing] the same
## town NPC."
func _on_activate_loadout_pressed() -> void:
	var target := _raw_selected_loadout_name()
	if target == "" or not _is_in_town() or party == null:
		return
	var cost := combatant.respec_cost()
	if not party.spend_gold(cost):
		return
	combatant.activate_loadout(target)
	refresh()
