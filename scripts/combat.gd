extends Node

signal changed(message: String)

const WEAPON_DATA := "res://data/weapons.json"
var weapons: Array[Dictionary] = []
var weapon_index := 0
var cooldowns := {"q": 0.0, "e": 0.0, "linked": 0.0}
var last_message := ""
var action_counts := {"basic": 0, "q": 0, "e": 0, "linked": 0}
var target_health := 100
var guard_seconds := 0.0
var player: CharacterBody3D
var target: Node3D
var extra_targets: Array[Node3D] = []
var condition: Node
var promotion_variants: Dictionary = {}
var second_promotion_techniques: Dictionary = {}

func _ready() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(WEAPON_DATA))
	if parsed is Dictionary and parsed.get("weapons") is Array:
		for weapon in parsed.weapons:
			weapons.append(weapon)

func set_actors(actor: CharacterBody3D, practice_target: Node3D) -> void:
	player = actor
	target = practice_target
	_select_weapon(0, false)
	condition = actor.get_meta("player_condition", null)

func add_target(enemy: Node3D) -> void:
	if enemy != null and not extra_targets.has(enemy): extra_targets.append(enemy)

func remove_target(enemy: Node3D) -> void:
	extra_targets.erase(enemy)

func tick(delta: float) -> void:
	guard_seconds = maxf(0.0, guard_seconds - delta)
	for slot in ["q", "e", "linked"]:
		cooldowns[slot] = maxf(0.0, float(cooldowns[slot]) - delta)

func select_weapon(index: int) -> bool:
	return _select_weapon(index, true)

func _select_weapon(index: int, announce: bool) -> bool:
	if index < 0 or index >= weapons.size():
		return false
	weapon_index = index
	cooldowns = {"q": 0.0, "e": 0.0, "linked": 0.0}
	var weapon: Dictionary = weapons[weapon_index]
	last_message = "무기 교체: %s | Q %s / E %s / R 궁극 준비 중" % [weapon.name, weapon.q.name, weapon.e.name]
	if announce:
		changed.emit(last_message)
	return true

func use_basic() -> bool:
	if weapons.is_empty(): return false
	return _perform(weapons[weapon_index].basic, "basic")

func use_slot(slot: String) -> bool:
	if weapons.is_empty() or slot not in ["q", "e"]: return false
	var skill: Dictionary = weapons[weapon_index][slot].duplicate(true)
	var weapon_id := str(weapons[weapon_index].get("id", ""))
	var variant: Dictionary = promotion_variants.get(weapon_id, {})
	if str(variant.get("slot", "")) == slot:
		skill["name"] = str(variant.get("name", skill.get("name", "Skill")))
		skill["power"] = int(skill.get("power", 0)) + int(variant.get("power_bonus", 0))
		skill["cooldown"] = maxf(1.0, float(skill.get("cooldown", 1.0)) - float(variant.get("cooldown_bonus", 0.0)))
		skill["guard_seconds"] = float(skill.get("guard_seconds", 0.0)) + float(variant.get("guard_bonus", 0.0))
	if float(cooldowns[slot]) > 0.0:
		last_message = "%s 재사용 대기 %.1f초" % [slot.to_upper(), cooldowns[slot]]
		changed.emit(last_message)
		return false
	var worked := _perform(skill, slot)
	if worked:
		cooldowns[slot] = float(skill.cooldown)
	return worked

func use_linked_technique() -> bool:
	if weapons.is_empty(): return false
	var weapon_id := str(weapons[weapon_index].get("id", ""))
	if not second_promotion_techniques.has(weapon_id):
		last_message = "Second promotion skill locked"
		changed.emit(last_message)
		return false
	if float(cooldowns.get("linked", 0.0)) > 0.0: return false
	var action: Dictionary = second_promotion_techniques[weapon_id].duplicate(true)
	var worked := _perform(action, "linked")
	if worked: cooldowns["linked"] = float(action.get("cooldown", 8.0))
	return worked

func use_ultimate_placeholder() -> bool:
	var ultimate: Dictionary = weapons[weapon_index].ultimate
	last_message = "R 궁극 슬롯 준비 중: %s" % ultimate.name
	changed.emit(last_message)
	return false

func _perform(action: Dictionary, slot: String) -> bool:
	if player == null: return false
	if condition != null and bool(action.get("power", 0) > 0):
		var arm: String = str(weapons[weapon_index].get("uses_arm", "right"))
		if arm == "both" and (not condition.can_use_arm("left") or not condition.can_use_arm("right")):
			last_message = "팔 부상으로 %s 공격 불가" % weapons[weapon_index].name
			changed.emit(last_message)
			return false
		if arm != "both" and not condition.can_use_arm(arm):
			last_message = "%s 부상으로 %s 공격 불가" % ["왼팔" if arm == "left" else "오른팔", weapons[weapon_index].name]
			changed.emit(last_message)
			return false
	var kind: String = action.kind
	if kind == "dash_slash":
		player.global_position += -player.global_basis.z * 2.4
	elif kind == "guard_wall" or kind == "parry" or kind == "wind_guard":
		guard_seconds = float(action.get("guard_seconds", 1.2 if kind == "parry" else 2.0))
		last_message = "%s 발동 · 방어 자세" % action.name
		_action_feedback(action, slot)
		return true
	var hit_target: Node3D
	var nearest := INF
	var candidates: Array[Node3D] = []
	for enemy in extra_targets: candidates.append(enemy)
	for candidate in candidates:
		if candidate == null or not is_instance_valid(candidate): continue
		if candidate.has_method("receive_damage") and int(candidate.get("health")) <= 0: continue
		var distance := player.global_position.distance_to(candidate.global_position)
		if distance <= float(action.range) and distance < nearest:
			nearest = distance
			hit_target = candidate
	if hit_target == null and target != null and is_instance_valid(target):
		var dummy_distance := player.global_position.distance_to(target.global_position)
		if dummy_distance <= float(action.range): hit_target = target
	var hit := hit_target != null
	if hit:
		if hit_target.has_method("receive_damage"):
			hit_target.receive_damage(int(action.power))
		elif hit_target == target:
			target_health = maxi(0, target_health - int(action.power))
			if target.has_method("set_health"):
				target.set_health(target_health)
			else:
				target.scale.y = maxf(0.2, float(target_health) / 100.0)
	last_message = "%s · %s%s" % [action.name, "명중" if hit else "시전", " (-%d)" % int(action.power) if hit else ""]
	if condition != null: condition.record_weapon_use(str(weapons[weapon_index].get("id", "")))
	_action_feedback(action, slot)
	return true

func _action_feedback(action: Dictionary, slot: String) -> void:
	if slot in action_counts: action_counts[slot] = int(action_counts[slot]) + 1
	changed.emit(last_message)
