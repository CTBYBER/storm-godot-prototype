extends CharacterBody3D

signal died(enemy: Node3D, seed_breath: int)
signal attacked(enemy_name: String, damage: int)

var definition: Dictionary = {}
var health := 1
var player: CharacterBody3D
var seed_breath := 1
var attack_timer := 0.0
var attack_count := 0

func setup(data: Dictionary, target_player: CharacterBody3D, seed_value: int) -> void:
	definition = data
	player = target_player
	seed_breath = seed_value
	health = int(data.get("health", 1))
	name = str(data.get("name", "GlennEnemy"))
	add_to_group("storm_enemies")
	_build_look()

func _physics_process(delta: float) -> void:
	if health <= 0 or player == null or not is_instance_valid(player): return
	attack_timer = maxf(0.0, attack_timer - delta)
	var target_actor: CharacterBody3D = player
	var target_distance := global_position.distance_to(player.global_position)
	for candidate in get_tree().get_nodes_in_group("storm_companions"):
		if not is_instance_valid(candidate) or bool(candidate.get("fallen")): continue
		var distance := global_position.distance_to(candidate.global_position)
		if distance < target_distance:
			target_actor = candidate as CharacterBody3D
			target_distance = distance
	var offset := target_actor.global_position - global_position
	offset.y = 0.0
	var distance := offset.length()
	var attack_range := float(definition.get("attack_range", 1.2))
	if distance > attack_range:
		var direction := offset.normalized()
		velocity.x = direction.x * float(definition.get("move_speed", 1.0))
		velocity.z = direction.z * float(definition.get("move_speed", 1.0))
		move_and_slide()
	elif attack_timer <= 0.0:
		_attack_actor(target_actor)

func receive_damage(amount: int) -> void:
	if health <= 0: return
	health = maxi(0, health - maxi(0, amount))
	if health == 0:
		died.emit(self, seed_breath)
		queue_free()

func _attack_actor(target_actor: CharacterBody3D) -> void:
	attack_timer = float(definition.get("attack_cooldown", 2.0))
	attack_count += 1
	var damage := int(definition.get("attack_damage", 1))
	var current_health := int(target_actor.get_meta("health", 100))
	target_actor.set_meta("health", maxi(0, current_health - damage))
	var condition = target_actor.get_meta("player_condition", null)
	if condition != null and condition.has_method("apply_damage"):
		condition.apply_damage(str(definition.get("target_body_part", "torso")), damage)
	attacked.emit(str(definition.get("name", "Enemy")), damage)

func _build_look() -> void:
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.38 if definition.get("attack_style") == "melee" else 0.34
	capsule.height = 1.45
	body.mesh = capsule
	body.position.y = 0.74
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(str(definition.get("color", "#6E4B33")))
	body.material_override = material
	add_child(body)
	var hood := MeshInstance3D.new()
	var hat := CylinderMesh.new()
	hat.top_radius = 0.1
	hat.bottom_radius = 0.52
	hat.height = 0.16
	hood.mesh = hat
	hood.position.y = 1.43
	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color(str(definition.get("accent", "#9E2F28")))
	hood.material_override = accent
	add_child(hood)
	var jar := MeshInstance3D.new()
	var jar_mesh := SphereMesh.new()
	jar_mesh.radius = 0.2
	jar_mesh.height = 0.36
	jar.mesh = jar_mesh
	jar.position = Vector3(0.28, 0.82, 0.24)
	jar.material_override = accent
	add_child(jar)
