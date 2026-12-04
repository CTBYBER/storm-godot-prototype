extends SceneTree

const MAIN_SCENE := "res://main.tscn"
var game: Node
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	game = load(MAIN_SCENE).instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	for enemy in game.glen_encounter.enemies:
		if is_instance_valid(enemy): enemy.set_physics_process(false)
	_check(game.wanderers.size() == 3, "three data-driven field wanderers spawn")
	_check(str(game.wanderers[0].definition.name) == "해원" and str(game.wanderers[0].definition.temperament) == "신중함", "wanderer name and temperament come from data")
	game.wood = 10
	var first: Dictionary = game.wanderers[0]
	var fee := int(first.definition.cost)
	game.player.global_position = first.actor.global_position
	game._interact()
	_check(game.recruit_panel.visible and game.recruit_target_id == str(first.id) and game.recruit_status.text.contains("성향"), "nearby F interaction opens data-driven recruitment dialog")
	var hired: bool = game._hire_wanderer(str(first.id))
	await process_frame
	_check(hired and game.wood == 10 - fee and game.companions.size() == 1, "dialog hire spends resource and adds companion")
	var member: CharacterBody3D = game.companions[0]
	var weapon_id := str(member.definition.weapon_id)
	_check(int(member.condition.skills.toughness) == int(member.definition.skills.toughness) and int(member.condition.weapon_skills[weapon_id]) == int(member.definition.weapon_skill), "recruit skill profile is data-driven")
	var enemies: Array = game.glen_encounter.enemies
	var saved: Array[Vector3] = []
	for enemy in enemies:
		saved.append(enemy.global_position)
		enemy.global_position = Vector3(100.0, 0.0, 100.0)
	var distance_before := member.global_position.distance_to(game.player.global_position)
	game.player.global_position += Vector3(5.0, 0.0, 0.0)
	member._physics_process(0.5)
	var distance_after := member.global_position.distance_to(game.player.global_position)
	_check(distance_after < distance_before + 5.0, "companion follows the player")
	member.condition.apply_damage("torso", 3)
	var toughness_ok := int(member.condition.skills.toughness) >= int(member.definition.skills.toughness)
	member.combat.extra_targets.clear()
	var enemy: Node3D = enemies[0]
	enemy.global_position = member.global_position + Vector3(0.0, 0.0, 0.8)
	member.combat.add_target(enemy)
	var health_before := int(enemy.health)
	member.combat.use_basic()
	_check(toughness_ok and int(member.condition.body_parts.torso.health) < int(member.condition.body_parts.torso.max_health), "companion receives S1F body injury and toughness progress")
	_check(int(enemy.health) < health_before and int(member.condition.weapon_skills[weapon_id]) >= int(member.definition.weapon_skill), "companion uses weapon combat and skill data")
	for i in range(enemies.size()):
		if is_instance_valid(enemies[i]): enemies[i].global_position = saved[i]
	game.condition.apply_damage("torso", 3)
	var camp_origin: Vector3 = game.player.global_position
	game._capture_player("glen")
	var camp_position: Vector3 = game.player.global_position
	_check(game.prisoner_active and game.prisoner_panel.visible and camp_position.distance_to(camp_origin) > 2.0, "knockout capture moves player to faction camp")
	var escape: Dictionary = game.resolve_prisoner_choice("escape", 0.0)
	var base_escape_chance := float(game.prisoner_rules.escape_base_chance)
	var expected_escape_chance := maxf(float(game.prisoner_rules.escape_min_chance), base_escape_chance - float(escape.get("injuries", 0)) * float(game.prisoner_rules.escape_injury_penalty_per_part))
	print("S1N_ESCAPE_PROBE returned=%s expected=%.3f base=%.3f torso=%d/%d" % [JSON.stringify(escape), expected_escape_chance, base_escape_chance, int(game.condition.body_parts.torso.health), int(game.condition.body_parts.torso.max_health)])
	_check(bool(escape.get("ok", false)) and float(escape.get("chance", 1.0)) < base_escape_chance and is_equal_approx(float(escape.get("chance", 0.0)), expected_escape_chance) and not game.prisoner_active and game.player.global_position.distance_to(camp_position) > 2.0, "injuries reduce escape odds; successful escape resumes outside camp")
	game.wood = 10
	game._capture_player("glen")
	var ransom_cost: int = game._ransom_cost("glen")
	var ransom: Dictionary = game.resolve_prisoner_choice("ransom")
	_check(bool(ransom.get("ok", false)) and game.wood == 10 - ransom_cost and not game.prisoner_active, "ransom consumes configured resources and releases player")
	game.faction_relations.change_reputation("glen", 40, "s1n_test_release_threshold")
	game._capture_player("glen")
	var reputation_before := int(game.faction_relations.reputation.glen)
	var release: Dictionary = game.resolve_prisoner_choice("release")
	_check(bool(release.get("ok", false)) and int(game.faction_relations.reputation.glen) == reputation_before - int(game.prisoner_rules.release_reputation_cost) and not game.prisoner_active, "reputation-qualified release charges reputation")
	print("S1N_SYSTEMS_RESULT_%s companions=%d failed=%s" % ["PASS" if not failed else "FAIL", game.companions.size(), failed])
	quit(1 if failed else 0)

func _check(ok: bool, label: String) -> void:
	print("S1N_CHECK %s result=%s" % [label, "PASS" if ok else "FAIL"])
	if not ok: failed = true
