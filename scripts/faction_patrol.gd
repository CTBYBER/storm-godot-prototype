extends Node3D

signal player_reaction(faction_id: String, reaction: String)

const DATA_PATH := "res://data/faction_patrols.json"

var config: Dictionary = {}
var faction_relations: Node
var player: CharacterBody3D
var groups: Dictionary = {}
var encounter_timers: Dictionary = {}
var player_timers: Dictionary = {}
var elapsed := 0.0
var gather_timers: Dictionary = {}
var material_cache: Dictionary = {}
var encounters_enabled := true
var vp_labels: Dictionary = {}
var vp_fights: Dictionary = {}
var vp_tick := 0.0
var virtual_seconds := 0.0
var growth_log: Array[String] = []
var last_growth_minute := -1
var settlement_log_enabled := false
var forced_maximum := false
var player_settlement: Dictionary = {}
var player_market_trades := 0
var relation_scores: Dictionary = {}
var alliance_events: Array[String] = []
var player_vp_label: Label
var victory_panel: PanelContainer
var victory_label: Label
var winner_id := ""
var victory_hold_started := -1.0
var counter_target_id := ""
var counter_log_once := false
var player_village_attack_timer := 0.0
var player_truces: Dictionary = {}

func _ready() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed is Dictionary:
		config = parsed

func configure(target_player: CharacterBody3D, relations: Node, enable_encounters := true) -> void:
	player = target_player
	faction_relations = relations
	encounters_enabled = enable_encounters
	for definition in config.get("factions", []):
		_spawn_group(definition)
	for relation in faction_relations.config.get("initial_relations", []):
		var a := str(relation.get("a", ""))
		var b := str(relation.get("b", ""))
		if not a.is_empty() and not b.is_empty(): relation_scores[_pair_key(a, b)] = int(relation.get("score", 0))
	_build_vp_hud()
	print("FACTION_PATROLS_READY factions=%d members=%d" % [groups.size(), get_total_members()])
	_refresh_vp_hud()

func configure_s1i_test(log_growth := false, max_groups := false) -> void:
	settlement_log_enabled = log_growth
	forced_maximum = max_groups
	if max_groups:
		for faction_id in groups:
			_set_group_resources(str(faction_id), 25, "fps_setup")

func _spawn_group(definition: Dictionary) -> void:
	var faction_id := str(definition.get("id", ""))
	if faction_id.is_empty(): return
	var root := Node3D.new()
	root.name = "Patrol_" + faction_id
	var home: Vector2 = _point(definition.get("home", [0.0, 0.0]))
	root.position = Vector3(home.x, 0.0, home.y)
	add_child(root)
	var members: Array[Node3D] = []
	var size := clampi(int(config.get("group_size", 4)), 3, 5)
	for index in range(size):
		var member := _make_member(faction_id, index, Color(str(definition.get("color", "#887766"))))
		root.add_child(member)
		members.append(member)
	groups[faction_id] = {
		"definition": definition,
		"root": root,
		"members": members,
		"home": home,
		"resource": _point(definition.get("resource", [0.0, 0.0])),
		"heading_to_resource": true,
		"resources": int(config.get("settlement_initial_resources", 0)),
		"level": 1,
		"vp_fights": 0,
		"settlement": null,
		"combat_strength": float(definition.get("combat_strength", 1.0))
	}
	_build_settlement(faction_id, groups[faction_id])
	gather_timers[faction_id] = 0.0
	vp_fights[faction_id] = 0

func _make_member(faction_id: String, index: int, color: Color) -> Node3D:
	var member := Node3D.new()
	member.name = "%s_%02d" % [faction_id, index + 1]
	member.add_to_group("storm_faction_actors")
	var offsets := [Vector3(-0.55, 0.0, -0.35), Vector3(0.55, 0.0, -0.35), Vector3(-0.55, 0.0, 0.45), Vector3(0.55, 0.0, 0.45), Vector3(0.0, 0.0, 0.85)]
	member.position = offsets[index % offsets.size()]
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.22
	capsule.height = 1.25
	body.mesh = capsule
	body.position.y = 0.63
	var body_material := _material(color)
	body.material_override = body_material
	member.add_child(body)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17
	sphere.height = 0.34
	head.mesh = sphere
	head.position.y = 1.35
	head.material_override = _material(color.lightened(0.35))
	member.add_child(head)
	return member

