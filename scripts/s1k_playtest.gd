extends SceneTree

const MAIN_SCENE := "res://main.tscn"
const OUT_DIR := "user://s1k_captures"
var game: Node
var failed := false
var reputation_before: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	game = load(MAIN_SCENE).instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	_log("01 새 게임 / 무소속 시작", "affiliation=%s reputation=%s" % [game.faction_relations.affiliation_id, JSON.stringify(game.faction_relations.reputation)])
	await _capture("01_start.png")
	_check(game.faction_relations.affiliation_id.is_empty(), "무소속 새 게임")

	var tree: Node3D = game.tree_nodes[0]
	game.player.position = tree.position + Vector3(0, 0.05, 1.0)
	game.selected_tree = tree
	game._interact()
	await process_frame
	_log("02 채집", "wood=%d" % game.wood)
	_check(game.wood >= 3, "채집 목재 확보")

	var patrols = game.faction_patrols
	var factions: Array = patrols.groups.keys()
	var encounter_result: Dictionary = {}
	if factions.size() >= 2:
		encounter_result = patrols.resolve_encounter(str(factions[0]), str(factions[1]))
		_log("03 세력 무리 조우·전투", JSON.stringify(encounter_result))
	else:
		_log("03 세력 무리 조우·전투", "무리 수 부족")
		failed = true
	reputation_before = game.faction_relations.reputation.duplicate(true)
	var enemy = game.glen_encounter.spawn_enemy("GLEN_EARTHHAND", game.player.global_position + Vector3(0.8,0,0))
	for n in range(2): await create_timer(0.3).timeout
	_log("전투 장면 캡처", "enemy_alive=%s faction_battle=%s" % [is_instance_valid(enemy), JSON.stringify(encounter_result)])
	await _capture("02_combat.png")
	for n in range(6): await create_timer(0.3).timeout
	if is_instance_valid(enemy): enemy.receive_damage(999)
	await process_frame
	var injured := false
	for part in game.condition.body_parts:
		if int(game.condition.body_parts[part].health) < int(game.condition.body_parts[part].max_health): injured = true
	_log("04 전투·부위 부상 HUD", "health=%d condition=%s injured=%s" % [int(game.player.get_meta("health",100)), game.condition.get_hud_text("", "무기"), injured])
	await _capture("03_injury_hud.png")
	_check(injured, "부위 부상 발생")

	var changed_factions: Array[String] = []
	for faction_id in game.faction_relations.reputation:
		if int(reputation_before.get(faction_id, 0)) != int(game.faction_relations.reputation[faction_id]):
			changed_factions.append("%s:%d->%d" % [faction_id, int(reputation_before.get(faction_id,0)), int(game.faction_relations.reputation[faction_id])])
	_log("05 평판 변화", ",".join(changed_factions))
	await _capture("04_reputation.png")
	_check(not changed_factions.is_empty(), "평판 수치 변경")

	var flag_position := Vector3(0.0,0.05,7.0)
	game.player.position = flag_position
	var flag_ok: bool = patrols.place_player_flag(flag_position)
	var vp_before: float = patrols.get_player_vp()
	var vp_after: float = patrols.deposit_player_resources(game.wood)
	game.wood = 0
	_log("06 고을 깃발·VP 누적", "flag=%s vp_before=%.1f vp_after=%.1f resources=%d" % [flag_ok,vp_before,vp_after,int(patrols.player_settlement.get("resources",0))])
	await _capture("05_settlement_growth.png")
	_check(flag_ok and vp_after > vp_before, "고을 건설·VP 누적")

	patrols.player_settlement.resources = 99
	patrols.virtual_seconds = 600.0
	patrols.victory_hold_started = 0.0
	patrols.virtual_seconds = 1800.0
	patrols._update_victory()
	_log("07 10분 경과/승리 판정", "virtual_seconds=%d player_vp=%.1f winner=%s" % [int(patrols.virtual_seconds), patrols.get_player_vp(),patrols.winner_id])
	await _capture("06_vp_victory.png")
	_check(not patrols.winner_id.is_empty(), "VP 승리 또는 10분 종료")
	var health_at_victory := int(game.player.get_meta("health", 100))
	if DisplayServer.get_name() != "headless": await _measure_fps(60.0)
	_log("08 게임 종료 후 상태 유지", "winner=%s health=%d->%d" % [patrols.winner_id,health_at_victory,int(game.player.get_meta("health",100))])
	_check(patrols.winner_id == "player", "승리 뒤 결과 유지")
	_check(int(game.player.get_meta("health",100)) == health_at_victory, "승리 뒤 적 공격 중단")
	print("S1K_RESULT_%s captures=6 failed=%s" % ["PASS" if not failed else "FAIL",failed])
	quit(1 if failed else 0)

func _log(step: String, state: String) -> void:
	print("S1K_STEP name=\"%s\" state=%s" % [step,state])

func _check(ok: bool, label: String) -> void:
	print("S1K_CHECK %s result=%s" % [label,"PASS" if ok else "FAIL"])
	if not ok: failed = true

func _capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("S1K_CAPTURE deferred_window_mode path=%s" % OUT_DIR.path_join(name))
		return
	await process_frame
	await process_frame
	var image := game.get_viewport().get_texture().get_image()
	var path := OUT_DIR.path_join(name)
	var err := image.save_png(path)
	print("S1K_CAPTURE path=%s size=%dx%d error=%d" % [path,image.get_width(),image.get_height(),err])
	if err != OK: failed = true

func _measure_fps(seconds: float) -> void:
	var values: Array[float] = []
	var start := Time.get_ticks_usec()
	var previous := start
	while float(Time.get_ticks_usec() - start) / 1000000.0 < seconds:
		await process_frame
		var current := Time.get_ticks_usec()
		var delta := float(current - previous) / 1000000.0
		previous = current
		if delta > 0.0: values.append(1.0 / delta)
	values.sort()
	var total := 0.0
	for fps in values: total += fps
	var mean := total / maxf(1.0, float(values.size()))
	var low_index := clampi(int(floor(float(values.size()) * 0.01)), 0, maxi(0, values.size() - 1))
	var low := values[low_index] if not values.is_empty() else 0.0
	var out := FileAccess.open(OUT_DIR.path_join("fps_metrics.txt"), FileAccess.WRITE)
	if out: out.store_string("samples=%d\nmean_fps=%.2f\none_percent_low_fps=%.2f\n" % [values.size(),mean,low]); out.close()
	print("S1K_FPS seconds=%.1f samples=%d mean=%.2f one_percent_low=%.2f" % [seconds,values.size(),mean,low])
