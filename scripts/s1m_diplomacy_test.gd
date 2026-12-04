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
	var relations = game.faction_relations
	game.player.global_position = patrols.groups["glen"].root.global_position + Vector3(0.0, 0.05, 1.5)
	game._interact()
	_check(game.diplomacy_panel.visible and game.diplomacy_target_id == "glen", "nearby F interaction opens diplomacy window")
	game._close_diplomacy()
	var trade: Dictionary = patrols.resolve_player_diplomacy("glen", "trade", 3)
	_check(bool(trade.get("ok", false)) and int(trade.get("wood", -1)) == 0, "trade spends 3 wood")
	_check(int(relations.reputation.glen) == 15, "trade applies sim +15")
	var truce: Dictionary = patrols.resolve_player_diplomacy("glen", "truce", 3)
	_check(bool(truce.get("ok", false)) and patrols.has_active_truce("glen"), "truce starts treaty timer")
	_check(patrols.get_player_reaction("glen", -80) == "ceasefire", "truce overrides hostile encounter reaction")
	_check(not patrols.resolve_player_diplomacy("gandharva", "alliance", 0).get("ok", false), "alliance below 40 is rejected")
	relations.change_reputation("gandharva", 40, "test_alliance_threshold")
	var alliance: Dictionary = patrols.resolve_player_diplomacy("gandharva", "alliance", 0)
	_check(bool(alliance.get("ok", false)) and patrols.is_player_allied("gandharva"), "alliance at 40 advances to sim threshold 60")
	_check(patrols.get_player_reaction("gandharva", int(relations.reputation.gandharva)) == "allied", "allied patrol reacts as ally")
	var provoke: Dictionary = patrols.resolve_player_diplomacy("silver_scale", "provoke", 0)
	_check(bool(provoke.get("ok", false)) and int(relations.reputation.silver_scale) == -40, "provocation applies sim betrayal penalty -40")
	_check(patrols.get_player_reaction("silver_scale", int(relations.reputation.silver_scale)) == "attack", "provocation triggers hostile patrol reaction")
	_check(patrols.alliance_events.size() >= 2, "alliance and hostile transitions emitted")
	print("S1M_DIPLOMACY_RESULT_%s" % ["PASS" if not failed else "FAIL"])
	quit(1 if failed else 0)

func _check(ok: bool, label: String) -> void:
	print("S1M_CHECK %s result=%s" % [label, "PASS" if ok else "FAIL"])
	if not ok: failed = true