func _material(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if material_cache.has(key): return material_cache[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material_cache[key] = material
	return material

func _point(raw: Variant) -> Vector2:
	if raw is Array and raw.size() >= 2: return Vector2(float(raw[0]), float(raw[1]))
	return Vector2.ZERO

func _process(delta: float) -> void:
	if groups.is_empty() or not winner_id.is_empty(): return
	var scale := float(config.get("time_scale", 1.0))
	var sim_delta := delta * scale
	for faction_id in player_truces.keys():
		player_truces[faction_id] = maxf(0.0, float(player_truces[faction_id]) - sim_delta)
		if float(player_truces[faction_id]) <= 0.0: player_truces.erase(faction_id)
	elapsed += sim_delta
	virtual_seconds += sim_delta
	vp_tick += sim_delta
	player_village_attack_timer = maxf(0.0, player_village_attack_timer - sim_delta)
	for faction_id in groups.keys():
		var group: Dictionary = groups[faction_id]
		_advance_patrol(str(faction_id), group, sim_delta)
		gather_timers[faction_id] = maxf(0.0, float(gather_timers[faction_id]) - sim_delta)
		player_timers[faction_id] = maxf(0.0, float(player_timers.get(faction_id, 0.0)) - sim_delta)
	for key in encounter_timers.keys(): encounter_timers[key] = maxf(0.0, float(encounter_timers[key]) - sim_delta)
	if vp_tick >= 1800.0:
		vp_tick = fposmod(vp_tick, 1800.0)
		_refresh_vp_hud()
	if fposmod(elapsed, 0.35) < sim_delta:
		if encounters_enabled: _check_faction_encounters()
		_check_player_encounters()
		_update_counter_pressure()
		_check_player_settlement_attack()
	_update_victory()
	_record_growth_minute()

func _advance_patrol(faction_id: String, group: Dictionary, delta: float) -> void:
	var root: Node3D = group.root
	var target: Vector2 = _strategic_target(faction_id, group)
	var current := Vector2(root.position.x, root.position.z)
	var difference := target - current
	if difference.length() <= 0.3:
		if bool(group.heading_to_resource):
			if float(gather_timers[faction_id]) <= 0.0:
				_set_group_resources(faction_id, int(group.resources) + int(config.get("gather_resource", 1)), "gather")
				gather_timers[faction_id] = float(config.get("gather_seconds", 2.5))
				group.heading_to_resource = false
		else:
			group.heading_to_resource = true
		return
	var step := minf(difference.length(), float(config.get("patrol_speed", 1.15)) * delta)
	var next := current + difference.normalized() * step
	root.position.x = next.x
	root.position.z = next.y
	if difference.length() > 0.01:
		root.look_at(Vector3(target.x, root.position.y, target.y), Vector3.UP)

func _build_settlement(faction_id: String, group: Dictionary) -> void:
	var settlement := Node3D.new()
	settlement.name = "Settlement_" + faction_id
	settlement.position = group.root.position + Vector3(0.0, 0.02, 0.0)
	add_child(settlement)
	var color := Color(str(group.definition.get("color", "#887766")))
	var parts: Array[MeshInstance3D] = []
	for index in range(3):
		var part := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = [Vector3(1.6, 0.12, 1.6), Vector3(1.05, 0.72, 1.05), Vector3(0.22, 1.6, 0.22)][index]
		part.mesh = mesh
		part.position.y = [0.08, 0.48, 1.05][index]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color.darkened(0.12 * index)
		part.material_override = mat
		settlement.add_child(part)
		parts.append(part)
	group.settlement = {"root": settlement, "parts": parts}
	groups[faction_id] = group
	_update_settlement_visual(faction_id)

func _set_group_resources(faction_id: String, value: int, reason: String) -> void:
	if not groups.has(faction_id): return
	var group: Dictionary = groups[faction_id]
	var old_level := int(group.level)
	group.resources = maxi(0, value)
	var thresholds: Array = config.get("settlement_resource_thresholds", [10, 25])
	var level := 1
	for threshold in thresholds:
		if int(group.resources) >= int(threshold): level += 1
	group.level = mini(level, int(config.get("settlement_max_level", 3)))
	if int(group.level) > old_level:
		var members: Array = group.members
		while members.size() < int(config.get("max_members_per_group", 6)) and int(group.level) > old_level:
			members.append(_make_member(faction_id, members.size(), Color(str(group.definition.get("color", "#887766")))))
			group.root.add_child(members.back())
			old_level += 1
		group.members = members
		print("SETTLEMENT_LEVEL faction=%s level=%d resources=%d members=%d reason=%s" % [faction_id, int(group.level), int(group.resources), members.size(), reason])
	elif int(group.level) < old_level:
		print("SETTLEMENT_LEVEL faction=%s level=%d resources=%d members=%d reason=%s" % [faction_id, int(group.level), int(group.resources), get_group_members(faction_id), reason])
	groups[faction_id] = group
	_update_settlement_visual(faction_id)
	_refresh_vp_hud()

func _update_settlement_visual(faction_id: String) -> void:
	if not groups.has(faction_id): return
	var settlement: Dictionary = groups[faction_id].settlement
	if settlement.is_empty(): return
	var level := int(groups[faction_id].level)
	for index in range(3): settlement.parts[index].visible = index < level

func _build_vp_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(1010, 8)
	panel.custom_minimum_size = Vector2(258, 116)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 1)
	panel.add_child(stack)
	var title := Label.new()
	title.text = "v11 VP · 현 조각"
	title.add_theme_font_size_override("font_size", 12)
	stack.add_child(title)
	for faction_id in groups:
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 10)
		vp_labels[str(faction_id)] = label
		stack.add_child(label)
	player_vp_label = Label.new()
	player_vp_label.add_theme_font_size_override("font_size", 10)
	stack.add_child(player_vp_label)
	layer.add_child(panel)
	victory_panel = PanelContainer.new()
	victory_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	victory_panel.custom_minimum_size = Vector2(440, 150)
	victory_panel.visible = false
	var result_stack := VBoxContainer.new()
	victory_panel.add_child(result_stack)
	victory_label = Label.new()
	victory_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	victory_label.add_theme_font_size_override("font_size", 24)
	result_stack.add_child(victory_label)
	var result_hint := Label.new()
	result_hint.text = "Enter를 눌러 다시 시작"
	result_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_stack.add_child(result_hint)
	layer.add_child(victory_panel)

