extends Node3D

signal seed_breath_left(total: int)
signal enemy_attacked(enemy_name: String, damage: int)

const ENEMY_SCRIPT := preload("res://scripts/glen_enemy.gd")
const ENEMY_DATA := "res://data/enemies.json"

var definitions: Array[Dictionary] = []
var faction_rule: Dictionary = {}
var player: CharacterBody3D
var combat: Node
var faction_relations: Node
var seed_breath_total := 0
var enemies: Array[CharacterBody3D] = []

func _ready() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(ENEMY_DATA))
	if parsed is Dictionary:
		for entry in parsed.get("enemies", []):
			definitions.append(entry)
		faction_rule = parsed.get("faction_rule", {})

func configure(target_player: CharacterBody3D, combat_system: Node) -> void:
	player = target_player
	combat = combat_system

func set_faction_relations(relations: Node) -> void:
	faction_relations = relations

func spawn_enemy(enemy_id: String, at: Vector3) -> CharacterBody3D:
	for definition in definitions:
		if str(definition.get("id", "")) != enemy_id: continue
		var enemy := ENEMY_SCRIPT.new() as CharacterBody3D
		enemy.position = at
		enemy.setup(definition, player, int(faction_rule.get("temporary_seed_breath", 1)))
		enemy.died.connect(_on_enemy_died)
		enemy.attacked.connect(_on_enemy_attacked)
		add_child(enemy)
		enemies.append(enemy)
		if combat != null and combat.has_method("add_target"):
			combat.add_target(enemy)
		return enemy
	return null

func spawn_default_pair() -> void:
	spawn_enemy("GLEN_EARTHHAND", Vector3(-3.8, 0.0, -0.4))
	spawn_enemy("GLEN_SEEDCASTER", Vector3(3.8, 0.0, -1.2))

func _on_enemy_died(enemy: Node3D, amount: int) -> void:
	if faction_relations != null and enemy.get("definition") is Dictionary:
		faction_relations.on_enemy_killed(str(enemy.get("definition").get("faction_id", "")))
	seed_breath_total += amount
	if combat != null and combat.has_method("remove_target"):
		combat.remove_target(enemy)
	var mote := MeshInstance3D.new()
	var orb := SphereMesh.new()
	orb.radius = 0.14
	orb.height = 0.28
	mote.mesh = orb
	mote.position = enemy.global_position + Vector3(0, 0.65, 0)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color("#E8977A")
	glow.emission_enabled = true
	glow.emission = Color("#E8977A")
	glow.emission_energy_multiplier = 0.5
	mote.material_override = glow
	add_child(mote)
	seed_breath_left.emit(seed_breath_total)

func _on_enemy_attacked(enemy_name: String, damage: int) -> void:
	enemy_attacked.emit(enemy_name, damage)

func live_enemy_count() -> int:
	var count := 0
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.health > 0: count += 1
	return count

func nearest_enemy_faction_id(from: Vector3) -> String:
	var nearest_distance := INF
	var nearest_id := ""
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.health <= 0: continue
		var distance := from.distance_to(enemy.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_id = str(enemy.definition.get("faction_id", ""))
	return nearest_id
