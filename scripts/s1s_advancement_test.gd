extends SceneTree

const MainScript = preload("res://scripts/main.gd")
var failed := false

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var game = MainScript.new(); root.add_child(game)
	await process_frame; await process_frame
	game.save_dir = "user://s1s_test/"
	for index in range(4):
		game.combat.select_weapon(index)
		var path: Dictionary = game.advancement.path_for(index)
		var weapon_id := str(path.weapon)
		game.condition.weapon_skills[weapon_id] = 3
		var unrelated := {"glen":25,"gandharva":25,"silver_scale":25,"ure":25}
		unrelated[str(path.faction)] = 0
		_check(not game.advancement.eligible_first(weapon_id, game.condition, unrelated), "%s ignores other faction reputation" % path.weapon)
		unrelated[str(path.faction)] = 25
		_check(game.advancement.eligible_first(weapon_id, game.condition, unrelated), "%s accepts bound faction reputation" % path.weapon)
	game.combat.select_weapon(1)
	var weapon_id := str(game.combat.weapons[1].id)
	game.condition.weapon_skills[weapon_id] = 3
	game.faction_relations.reputation = {"glen":25,"gandharva":0,"silver_scale":0,"ure":0}
	_check(not game._choose_promotion(0), "unbound faction promotion rejected")
	game.faction_relations.reputation.silver_scale = 25
	game._toggle_advancement_panel()
	_check(game.advancement_status.text.contains("은저울 exclusive") and game.advancement_status.text.contains("은저울 reputation 25/25"), "promotion UI identifies exclusive faction and threshold")
	_check(game._choose_promotion(0), "bound reputation and mastery unlock first promotion")
	game.condition.weapon_skills[weapon_id] = 6
	game.faction_relations.reputation.silver_scale = 50
	_check(not game._choose_second_promotion(), "second promotion rejected without follow-up event")
	var group: Dictionary = game.faction_patrols.groups.silver_scale
	game.player.global_position = group.root.global_position
	_check(game._start_faction_follow_up(), "outpost visit starts faction follow-up")
	_check(game._choose_faction_follow_up(1), "two-choice follow-up records selected outcome")
	_check(bool(game.advancement_events.silver_scale_balance_ledger.completed) and str(game.advancement_events.silver_scale_balance_ledger.choice) == "clear_debt", "follow-up completion and choice recorded")
	game.faction_relations.reputation.silver_scale = 0; game.faction_relations.reputation.glen = 50
	_check(not game.advancement.eligible_second(1, game.condition, game.faction_relations.reputation, game.advancement_state[weapon_id], game.advancement_events), "second promotion ignores other faction reputation")
	game.faction_relations.reputation.silver_scale = 50; game.faction_relations.reputation.glen = 25
	_check(game.advancement.eligible_second(1, game.condition, game.faction_relations.reputation, game.advancement_state[weapon_id], game.advancement_events), "mastery, bound reputation and recorded event unlock second promotion")
	_check(game._choose_second_promotion(), "second promotion accepted after follow-up")
	var saved := game._capture_save_state()
	_check(game._save_game("1"), "promotion and event state saved")
	game.advancement_state.clear(); game.advancement_events.clear(); game.combat.second_promotion_techniques.clear()
	_check(game._load_game("1"), "promotion and event state loaded")
	_check(_same(game.advancement_state, saved.advancement) and _same(game.advancement_events, saved.advancement_events) and game.combat.second_promotion_techniques.has(weapon_id), "promotion and event choice save round trip")
	if DisplayServer.get_name() != "headless":
		game.combat.select_weapon(1); game.advancement_state.clear(); game.condition.weapon_skills[weapon_id] = 3
		game.faction_relations.reputation = {"glen":25,"gandharva":0,"silver_scale":0,"ure":0}
		game.advancement_events.clear(); game.active_advancement_event = ""
		game.advancement_panel.visible = true; game._refresh_advancement_panel(); await process_frame; await process_frame
		var image: Image = game.get_viewport().get_texture().get_image()
		var err := image.save_png("res://screenshots/s1s_promotion_faction_locked.png")
		print("S1S_CAPTURE faction_locked error=%d" % err); _check(err == OK, "faction-specific promotion capture saved")
		game.condition.weapon_skills[weapon_id] = 6; game.faction_relations.reputation.silver_scale = 50; game._choose_promotion(0)
		game.advancement_events.silver_scale_balance_ledger = {"completed":true,"choice":"clear_debt","outcome":"장부 매듭 해제"}
		game.advancement_state[weapon_id].erase("second_promotion")
		game._refresh_advancement_panel(); await process_frame; await process_frame
		image = game.get_viewport().get_texture().get_image()
		err = image.save_png("res://screenshots/s1s_second_promotion_ready.png")
		print("S1S_CAPTURE second_ready error=%d" % err); _check(err == OK, "follow-up-ready promotion capture saved")
	print("S1S_RESULT_%s" % ("PASS" if not failed else "FAIL"))
	quit(1 if failed else 0)

func _check(ok: bool, label: String) -> void:
	print("S1S_CHECK %s result=%s" % [label, "PASS" if ok else "FAIL"])
	if not ok: failed = true

func _same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size(): return false
		for key in a:
			if not b.has(key) or not _same(a[key], b[key]): return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for i in range(a.size()):
			if not _same(a[i], b[i]): return false
		return true
	if (a is int or a is float) and (b is int or b is float): return is_equal_approx(float(a), float(b))
	return a == b