func _refresh_vp_hud() -> void:
	var player_score := get_player_vp()
	for faction_id in groups:
		if not vp_labels.has(faction_id): continue
		var group: Dictionary = groups[faction_id]
		var weights: Dictionary = group.definition.get("vp_weights", {})
		var land := float(weights.get("land", 0.0)) if int(group.level) > 0 else 0.0
		var people := floori(float(get_group_members(str(faction_id))) / 6.0) * float(weights.get("people", 0.0))
		var valor := int(vp_fights.get(faction_id, 0)) * float(weights.get("valor", 0.0))
		var total := land + people + valor
		if player_settlement.get("owner_id", "") == faction_id:
			total += player_score
		vp_labels[faction_id].text = "%s  %.1f VP" % [faction_id, total]
	if player_vp_label != null:
		var owner_name := "고을" if str(player_settlement.get("owner_id", "player")) == "player" else str(player_settlement.get("owner_id", ""))
		var stalls := mini(3, floori(float(player_settlement.get("resources", 0)) / 25.0))
		player_vp_label.text = "플레이어·%s  %.1f VP · 장터 %d/2 · 교역 %d/6" % [owner_name, player_score, stalls, player_market_trades]

func place_player_flag(position: Vector3) -> bool:
	if not player_settlement.is_empty(): return false
	if absf(position.x) > 9.8 or absf(position.z) > 8.0: return false
	if Vector2(position.x, position.z).distance_to(Vector2(0.0, -3.4)) < 5.0: return false
	for tree in get_tree().get_nodes_in_group("storm_trees"):
		if tree is Node3D and Vector2(position.x, position.z).distance_to(Vector2(tree.position.x, tree.position.z)) < 2.0: return false
	for group in groups.values():
		if Vector2(position.x, position.z).distance_to(Vector2(group.home.x, group.home.y)) < 4.2: return false
	var root := Node3D.new()
	root.name = "PlayerVillage"
	root.position = Vector3(position.x, 0.02, position.z)
	add_child(root)
	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 1.0
	base_mesh.bottom_radius = 1.25
	base_mesh.height = 0.18
	base.mesh = base_mesh
	base.material_override = _material(Color("#b38a52"))
	root.add_child(base)
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.045
	pole_mesh.bottom_radius = 0.07
	pole_mesh.height = 2.5
	pole.mesh = pole_mesh
	pole.position = Vector3(0.0, 1.25, 0.0)
	pole.material_override = _material(Color("#4a3325"))
	root.add_child(pole)
	var flag := MeshInstance3D.new()
	var flag_mesh := BoxMesh.new()
	flag_mesh.size = Vector3(0.9, 0.55, 0.06)
	flag.mesh = flag_mesh
	flag.position = Vector3(0.43, 2.05, 0.0)
	flag.material_override = _material(Color("#e1bd62"))
	root.add_child(flag)
	var owner: String = "player" if faction_relations.affiliation_id.is_empty() else str(faction_relations.affiliation_id)
	player_settlement = {"root": root, "owner_id": owner, "resources": 0, "durability": 3, "position": Vector2(position.x, position.z)}
	print("PLAYER_FLAG_PLACED owner=%s x=%.1f z=%.1f" % [owner, position.x, position.z])
	_refresh_vp_hud()
	return true

