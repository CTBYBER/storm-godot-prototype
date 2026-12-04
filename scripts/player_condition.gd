extends Node

signal changed
signal knocked_down
signal recovered

const DATA_PATH := "res://data/player_state.json"
var config: Dictionary = {}
var body_parts: Dictionary = {}
var skills := {"weapon": 1, "toughness": 1, "running": 1}
var skill_xp := {"weapon": 0, "toughness": 0, "running": 0}
var weapon_skills: Dictionary = {}
var weapon_skill_xp: Dictionary = {}
var knocked_down_state := false
var recovery_left := 0.0
var captive_indicator := false
var running_seconds := 0.0

func _ready() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if parsed is Dictionary:
		config = parsed
		var start: Dictionary = config.get("start", {})
		for key in skills: skills[key] = int(start.get("skills", {}).get(key, 1))
		for key in config.get("body_parts", {}):
			var definition: Dictionary = config.body_parts[key]
			body_parts[key] = {"label": definition.label, "max_health": int(definition.max_health), "health": int(definition.max_health)}
	var weapon_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	if weapon_data is Dictionary:
		for weapon in weapon_data.get("weapons", []):
			var id := str(weapon.get("id", "unknown"))
			weapon_skills[id] = 1
			weapon_skill_xp[id] = 0

func apply_damage(part: String, amount: int) -> int:
	if not body_parts.has(part) or amount <= 0: return 0
	var body: Dictionary = body_parts[part]
	var dealt: int = mini(int(body.health), amount)
	body.health = maxi(0, int(body.health) - amount)
	body_parts[part] = body
	_gain_xp("toughness", 1)
	if (part == "head" or part == "torso") and int(body.health) <= 0:
		_start_knockdown()
	changed.emit()
	return dealt

func _start_knockdown() -> void:
	if knocked_down_state: return
	knocked_down_state = true
	recovery_left = float(config.get("knockdown", {}).get("recovery_seconds", 5.0))
	knocked_down.emit()
	changed.emit()

func tick(delta: float, enemies_remaining: int) -> void:
	if not knocked_down_state:
		if enemies_remaining <= 0: captive_indicator = false
		return
	captive_indicator = enemies_remaining > 0
	recovery_left = maxf(0.0, recovery_left - delta)
	if recovery_left <= 0.0:
		knocked_down_state = false
		for part in ["head", "torso"]:
			var body: Dictionary = body_parts[part]
			body.health = maxi(1, int(body.health))
		recovered.emit()
	changed.emit()

func can_use_arm(arm: String) -> bool:
	var key := "left_arm" if arm == "left" else "right_arm"
	return int(body_parts.get(key, {}).get("health", 0)) > 0

func movement_multiplier() -> float:
	var legs_down := int(body_parts.left_leg.health <= 0) + int(body_parts.right_leg.health <= 0)
	if legs_down >= 2: return 0.3
	if legs_down == 1: return 0.55
	return 1.0

func record_running(delta: float, moving: bool) -> void:
	if not moving or knocked_down_state: return
	running_seconds += delta
	var rule: Dictionary = config.get("skill_progression", {}).get("running", {})
	var interval := float(rule.get("seconds_per_level", 15))
	if running_seconds >= interval:
		running_seconds -= interval
		if int(skills.running) < int(rule.get("max_level", 20)):
			skills.running = int(skills.running) + 1
			changed.emit()

func record_weapon_use(weapon_id: String) -> void:
	if not weapon_skills.has(weapon_id): return
	var rule: Dictionary = config.get("skill_progression", {}).get("weapon", {})
	weapon_skill_xp[weapon_id] = int(weapon_skill_xp[weapon_id]) + 1
	var threshold := int(rule.get("xp_per_level", 5))
	if int(weapon_skill_xp[weapon_id]) >= threshold and int(weapon_skills[weapon_id]) < int(rule.get("max_level", 20)):
		weapon_skill_xp[weapon_id] = int(weapon_skill_xp[weapon_id]) - threshold
		weapon_skills[weapon_id] = int(weapon_skills[weapon_id]) + 1
	changed.emit()

func _gain_xp(skill: String, amount: int) -> void:
	if not skills.has(skill): return
	var rule: Dictionary = config.get("skill_progression", {}).get(skill, {})
	var threshold := int(rule.get("xp_per_level", 5))
	skill_xp[skill] = int(skill_xp[skill]) + amount
	while int(skill_xp[skill]) >= threshold and int(skills[skill]) < int(rule.get("max_level", 20)):
		skill_xp[skill] = int(skill_xp[skill]) - threshold
		skills[skill] = int(skills[skill]) + 1
	changed.emit()

func get_hud_text(weapon_id: String, weapon_name: String) -> String:
	var parts: Array[String] = []
	for key in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]:
		var body: Dictionary = body_parts[key]
		parts.append("%s %d/%d" % [body.label, body.health, body.max_health])
	var state := "기절 %.1fs" % recovery_left if knocked_down_state else "포로" if captive_indicator else "정상"
	return "떠돌이 | 소지품 %d | %s | %s 숙련 %d  맷집 %d  달리기 %d" % [int(config.get("start", {}).get("items", 3)), " · ".join(parts), weapon_name, int(weapon_skills.get(weapon_id, 1)), skills.toughness, skills.running]

func get_state_text(enemies_remaining: int) -> String:
	if knocked_down_state and enemies_remaining > 0: return "기절 %.1fs · 포로 상태 표시" % recovery_left
	if knocked_down_state: return "기절 %.1fs" % recovery_left
	if captive_indicator and enemies_remaining > 0: return "포로 상태 표시"
	return "떠돌이"
