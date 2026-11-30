extends Control
## Placeholder front door: a Melvor-style dense debug browser over the real
## data (classes, wings, zones, progression) plus the updater, so there's
## something real to export and run while actual game scenes don't exist
## yet. Built entirely in code, no .tscn content, same pattern as Argos's
## scripts/ui/data_browser.gd.

var _version_label: RichTextLabel
var _update_status: RichTextLabel
var _update_button: Button
var _install_button: Button
var _updater: Updater
var _pending_download_url := ""


func _ready() -> void:
	GameDB.ensure_loaded()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var title := Label.new()
	title.text = "Guildbound"
	title.add_theme_font_size_override("font_size", 28)
	root.add_child(title)

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	tabs.add_child(_build_classes_tab())
	tabs.add_child(_build_wings_tab())
	tabs.add_child(_build_zones_tab())
	tabs.add_child(_build_progression_tab())
	tabs.add_child(_build_updater_tab())

	var errors := GameDB.validate()
	if not errors.is_empty():
		push_warning("Data problems:\n" + "\n".join(errors))


func _build_classes_tab() -> Control:
	var split := HSplitContainer.new()
	split.name = "Classes"
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(220, 0)
	split.add_child(list)
	var detail := RichTextLabel.new()
	detail.bbcode_enabled = true
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(detail)
	var ids: Array = GameDB.classes.keys()
	ids.sort()
	for id in ids:
		list.add_item(GameDB.classes[id]["name"])
	list.item_selected.connect(func(i): detail.text = _class_text(ids[i]))
	list.select(0)
	detail.text = _class_text(ids[0])
	return split


func _class_text(id: String) -> String:
	var c := GameDB.class_def(id)
	var s := "[font_size=24][b]%s[/b][/font_size]   %s line\n\n" % [c["name"], c["line"].capitalize()]
	s += "[i]%s[/i]\n\n" % c["mechanic"]
	s += "[b]Base stats[/b]\n"
	for k in GameDB.STAT_KEYS:
		s += "[code]%-4s %3d[/code]\n" % [k.to_upper(), int(c["base_stats"][k])]
	s += "\n[b]Resource:[/b] %s\n" % (c["resource"] if c.get("resource") != null else "—")
	s += "[b]Leans on:[/b] %s\n\n" % c["wing"].capitalize()
	s += "[b]Skills[/b]\n"
	for sk in c["skills"]:
		s += "[code]%-14s[/code] %s, power %.1f" % [sk["name"], sk["kind"], float(sk.get("power", 0.0))]
		if sk.get("cost", 0) > 0:
			s += " (%d %s)" % [sk["cost"], sk.get("cost_resource", "")]
		s += "\n"
	return s


func _build_wings_tab() -> Control:
	var split := HSplitContainer.new()
	split.name = "Wings"
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(220, 0)
	split.add_child(list)
	var detail := RichTextLabel.new()
	detail.bbcode_enabled = true
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(detail)
	var ids: Array = GameDB.wings.keys()
	ids.sort()
	for id in ids:
		list.add_item(GameDB.wings[id]["name"])
	list.item_selected.connect(func(i): detail.text = _wing_text(ids[i]))
	list.select(0)
	detail.text = _wing_text(ids[0])
	return split


func _wing_text(id: String) -> String:
	var w := GameDB.wing(id)
	var s := "[font_size=24][b]%s[/b][/font_size]\n\n" % w["name"]
	if not w.get("feeds", []).is_empty():
		s += "[b]Feeds:[/b] %s\n\n" % ", ".join(w["feeds"])
	s += "[b]Recipes[/b]\n"
	for r in w["recipes"]:
		s += "[code]%-16s[/code] %ds, sells %dg" % [r["name"], int(r["seconds"]), int(r["sell_price"])]
		if not r.get("inputs", {}).is_empty():
			var parts: Array = []
			for input_id in r["inputs"]:
				parts.append("%dx %s" % [int(r["inputs"][input_id]), input_id])
			s += "  needs " + ", ".join(parts)
		if r.has("requires_zone_clear"):
			s += "  [color=orange](locked until %s is cleared)[/color]" % r["requires_zone_clear"]
		if r.has("passive_effect"):
			var e: Dictionary = r["passive_effect"]
			s += "  [color=green](+%d%% %s)[/color]" % [int(e["percent"]), e["stat"]]
		s += "\n"
	return s