func deposit_player_resources(amount: int) -> float:
	if player_settlement.is_empty() or amount <= 0: return get_player_vp()
	if is_instance_valid(player) and player.global_position.distance_to(player_settlement.root.global_position) > 3.5: return get_player_vp()
	player_settlement.resources = int(player_settlement.resources) + amount
	player_market_trades += 1
	print("PLAYER_SETTLEMENT_DEPOSIT amount=%d stored=%d vp=%.1f" % [amount, int(player_settlement.resources), get_player_vp()])
	_check_special_victory()
	_refresh_vp_hud()
	return get_player_vp()

func get_player_vp() -> float:
	if player_settlement.is_empty(): return 0.0
	return 1.0 + float(player_settlement.resources)

func _strategic_target(faction_id: String, group: Dictionary) -> Vector2:
	if counter_target_id == faction_id and not player_settlement.is_empty():
		return player_settlement.position
	return group.resource if bool(group.heading_to_resource) else group.home

func _update_counter_pressure() -> void:
	if player_settlement.is_empty(): return
	var owner_id := str(player_settlement.owner_id)
	var player_score := get_player_vp()
	if not owner_id.is_empty() and owner_id != "player":
		player_score += _faction_base_vp(owner_id)
	var best_id := ""
	var best_score := -1.0
	for faction_id in groups:
		if str(faction_id) == owner_id: continue
		var score := _faction_base_vp(str(faction_id))
		if score > best_score:
			best_score = score
			best_id = str(faction_id)
	if player_score > best_score and not best_id.is_empty():
		counter_target_id = best_id
		if not counter_log_once:
			print("S1J_COUNTER_TARGET faction=%s player_vp=%.1f leader_vp=%.1f" % [best_id, player_score, best_score])
			counter_log_once = true
	else:
		counter_target_id = ""
		counter_log_once = false

func _faction_base_vp(faction_id: String) -> float:
	if not groups.has(faction_id): return 0.0
	var group: Dictionary = groups[faction_id]
	var weights: Dictionary = group.definition.get("vp_weights", {})
	return (float(weights.get("land", 0.0)) if int(group.level) > 0 else 0.0) + floori(float(get_group_members(faction_id)) / 6.0) * float(weights.get("people", 0.0)) + int(vp_fights.get(faction_id, 0)) * float(weights.get("valor", 0.0))

