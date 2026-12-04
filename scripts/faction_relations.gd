extends Node

signal changed

const DATA_PATH := "res://data/factions.json"
var config: Dictionary = {}
var factions: Array[Dictionary] = []
var reputation: Dictionary = {}
var affiliation_id := ""
var rank := ""
var captive_by := ""
var last_captor_released_by := ""
var captive_release_count := 0
var rows: Dictionary = {}
var join_buttons: Dictionary = {}
var player: Node
var hud_title: Label

func _ready() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed is Dictionary:
		config = parsed
		for item in parsed.get("factions", []):
			if item is Dictionary:
				factions.append(item)
				reputation[str(item.get("id", ""))] = 0
	assert(factions.size() == 4, "S1G needs four faction definitions")

func attach_player(target: Node) -> void:
	player = target
	player.set_meta("faction_relations", self)

func change_reputation(faction_id: String, amount: int, reason := "") -> int:
	if not reputation.has(faction_id): return 0
	var low := int(config.get("reputation_min", -100))
	var high := int(config.get("reputation_max", 100))
	reputation[faction_id] = clampi(int(reputation[faction_id]) + amount, low, high)
	if reason != "": print("FACTION_REPUTATION faction=%s delta=%d value=%d reason=%s" % [faction_id, amount, reputation[faction_id], reason])
	_refresh_ui()
	changed.emit()
	return int(reputation[faction_id])

func on_enemy_killed(killed_faction_id: String) -> void:
	if not reputation.has(killed_faction_id): return
	change_reputation(killed_faction_id, int(config.get("reputation_on_member_kill", -12)), "member_killed")
	for faction in factions:
		var id := str(faction.get("id", ""))
		if id != killed_faction_id and killed_faction_id in faction.get("enemy_factions", []):
			change_reputation(id, int(config.get("reputation_on_enemy_kill", 8)), "enemy_killed")

func can_join(faction_id: String) -> bool:
	return affiliation_id.is_empty() and reputation.has(faction_id) and int(reputation[faction_id]) >= int(config.get("recruitment_threshold", 30))

func join_faction(faction_id: String) -> bool:
	if not can_join(faction_id): return false
	affiliation_id = faction_id
	rank = str(config.get("join_rank", "일개병사"))
	var faction := _get_faction(faction_id)
	print("FACTION_JOINED id=%s name=%s rank=%s" % [faction_id, faction.get("name", faction_id), rank])
	for enemy_id in faction.get("enemy_factions", []):
		change_reputation(str(enemy_id), int(config.get("reputation_on_join_enemy", -20)), "joined_enemy")
	_refresh_ui()
	changed.emit()
	return true

func set_captive_by(faction_id: String) -> bool:
	if not reputation.has(faction_id): return false
	captive_by = faction_id
	print("FACTION_CAPTIVE captor=%s" % faction_id)
	return true

func record_release() -> String:
	if captive_by.is_empty(): return ""
	last_captor_released_by = captive_by
	captive_release_count += 1
	print("FACTION_RELEASE captor=%s count=%d" % [last_captor_released_by, captive_release_count])
	captive_by = ""
	return last_captor_released_by

func build_hud(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(1010, 112)
	panel.size = Vector2(258, 184)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	panel.add_child(stack)
	hud_title = Label.new()
	hud_title.add_theme_font_size_override("font_size", 14)
	stack.add_child(hud_title)
	for faction in factions:
		var id := str(faction.get("id", ""))
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 1)
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 11)
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(220, 10)
		bar.min_value = int(config.get("reputation_min", -100))
		bar.max_value = int(config.get("reputation_max", 100))
		bar.show_percentage = false
		row.add_child(bar)
		var join := Button.new()
		join.text = "가입 제안 수락 (J)"
		join.custom_minimum_size = Vector2(220, 22)
		join.pressed.connect(func(): join_faction(id))
		row.add_child(join)
		rows[id] = {"label": label, "bar": bar}
		join_buttons[id] = join
		stack.add_child(row)
	layer.add_child(panel)
	_refresh_ui()

func _refresh_ui() -> void:
	if hud_title != null:
		var current_name := str(config.get("starting_status", "무소속")) if affiliation_id.is_empty() else str(_get_faction(affiliation_id).get("name", affiliation_id)) + " · " + rank
		hud_title.text = "세력 평판 · " + current_name
	for faction in factions:
		var id := str(faction.get("id", ""))
		if not rows.has(id): continue
		var ui: Dictionary = rows[id]
		ui.label.text = "%s  %d" % [faction.get("name", id), int(reputation[id])]
		ui.bar.value = int(reputation[id])
		join_buttons[id].visible = can_join(id)
		join_buttons[id].disabled = not can_join(id)
		if affiliation_id == id:
			ui.label.text += " · " + rank

func _get_faction(faction_id: String) -> Dictionary:
	for faction in factions:
		if str(faction.get("id", "")) == faction_id: return faction
	return {}
