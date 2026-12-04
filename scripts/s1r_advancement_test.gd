extends SceneTree
const MainScript = preload("res://scripts/main.gd")
var failed := false
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	var game = MainScript.new(); root.add_child(game)
	await process_frame; await process_frame
	game.save_dir = "user://s1r_test/"
	var weapon_id := str(game.combat.weapons[0].id)
	var paired_id := str(game.combat.weapons[1].id)
	game.condition.weapon_skills[weapon_id] = 6
	game.condition.weapon_skills[paired_id] = 2
	game.faction_relations.reputation.glen = 25
	game._toggle_advancement_panel()
	_check(game.advancement_status.text.contains("Stage 1") and game.advancement_status.text.contains("Stage 2"), "promotion window shows both stages")
	_check(game._choose_promotion(0), "eligible first promotion selected")
	_check(not game._choose_second_promotion(), "second promotion denied without linked requirement")
	game.condition.weapon_skills[paired_id] = 3
	_check(game.advancement.eligible_second(weapon_id, game.condition, game.faction_relations.reputation, {"id":"linking_blade"}, ""), "dual-weapon mastery requirement accepted")
	_check(game._choose_second_promotion(), "second promotion selected")
	var skill: Dictionary = game.combat.second_promotion_techniques[weapon_id]
	_check(skill.id == "twin_path_breaker", "class-linked technique assigned")
	if DisplayServer.get_name() != "headless":
		await process_frame; await process_frame
		var capture := game.get_viewport().get_texture().get_image()
		var capture_error := capture.save_png("res://screenshots/s1r_promotion_window.png")
		print("S1R_CAPTURE promotion_window error=%d" % capture_error)
	_check(game.combat.use_linked_technique(), "linked technique activated")
	_check(int(game.combat.action_counts.linked) == 1 and game.combat.last_message.contains("Twin-Path Breaker"), "linked technique activation recorded")
	var before: Dictionary = game._capture_save_state()
	_check(game._save_game("1"), "second promotion save written")
	game.advancement_state.clear(); game.combat.second_promotion_techniques.clear()
	_check(game._load_game("1"), "second promotion save loaded")
	_check(_same(game.advancement_state, before.advancement), "second promotion save state round trip")
	_check(game.combat.second_promotion_techniques.has(weapon_id), "second promotion technique restored")
	var faction_selected := {"id":"gate_spear"}
	game.condition.weapon_skills[paired_id] = 6
	game.condition.weapon_skills[weapon_id] = 2
	_check(not game.advancement.eligible_second(paired_id, game.condition, {"glen":50}, faction_selected, ""), "unaffiliated reputation does not pass alliance requirement")
	_check(game.advancement.eligible_second(paired_id, game.condition, {"glen":50}, faction_selected, "glen"), "faction alliance condition accepted")
	print("S1R_RESULT_%s" % ("PASS" if not failed else "FAIL"))
	quit(1 if failed else 0)
func _check(ok: bool, label: String) -> void:
	print("S1R_CHECK %s result=%s" % [label, "PASS" if ok else "FAIL"])
	if not ok: failed = true

func _same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return false
		for key in a:
			if not b.has(key) or not _same(a[key], b[key]): return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for index in range(a.size()):
			if not _same(a[index], b[index]): return false
		return true
	if a is float and b is int: return is_equal_approx(a, float(b))
	if a is int and b is float: return is_equal_approx(float(a), b)
	return a == b