func _check_player_settlement_attack() -> void:
	if player_settlement.is_empty() or counter_target_id.is_empty() or player_village_attack_timer > 0.0: return
	var group: Dictionary = groups.get(counter_target_id, {})
	if group.is_empty(): return
	var location: Vector3 = group.root.global_position
	if Vector2(location.x, location.z).distance_to(player_settlement.position) > 2.1: return
	player_settlement.durability = int(player_settlement.durability) - 1
	player_village_attack_timer = 5.0
	print("S1J_PLAYER_VILLAGE_HIT faction=%s durability=%d" % [counter_target_id, int(player_settlement.durability)])
	if int(player_settlement.durability) <= 0:
		var root: Node3D = player_settlement.root
		root.queue_free()
		player_settlement.clear()
		_finish_game("defeat", counter_target_id)

func _update_victory() -> void:
	if not winner_id.is_empty() or player_settlement.is_empty(): return
	var score := get_player_vp()
	var owner_id := str(player_settlement.owner_id)
	if owner_id != "player": score += _faction_base_vp(owner_id)
	if score >= 100.0:
		if victory_hold_started < 0.0: victory_hold_started = virtual_seconds
		if virtual_seconds - victory_hold_started >= 1800.0: _finish_game("victory", owner_id)
	else:
		victory_hold_started = -1.0

func _check_special_victory() -> bool:
	if not winner_id.is_empty() or player_settlement.is_empty(): return false
	var market_count := mini(3, floori(float(player_settlement.resources) / 25.0))
	if market_count >= 2 and player_market_trades >= 6:
		_finish_game("special_market", str(player_settlement.get("owner_id", "player")))
		return true
	return false

func change_faction_relation(a: String, b: String, delta: int, reason: String) -> int:
	var key := _pair_key(a, b)
	var player_pair := a == "player" or b == "player"
	var faction_id := b if a == "player" else a
	if player_pair and not faction_relations.reputation.has(faction_id): return 0
	if not player_pair and not relation_scores.has(key): return 0
	var before := int(faction_relations.reputation[faction_id]) if player_pair else int(relation_scores[key])
	var after := clampi(before + delta, -100, 100)
	relation_scores[key] = after
	if player_pair: faction_relations.change_reputation(faction_id, after - before, reason)
	var allied_min := int(faction_relations.config.get("relationship_thresholds", {}).get("allied_min", 60))
	var hostile_max := int(faction_relations.config.get("relationship_thresholds", {}).get("hostile_max", -31))
	if before < allied_min and after >= allied_min:
		alliance_events.append("ALLIANCE a=%s b=%s score=%d reason=%s" % [a, b, after, reason])
		print(alliance_events.back())
	if before >= allied_min and after <= hostile_max:
		alliance_events.append("BETRAYAL a=%s b=%s score=%d reason=%s" % [a, b, after, reason])
		print(alliance_events.back())
	if player_pair and before > hostile_max and after <= hostile_max:
		alliance_events.append("HOSTILE a=%s b=%s score=%d reason=%s" % [a, b, after, reason])
		print(alliance_events.back())
	return after

func resolve_player_diplomacy(faction_id: String, action: String, wood: int) -> Dictionary:
	if not groups.has(faction_id) or faction_id == "ure": return {"ok": false, "reason": "no_diplomacy_target"}
	var score := int(faction_relations.reputation.get(faction_id, 0))
	var delta := 0
	var next_wood := wood
	var reason := ""
	match action:
		"trade":
			if wood < 3: return {"ok": false, "reason": "need_3_wood"}
			next_wood -= 3
			delta = 15
			reason = "player_trade"
		"truce":
			if score < 10: return {"ok": false, "reason": "truce_acceptance_threshold_10"}
			if has_active_truce(faction_id): return {"ok": false, "reason": "truce_already_active"}
			player_truces[faction_id] = 3600.0
			print("PLAYER_TRUCE faction=%s duration=3600 score=%d" % [faction_id, score])
		"alliance":
			if is_player_allied(faction_id): return {"ok": false, "reason": "already_allied"}
			if score < 40: return {"ok": false, "reason": "alliance_requires_40"}
			delta = 20
			reason = "player_alliance"
		"provoke":
			delta = -40
			reason = "player_provocation"
		_:
			return {"ok": false, "reason": "unknown_action"}
	if delta != 0: change_faction_relation("player", faction_id, delta, reason)
	var final_score := int(faction_relations.reputation.get(faction_id, 0))
	var state := "적대" if final_score <= -31 else ("동맹" if is_player_allied(faction_id) else "중립")
	var reaction := "attack" if state == "적대" else ("allied" if state == "동맹" else "greet" if final_score >= 60 else "neutral")
	if action == "truce": reaction = "ceasefire"
	print("PLAYER_DIPLOMACY faction=%s action=%s delta=%d score=%d state=%s" % [faction_id, action, delta, final_score, state])
	return {"ok": true, "wood": next_wood, "status": state, "reaction": reaction}

