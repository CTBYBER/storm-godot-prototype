extends SceneTree
const MainScript = preload("res://scripts/main.gd")
var failed := false
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	var game = MainScript.new(); root.add_child(game)
	await process_frame; await process_frame
	game.save_dir = "user://s1q_test/"
	var weapon_id: String = str(game.combat.weapons[0].get("id", ""))
	_check(not game._choose_promotion(0), "locked first promotion denied")
	game._toggle_advancement_panel()
	_check(game.advancement_status.text.contains("LOCKED") and game.advancement_status.text.contains("mastery 1/3"), "promotion window shows locked requirements")
	game.condition.weapon_skills[weapon_id] = 3
	game.faction_relations.reputation.glen = 25
	game._toggle_advancement_panel()
	await process_frame
	_check(game.advancement.eligible_first(weapon_id, game.condition, game.faction_relations.reputation), "mastery and faction requirement accepted")
	game._refresh_advancement_panel()
	_check(game.advancement_status.text.contains("READY") and game.advancement_status.text.contains("reputation 25/25"), "promotion window shows ready requirements")
	game.save_notice_left = 0.0
	game._refresh_advancement_panel()
	await process_frame
	var image: Image
	if DisplayServer.get_name() != "headless": image = get_root().get_viewport().get_texture().get_image()
	if image != null:
		var window_error := image.save_png("res://screenshots/s1q_promotion_window.png")
		print("S1Q_CAPTURE promotion_window error=%d" % window_error)
	else:
		print("S1Q_CAPTURE promotion_window unavailable_in_headless")
	_check(game._choose_promotion(1), "eligible first promotion selected")
	var choice: Dictionary = game.advancement_state[weapon_id]
	_check(choice.id == "guarded_blade" and game.combat.promotion_variants[weapon_id].slot == "q", "choice changes existing Q slot")
	var before_count: int = int(game.combat.action_counts.q)
	game.combat.use_slot("q")
	await process_frame
	_check(int(game.combat.action_counts.q) == before_count + 1 and str(game.combat.last_message).contains("Sheltering Cut"), "modified Q technique used")
	game._save_notice("Modified technique used: Sheltering Cut")
	await process_frame
	image = null
	if DisplayServer.get_name() != "headless": image = get_root().get_viewport().get_texture().get_image()
	if image != null:
		var skill_error := image.save_png("res://screenshots/s1q_modified_skill.png")
		print("S1Q_CAPTURE modified_skill error=%d" % skill_error)
	else:
		print("S1Q_CAPTURE modified_skill unavailable_in_headless")
	var saved: Dictionary = game._capture_save_state()
	_check(game._save_game("1"), "promotion save written")
	game.advancement_state.clear(); game.combat.promotion_variants.clear()
	_check(game._load_game("1"), "promotion save loaded")
	_check(game.advancement_state == saved.advancement and game.combat.promotion_variants.has(weapon_id), "promotion state round trip")
	if game.advancement_state != saved.advancement: print("S1Q_DEBUG saved=%s loaded=%s" % [JSON.stringify(saved.advancement), JSON.stringify(game.advancement_state)])
	if not game.combat.promotion_variants.has(weapon_id): print("S1Q_DEBUG variants=%s" % JSON.stringify(game.combat.promotion_variants))
	print("S1Q_RESULT_%s" % ("PASS" if not failed else "FAIL"))
	quit(1 if failed else 0)
func _check(ok: bool, label: String) -> void:
	print("S1Q_CHECK %s result=%s" % [label, "PASS" if ok else "FAIL"])
	if not ok: failed = true
