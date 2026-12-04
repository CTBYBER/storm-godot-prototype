extends CharacterBody3D

const PlayerConditionScript = preload("res://scripts/player_condition.gd")
const CombatScript = preload("res://scripts/combat.gd")

var definition: Dictionary = {}
var leader: CharacterBody3D
var condition: Node
var combat: Node
var faction_relations: Node
var slot := 0
var attack_cooldown := 0.0
var fallen := false

func setup(data: Dictionary, follow_target: CharacterBody3D, relation_data: Node, training_target: Node3D, slot_index: int) -> void:
	definition = data.duplicate(true)
	leader = follow_target
	faction_relations = relation_data
	slot = slot_index
	name = str(definition.get("name", "동료"))
	_build_look()
	condition = PlayerConditionScript.new()
	condition.name = "Condition"
	add_child(condition)
	condition.skills.toughness = int(definition.get("skills", {}).get("toughness", 1))
	condition.skills.running = int(definition.get("skills", {}).get("running", 1))
	condition.weapon_skills[str(definition.get("weapon_id", "W_환도"))] = int(definition.get("weapon_skill", 1))
	set_meta("player_condition", condition)
	set_meta("health", 100)
	combat = CombatScript.new()
	combat.name = "Combat"
	add_child(combat)
	combat.set_actors(self, training_target)
	for i in range(combat.weapons.size()):
		if str(combat.weapons[i].get("id", "")) == str(definition.get("weapon_id", "")):
			combat.select_weapon(i)
			break
	condition.knocked_down.connect(func(): fallen = true)
	condition.recovered.connect(func(): fallen = false)
	set_physics_process(true)

func _physics_process(delta: float) -> void:
	if leader == null or not is_instance_valid(leader): return
	condition.tick(delta, _live_enemy_count())
	combat.tick(delta)
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	if fallen or bool(condition.knocked_down_state):
		velocity = Vector3.ZERO
		return
	var enemy := _nearest_enemy()
	if enemy != null:
		if not combat.extra_targets.has(enemy): combat.add_target(enemy)
		var distance := global_position.distance_to(enemy.global_position)
		var attack_range := float(combat.weapons[combat.weapon_index].basic.get("range", 1.8))
		if distance > attack_range * 0.82:
			_move_toward(enemy.global_position, 3.2, delta)
		elif attack_cooldown <= 0.0:
			combat.use_basic()
			attack_cooldown = 1.25
		return
	var offset := leader.global_position - global_position
	offset.y = 0.0
	if offset.length() > 2.2: _move_toward(leader.global_position + Vector3(float((slot % 2) * 2 - 1), 0, float(slot / 2) * 1.2), 3.4, delta)
	else: velocity = Vector3.ZERO

func _move_toward(destination: Vector3, speed: float, delta: float) -> void:
	var direction := destination - global_position
	direction.y = 0.0
	if direction.length() < 0.05: velocity = Vector3.ZERO; return
	velocity.x = direction.normalized().x * speed * condition.movement_multiplier()
	velocity.z = direction.normalized().z * speed * condition.movement_multiplier()
	if not is_on_floor(): velocity.y -= 20.0 * delta
	else: velocity.y = 0.0
	move_and_slide()

func _nearest_enemy() -> Node3D:
	var best: Node3D
	var best_distance := 6.0
	for candidate in get_tree().get_nodes_in_group("storm_enemies"):
		if not is_instance_valid(candidate) or int(candidate.get("health")) <= 0: continue
		var distance := global_position.distance_to(candidate.global_position)
		if distance < best_distance: best = candidate; best_distance = distance
	return best

func _live_enemy_count() -> int:
	var count := 0
	for candidate in get_tree().get_nodes_in_group("storm_enemies"):
		if is_instance_valid(candidate) and int(candidate.get("health")) > 0: count += 1
	return count

func hud_text() -> String:
	var weapon_id := str(definition.get("weapon_id", ""))
	var weapon_name := str(combat.weapons[combat.weapon_index].get("name", "무기")) if not combat.weapons.is_empty() else "무기"
	var torso: Dictionary = condition.body_parts.get("torso", {})
	var state := "기절" if condition.knocked_down_state else "부상" if int(torso.get("health", 0)) < int(torso.get("max_health", 0)) else "동행"
	return "%s · %s %d/%d · %s 숙련 %d · %s" % [name, str(torso.get("label", "몸통")), int(torso.get("health", 0)), int(torso.get("max_health", 0)), weapon_name, int(condition.weapon_skills.get(weapon_id, 1)), state]

func _build_look() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.6
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.8
	add_child(collision)
	var mesh := MeshInstance3D.new()
	var body := CapsuleMesh.new()
	body.radius = 0.34
	body.height = 1.55
	mesh.mesh = body
	mesh.position.y = 0.78
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(str(definition.get("color", "#71815c")))
	mesh.material_override = material
	add_child(mesh)
	var marker := MeshInstance3D.new()
	var marker_mesh := SphereMesh.new()
	marker_mesh.radius = 0.16
	marker_mesh.height = 0.32
	marker.mesh = marker_mesh
	marker.position = Vector3(0.22, 1.7, 0)
	marker.material_override = material
	add_child(marker)
