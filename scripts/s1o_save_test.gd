extends SceneTree

const MainScript = preload("res://scripts/main.gd")
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = MainScript.new()
	root.add_child(game)
	await process_frame
	await process_frame
	game.save_dir = "user://s1o_test/"
	game.player.global_position = Vector3(3.5, 0.0, -2.25)
	game.condition.apply_damage("torso", 9)
	game.condition.skills.weapon = 4
	game.condition.weapon_skills["W_환도"] = 3
	game.faction_relations.change_reputation("glen", 17, "s1o_test")
	game.faction_patrols.virtual_seconds = 247.5
	game.faction_patrols.groups.glen.resources = 42
	game.faction_patrols.groups.glen.level = 3
	game._hire_wanderer("hae-won", true)
	game.companions[0].global_position = Vector3(4.0, 0.0, 1.0)
	game.faction_patrols.place_player_flag(Vector3(0.0, 0.0, 7.0))
	game.faction_patrols.player_settlement.resources = 12
	var before: Dictionary = game._capture_save_state()
	var save_ok: bool = game._save_game("1")
	game.player.global_position = Vector3(-20.0, 0.0, 20.0)
	game.condition.apply_damage("torso", 8)
	game.faction_relations.change_reputation("glen", -17, "mutate")
	game.faction_patrols.virtual_seconds = 0.0
	game.faction_patrols.groups.glen.resources = 0
	game._restore_save_state(before)
	var after: Dictionary = game._capture_save_state()
	_check(save_ok and _same(before, after), "save-load state dictionary exact round trip")
	var bad := FileAccess.open("user://s1o_test/save_2.json", FileAccess.WRITE)
	bad.store_string(JSON.stringify({"version": 999, "player": {}})); bad.close()
	_check(not game._load_game("2"), "different save version rejected")
	# S1K mid-run checkpoint: preserve its post-combat injury/reputation/settlement/time state.
	game.condition.apply_damage("left_arm", 4)
	game.faction_relations.change_reputation("gandharva", 5, "s1k_resume")
	game.faction_patrols.virtual_seconds = 1800.0
	game.faction_patrols.groups.ure.resources = 31
	game.faction_patrols.set_process(false)
	game.faction_patrols.elapsed = 1200.0
	game.faction_patrols.vp_tick = 0.0
	for companion in game.companions: companion.set_physics_process(false)
	var s1k_before: Dictionary = game._capture_save_state()
	_check(game._save_game("3"), "S1K scenario mid-run checkpoint written")
	game.player.global_position = Vector3(99.0, 0.0, 99.0)
	game.faction_patrols.virtual_seconds = 0.0
	game._load_game("3")
	var s1k_after: Dictionary = game._capture_save_state()
	_check(_same(s1k_before, s1k_after), "S1K mid-run resumes at saved state")
	print("S1O_RESULT_%s" % ("PASS" if not failed else "FAIL"))
	quit(1 if failed else 0)

func _check(ok: bool, label: String) -> void:
	print("S1O_CHECK %s result=%s" % [label, "PASS" if ok else "FAIL"])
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

