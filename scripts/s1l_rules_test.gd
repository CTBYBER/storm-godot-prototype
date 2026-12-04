extends SceneTree

const MAIN_SCENE := "res://main.tscn"
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node = load(MAIN_SCENE).instantiate()
	root.add_child(game)
	await process_frame
	var patrols = game.faction_patrols
	var allied_score: int = patrols.change_faction_relation("glen", "silver_scale", 35, "test_proposal")
	_check(allied_score == 60, "sim alliance threshold 60")
	var betrayed_score: int = patrols.record_faction_betrayal("glen", "silver_scale", "test_betrayal")
	_check(betrayed_score == 20, "sim betrayal penalty -40")
	var hostile_score: int = patrols.change_faction_relation("glen", "silver_scale", -51, "test_hostility")
	_check(hostile_score == -31, "sim hostile threshold -31")
	_check(patrols.alliance_events.size() == 2, "alliance and betrayal events emitted")
	var flag_ok: bool = patrols.place_player_flag(Vector3(0.0, 0.05, 7.0))
	_check(flag_ok, "player market settlement placed")
	game.player.global_position = Vector3(0.0, 0.05, 7.0)
	for i in range(6): patrols.deposit_player_resources(9)
	_check(patrols.player_market_trades == 6, "six trade actions counted")
	_check(int(patrols.player_settlement.resources) == 54, "market resource total 54")
	_check(patrols.winner_id == "player", "special market victory at 2 stalls and 6 trades")
	print("S1L_RULES_RESULT_%s" % ["PASS" if not failed else "FAIL"])
	quit(1 if failed else 0)

func _check(ok: bool, label: String) -> void:
	print("S1L_CHECK %s result=%s" % [label, "PASS" if ok else "FAIL"])
	if not ok: failed = true