func has_active_truce(faction_id: String) -> bool:
	return float(player_truces.get(faction_id, 0.0)) > 0.0

func is_player_allied(faction_id: String) -> bool:
	return int(faction_relations.reputation.get(faction_id, 0)) >= int(faction_relations.config.get("relationship_thresholds", {}).get("allied_min", 60))

func record_faction_betrayal(a: String, b: String, reason: String) -> int:
	var score := change_faction_relation(a, b, -40, reason)
	alliance_events.append("BETRAYAL_EVENT a=%s b=%s delta=-40 score=%d reason=%s" % [a, b, score, reason])
	print(alliance_events.back())
	return score

func _finish_game(result: String, winner: String) -> void:
	winner_id = winner
	var encounter := get_parent().get_node_or_null("GlennEncounter")
	if encounter != null:
		for enemy in encounter.enemies:
			if is_instance_valid(enemy): enemy.set_physics_process(false)
	if victory_panel != null:
		victory_label.text = "특수 승리 · 장터" if result == "special_market" else "승리" if result == "victory" else "패배 — %s의 견제에 고을이 무너졌다" % winner
		victory_panel.visible = true
	print("S1J_GAME_RESULT result=%s winner=%s" % [result, winner])

func _record_growth_minute() -> void:
	if not settlement_log_enabled: return
	var minute := int(floor(virtual_seconds / 60.0))
	if minute < 1: return
	if minute <= last_growth_minute: return
	last_growth_minute = minute
	var states: Array[String] = []
	for faction_id in groups:
		var group: Dictionary = groups[faction_id]
		states.append("%s:L%d/R%d/N%d" % [faction_id, int(group.level), int(group.resources), get_group_members(str(faction_id))])
	var line := "S1I_GAME_MINUTE minute=%d %s" % [minute, " ".join(states)]
	growth_log.append(line)
	print(line)

func _check_faction_encounters() -> void:
	var ids: Array = groups.keys()
	for i in range(ids.size()):
		for j in range(i + 1, ids.size()):
			var a := str(ids[i])
			var b := str(ids[j])
			if _relation_status(a, b) != "hostile": continue
			var ga: Dictionary = groups[a]
			var gb: Dictionary = groups[b]
			if ga.root.global_position.distance_to(gb.root.global_position) > float(config.get("encounter_radius", 2.8)): continue
			var key := _pair_key(a, b)
			if float(encounter_timers.get(key, 0.0)) > 0.0: continue
			resolve_encounter(a, b)
			encounter_timers[key] = float(config.get("encounter_cooldown", 8.0))

func _check_player_encounters() -> void:
	if not is_instance_valid(player): return
	for faction_id in groups.keys():
		if has_active_truce(str(faction_id)): continue
		if float(player_timers.get(faction_id, 0.0)) > 0.0: continue
		var group: Dictionary = groups[faction_id]
		if group.root.global_position.distance_to(player.global_position) > float(config.get("player_radius", 2.5)): continue
		var reaction := get_player_reaction(str(faction_id), int(faction_relations.reputation.get(faction_id, 0)))
		if reaction == "attack":
			var health := int(player.get_meta("health", 100))
			player.set_meta("health", maxi(0, health - int(config.get("player_attack_damage", 3))))
			print("FACTION_PLAYER_ATTACK faction=%s health=%d" % [faction_id, int(player.get_meta("health", 0))])
		elif reaction == "greet":
			print("FACTION_PLAYER_GREET faction=%s" % faction_id)
		elif reaction == "allied":
			print("FACTION_PLAYER_ALLIED faction=%s reputation=%d" % [faction_id, int(faction_relations.reputation.get(faction_id, 0))])
		player_reaction.emit(str(faction_id), reaction)
		player_timers[faction_id] = float(config.get("player_attack_cooldown", 1.5))