func _build_zones_tab() -> Control:
	var panel := RichTextLabel.new()
	panel.name = "Zones"
	panel.bbcode_enabled = true
	var s := ""
	for zid in GameDB.zones:
		var z := GameDB.zone(zid)
		s += "[font_size=24][b]%s[/b][/font_size]  (levels %d–%d)\n\n" % [z["name"], int(z["level_range"][0]), int(z["level_range"][1])]
		for lair in z["lairs"]:
			var species: Array = []
			for e in lair["encounters"]:
				species.append(GameDB.monster(zid, e["monster"])["name"])
			s += "[b]%s[/b] — %s\n" % [lair["name"], ", ".join(species)]
		s += "\n[b]Dungeon: %s[/b]\n" % z["dungeon"]["name"]
		for escort in GameDB.dungeon_escorts(zid):
			s += "  %dx %s\n" % [escort["count"], escort["monster"]["name"]]
		var boss: Dictionary = z["dungeon"]["boss"]
		s += "  Boss: %s (lvl %d), summons: %s\n" % [boss["name"], int(boss["level"]), ", ".join(boss.get("summons", []))]
	panel.text = s
	return panel


func _build_progression_tab() -> Control:
	var panel := RichTextLabel.new()
	panel.name = "Progression"
	panel.bbcode_enabled = true
	var cap := GameDB.level_cap()
	var s := "[b]Level cap:[/b] %d\n\n[b]XP curve[/b]\n" % cap
	for lvl in range(1, cap + 1):
		s += "[code]Lv%3d  %12d xp[/code]\n" % [lvl, GameDB.xp_to_reach(lvl)]
	panel.text = s
	return panel


func _build_updater_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Updater"
	_updater = Updater.new()
	_version_label = RichTextLabel.new()
	_version_label.bbcode_enabled = true
	_version_label.custom_minimum_size = Vector2(0, 40)
	_version_label.text = "[b]Current version:[/b] %s" % Updater.current_version()
	box.add_child(_version_label)
	_update_button = Button.new()
	_update_button.text = "Check for updates"
	_update_button.pressed.connect(_on_check_pressed)
	box.add_child(_update_button)
	_install_button = Button.new()
	_install_button.text = "Download && install update"
	_install_button.visible = false
	_install_button.pressed.connect(_on_install_pressed)
	box.add_child(_install_button)
	_update_status = RichTextLabel.new()
	_update_status.bbcode_enabled = true
	_update_status.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_update_status)
	add_child(_updater)
	return box


func _on_check_pressed() -> void:
	_update_status.text = "Checking %s ..." % Updater.RELEASES_API_URL
	_update_button.disabled = true
	_install_button.visible = false
	_updater.check_for_update(_on_update_checked)


func _on_update_checked(result: Dictionary) -> void:
	_update_button.disabled = false
	if result.has("error"):
		_update_status.text = "[color=red]%s[/color]" % result["error"]
		return
	if result["is_newer"]:
		_pending_download_url = result["download_url"]
		_install_button.visible = true
		_update_status.text = "[color=green]Update available: %s -> %s[/color]\n%s" % [Updater.current_version(), result["version"], result["download_url"]]
	else:
		_update_status.text = "Already on the latest version (%s)." % Updater.current_version()


func _on_install_pressed() -> void:
	_install_button.disabled = true
	_update_status.text = "Downloading update ..."
	_updater.download_and_install(_pending_download_url, _on_install_result)


func _on_install_result(result: Dictionary) -> void:
	if result.has("error"):
		_install_button.disabled = false
		_update_status.text = "[color=red]%s[/color]" % result["error"]
	# On success the game quits itself (see Updater._install_windows_update)
	# before this would ever run.