func get_player_reaction(faction_id: String, reputation_value: int) -> String:
	if has_active_truce(faction_id): return "ceasefire"
	if is_player_allied(faction_id): return "allied"
	var thresholds: Dictionary = config.get("player_reaction_thresholds", {})
	if reputation_value <= int(thresholds.get("hostile_max", -31)): return "attack"
	if reputation_value >= int(thresholds.get("greet_min", 60)): return "greet"
	return "ignore"

func _relation_status(a: String, b: String) -> String:
	var thresholds: Dictionary = faction_relations.config.get("relationship_thresholds", {})
	var dynamic_score: Variant = relation_scores.get(_pair_key(a, b), null)
	if dynamic_score != null:
		if int(dynamic_score) <= int(thresholds.get("hostile_max", -31)): return "hostile"
		if int(dynamic_score) >= int(thresholds.get("allied_min", 60)): return "allied"
		return "neutral"
	for relation in faction_relations.config.get("initial_relations", []):
		var first := str(relation.get("a", ""))
		var second := str(relation.get("b", ""))
		if not ((first == a and second == b) or (first == b and second == a)): continue
		var score := int(relation.get("score", 0))
		if score <= int(thresholds.get("hostile_max", -31)): return "hostile"
		if score >= int(thresholds.get("allied_min", 60)): return "allied"
		return "neutral"
	return "neutral"

func resolve_encounter(a: String, b: String) -> Dictionary:
	if not groups.has(a) or not groups.has(b): return {"result": "missing_group"}
	var status := _relation_status(a, b)
	if status != "hostile":
		print("FACTION_MEETING a=%s b=%s reaction=pass status=%s" % [a, b, status])
		return {"result": "pass", "status": status}
	var first: Dictionary = groups[a]
	var second: Dictionary = groups[b]
	var first_count := get_group_members(a)
	var second_count := get_group_members(b)
	if first_count == 0 or second_count == 0: return {"result": "no_members"}
	var first_power := float(first_count) * float(first.combat_strength) + float(first.resources) * 0.08
	var second_power := float(second_count) * float(second.combat_strength) + float(second.resources) * 0.08
	var winner := a if first_power >= second_power else b
	var loser := b if winner == a else a
	var defeated: Dictionary = groups[loser]
	var members: Array = defeated.members
	if members.size() > 3:
		var defeated_member: Node3D = members.pop_back()
		if is_instance_valid(defeated_member): defeated_member.queue_free()
	defeated.members = members
	groups[loser] = defeated
	var winning_group: Dictionary = groups[winner]
	var reward := int(config.get("battle_resource_reward", 3))
	_set_group_resources(winner, int(winning_group.resources) + reward, "battle_reward")
	winning_group = groups[winner]
	groups[winner] = winning_group
	defeated = groups[loser]
	_set_group_resources(loser, int(defeated.resources) - int(config.get("battle_resource_loss", 2)), "battle_loss")
	vp_fights[winner] = int(vp_fights.get(winner, 0)) + 1
	_refresh_vp_hud()
	faction_relations.change_reputation(winner, int(config.get("battle_reputation_reward", 3)), "patrol_victory")
	faction_relations.change_reputation(loser, int(config.get("battle_reputation_loss", -3)), "patrol_defeat")
	print("FACTION_MEETING a=%s b=%s reaction=fight winner=%s loser=%s remaining=%d resources=%d:%d" % [a, b, winner, loser, get_group_members(loser), int(groups[winner].resources), int(groups[loser].resources)])
	return {"result": "fight", "winner": winner, "loser": loser, "remaining": get_group_members(loser), "winner_resources": int(groups[winner].resources), "loser_resources": int(groups[loser].resources)}

func _pair_key(a: String, b: String) -> String:
	var ordered := [a, b]
	ordered.sort()
	return "%s|%s" % [ordered[0], ordered[1]]

func get_group_members(faction_id: String) -> int:
	if not groups.has(faction_id): return 0
	return (groups[faction_id].members as Array).size()

func get_total_members() -> int:
	var total := 0
	for faction_id in groups: total += get_group_members(str(faction_id))
	return total
