extends Node3D

const BENCH_DEFAULT := 60.0
const DIRECTION_SECONDS := 15.0
const DIRECTION_WARMUP_SECONDS := 3.0
const OUT_DEFAULT := "user://storm_s1_bench.json"
const HARVEST_RANGE := 2.7
const MOVE_SPEED := 4.0
const GRAVITY := 20.0
const CombatScript = preload("res://scripts/combat.gd")
const GlenEncounterScript = preload("res://scripts/glen_encounter.gd")
const PlayerConditionScript = preload("res://scripts/player_condition.gd")
const FactionRelationsScript = preload("res://scripts/faction_relations.gd")
const FactionPatrolScript = preload("res://scripts/faction_patrol.gd")
const CompanionScript = preload("res://scripts/wanderer_companion.gd")
const AdvancementScript = preload("res://scripts/advancement.gd")
const WANDERER_DATA := "res://data/wanderers.json"
const PRISONER_DATA := "res://data/prisoner_rules.json"
const ADVANCEMENT_EVENT_DATA := "res://data/advancement_events.json"

var camera: Camera3D
var pivot: Node3D
var sun: DirectionalLight3D
var status: Label
var player: CharacterBody3D
var world_environment: Environment
var sky_material: ProceduralSkyMaterial
var yaw := 0.0
var zoom_index := 0
var zooms := [15.0, 20.0, 26.0]
var style_refresh_elapsed := 0.0
var occlusion_refresh_elapsed := 0.0
var silhouette_shader: Shader
var rotate_from := 0.0
var rotate_to := 0.0
var rotate_elapsed := 1.0
var bench_enabled := false
var smoke_enabled := false
var capture_path := ""
var bench_duration := BENCH_DEFAULT
var bench_out := OUT_DEFAULT
var bench_elapsed := 0.0
var bench_direction := 0
var samples: Array[float] = []
var direction_results: Array[Dictionary] = []
var wood := 0
var fence_count := 0
var tree_nodes: Array[Node3D] = []
var selected_tree: Node3D
var house_roof: Node3D
var front_wall: Node3D
var inside := false
var fence_root: Node3D
var is_night := false
var shadow_resolution := 1024
var toon_shader: Shader
var outline_shader: Shader
var combat: Node
var training_dummy: Node3D
var glen_encounter: Node3D
var glen_smoke_enabled := false
var s1f_smoke_enabled := false
var s1g_smoke_enabled := false
var condition: Node
var condition_status: Label
var faction_relations: Node
var faction_patrols: Node
var s1h_smoke_enabled := false
var s1h_bench_enabled := false
var s1i_smoke_enabled := false
var s1i_bench_enabled := false
var s1j_smoke_enabled := false
var s1j_bench_enabled := false
var s1n_bench_enabled := false
var s1m_preview_mode := ""
var diplomacy_layer: CanvasLayer
var diplomacy_panel: PanelContainer
var diplomacy_title: Label
var diplomacy_status: Label
var diplomacy_buttons: Dictionary = {}
var diplomacy_target_id := ""
var wanderer_definitions: Array[Dictionary] = []
var wanderers: Array[Dictionary] = []
var companions: Array[CharacterBody3D] = []
var companion_hud: PanelContainer
var companion_hud_label: Label
var recruit_panel: PanelContainer
var recruit_status: Label
var recruit_hire_button: Button
var recruit_target_id := ""
var prisoner_panel: PanelContainer
var prisoner_status: Label
var prisoner_buttons: Dictionary = {}
var prisoner_rules: Dictionary = {}
var prisoner_faction_id := ""
var prisoner_active := false
var prisoner_escape_roll_override := -1.0
const SAVE_VERSION := 1
var save_dir := "user://"
var save_elapsed := 0.0
var save_notice := ""
var save_notice_left := 0.0
var save_menu: PanelContainer
var selected_save_slot := 1
var advancement = AdvancementScript.new()
var advancement_state: Dictionary = {}
var advancement_events: Dictionary = {}
var advancement_event_definitions: Dictionary = {}
var active_advancement_event := ""
var advancement_panel: PanelContainer
var advancement_status: Label
var advancement_event_status: Label
var advancement_event_buttons: Array[Button] = []

func _ready() -> void:
	_parse_args()
	_load_advancement_event_definitions()
	DisplayServer.window_set_size(Vector2i(1280, 720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().scaling_3d_scale = 0.75
	_build_shaders()
	_build_world()
	_build_player()
	condition = PlayerConditionScript.new()
	condition.name = "PlayerCondition"
	add_child(condition)
	player.set_meta("player_condition", condition)
	_build_training_dummy()
	combat = CombatScript.new()
	combat.name = "WeaponCombat"
	add_child(combat)
	combat.set_actors(player, training_dummy)
	glen_encounter = GlenEncounterScript.new()
	glen_encounter.name = "GlennEncounter"
	add_child(glen_encounter)
	glen_encounter.configure(player, combat)
	faction_relations = FactionRelationsScript.new()
	faction_relations.name = "FactionRelations"
	add_child(faction_relations)
	faction_relations.attach_player(player)
	glen_encounter.set_faction_relations(faction_relations)
	var test_args := OS.get_cmdline_user_args()
	if not test_args.has("--combat-smoke") and not test_args.has("--smoke") and not test_args.has("--s1g-smoke") and not test_args.has("--s1h-smoke") and not test_args.has("--s1h-bench") and not test_args.has("--s1i-smoke") and not test_args.has("--s1i-bench") and not test_args.has("--s1j-smoke") and not test_args.has("--s1j-bench"):
		glen_encounter.spawn_default_pair()
	faction_patrols = FactionPatrolScript.new()
	faction_patrols.name = "FactionPatrols"
	add_child(faction_patrols)
	if s1h_smoke_enabled or s1h_bench_enabled or s1i_smoke_enabled or s1i_bench_enabled or s1j_smoke_enabled or s1j_bench_enabled or not (smoke_enabled or glen_smoke_enabled or s1f_smoke_enabled or s1g_smoke_enabled or test_args.has("--combat-smoke")):
		faction_patrols.configure(player, faction_relations, not (s1h_bench_enabled or s1i_smoke_enabled or s1i_bench_enabled or s1j_smoke_enabled or s1j_bench_enabled))
	if s1i_smoke_enabled:
		faction_patrols.config["time_scale"] = 8.0
		faction_patrols.configure_s1i_test(true, false)
	elif s1i_bench_enabled:
		faction_patrols.configure_s1i_test(false, true)
	if s1j_smoke_enabled:
		faction_patrols.config["time_scale"] = 8.0
	player.add_to_group("storm_player")
	player.set_meta("health", 100)
	glen_encounter.seed_breath_left.connect(func(total: int): print("GLENN_SEED_BREATH total=%d" % total))
	glen_encounter.enemy_attacked.connect(func(enemy_name: String, damage: int): print("GLENN_ATTACK name=%s damage=%d" % [enemy_name, damage]))
	_build_camera()
	_build_hud()
	_load_wanderers()
	_build_survival_ui(get_node("CanvasLayer") if has_node("CanvasLayer") else _hud_layer())
	_spawn_wanderers()
	_update_camera()
	_set_shadow_quality(true)
	_build_silhouette_shader()
	_refresh_cartoon_style()
	if smoke_enabled:
		for frame in range(3): await get_tree().process_frame
		await _run_input_smoke()
	if OS.get_cmdline_user_args().has("--combat-smoke"):
		_run_combat_smoke()
	if glen_smoke_enabled:
		_run_glen_smoke()
	if s1f_smoke_enabled:
		_run_s1f_smoke()
	if s1g_smoke_enabled:
		_run_s1g_smoke()
	if s1h_smoke_enabled:
		_run_s1h_smoke()
	if s1i_smoke_enabled:
		await _run_s1i_smoke()
	if s1j_smoke_enabled:
		_run_s1j_smoke()
	if not s1m_preview_mode.is_empty():
		var ids: Array = faction_patrols.groups.keys()
		if not ids.is_empty():
			diplomacy_target_id = str(ids[0])
			var preview_group: Dictionary = faction_patrols.groups[diplomacy_target_id]
			player.global_position = preview_group.root.global_position + Vector3(0.0, 0.05, 1.5)
			pivot.position.x = player.position.x
			pivot.position.z = player.position.z
			if s1m_preview_mode == "alliance":
				faction_relations.change_reputation(diplomacy_target_id, 45, "s1m_preview_setup")
			_open_diplomacy(diplomacy_target_id)
			if s1m_preview_mode == "alliance":
				_apply_diplomacy_action("alliance")
				faction_patrols._check_player_encounters()
	if OS.get_cmdline_user_args().has("--s1n-preview-prisoner"):
		_capture_player("glen")
	if OS.get_cmdline_user_args().has("--s1n-preview-companions") or s1n_bench_enabled:
		for entry in wanderers.duplicate(): _hire_wanderer(str(entry.get("id", "")), true)
	if not capture_path.is_empty():
		for frame in range(5): await get_tree().process_frame
		_capture_run(capture_path)
	if bench_enabled:
		for frame in range(4): await get_tree().process_frame
		_capture_angle(0)
		print("BENCH_START seconds=%s direction_seconds=15 out=%s" % [bench_duration, bench_out])

func _build_shaders() -> void:
	toon_shader = Shader.new()
	toon_shader.code = """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec4 base_color : source_color = vec4(1.0);
void fragment() {
	ALBEDO = base_color.rgb;
	ROUGHNESS = 1.0;
}
"""
	outline_shader = Shader.new()
	outline_shader.code = """
shader_type spatial;
render_mode cull_front, unshaded;
uniform vec4 ink_color : source_color = vec4(0.055, 0.045, 0.04, 1.0);
void vertex() {
	VERTEX += NORMAL * 0.035;
}
void fragment() {
	ALBEDO = ink_color.rgb;
}
"""

func _build_silhouette_shader() -> void:
	silhouette_shader = Shader.new()
	silhouette_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled;
uniform vec4 silhouette_color : source_color = vec4(0.15, 0.8, 0.95, 1.0);
void fragment() { ALBEDO = silhouette_color.rgb; }
"""

func _refresh_cartoon_style() -> void:
	var queue: Array[Node] = [self]
	while not queue.is_empty():
		var node: Node = queue.pop_back()
		for child in node.get_children(): queue.append(child)
		if not node is MeshInstance3D: continue
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.name == "InkOutline" or mesh_instance.name.begins_with("XRay_"): continue
		var source := mesh_instance.material_override
		if source is StandardMaterial3D:
			mesh_instance.material_override = _mat((source as StandardMaterial3D).albedo_color)
		if mesh_instance.mesh != null and mesh_instance.get_node_or_null("InkOutline") == null:
			_add_outline(mesh_instance)

func _refresh_occlusion_silhouettes() -> void:
	var actors: Array[Node] = []
	for group_name in ["storm_player", "storm_faction_actors", "storm_wanderers", "storm_companions", "storm_enemies"]:
		for actor in get_tree().get_nodes_in_group(group_name):
			if is_instance_valid(actor) and not actors.has(actor): actors.append(actor)
	for actor_node in actors:
		if not actor_node is Node3D: continue
		var actor := actor_node as Node3D
		var overlay := actor.get_node_or_null("OcclusionSilhouette") as Node3D
		if overlay == null:
			overlay = Node3D.new()
			overlay.name = "OcclusionSilhouette"
			actor.add_child(overlay)
			var meshes: Array[Node] = [actor]
			while not meshes.is_empty():
				var current: Node = meshes.pop_back()
				for child in current.get_children():
					if child.name == "InkOutline" or child.name == "OcclusionSilhouette": continue
					meshes.append(child)
				if current is MeshInstance3D and (current as MeshInstance3D).mesh != null:
					var duplicate := MeshInstance3D.new()
					duplicate.name = "XRay_" + current.name
					duplicate.mesh = (current as MeshInstance3D).mesh
					duplicate.transform = actor.global_transform.affine_inverse() * (current as MeshInstance3D).global_transform
					var material := ShaderMaterial.new()
					material.shader = silhouette_shader
					material.set_shader_parameter("silhouette_color", _actor_silhouette_color(actor))
					duplicate.material_override = material
					duplicate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					overlay.add_child(duplicate)
		var target := actor.global_position + Vector3(0.0, 0.85, 0.0)
		var query := PhysicsRayQueryParameters3D.create(camera.global_position, target)
		query.collide_with_areas = false
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		overlay.visible = not hit.is_empty() and hit.collider != actor

func _actor_silhouette_color(actor: Node3D) -> Color:
	var key := actor.name.to_lower()
	if key.contains("glen"): return Color("#ef6257")
	if key.contains("gandharva"): return Color("#e4bc55")
	if key.contains("silver") or key.contains("scale"): return Color("#53c5ce")
	if key.contains("ure"): return Color("#a981d5")
	return Color("#f4e7cd")

func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--bench":
			bench_enabled = true
			if i + 1 < args.size() and args[i + 1].is_valid_float(): bench_duration = float(args[i + 1])
		elif args[i] == "--out" and i + 1 < args.size():
			bench_out = args[i + 1]
		elif args[i] == "--smoke":
			smoke_enabled = true
		elif args[i] == "--glen-smoke":
			glen_smoke_enabled = true
		elif args[i] == "--s1f-smoke":
			s1f_smoke_enabled = true
		elif args[i] == "--s1g-smoke":
			s1g_smoke_enabled = true
		elif args[i] == "--s1h-smoke":
			s1h_smoke_enabled = true
		elif args[i] == "--s1h-bench":
			s1h_bench_enabled = true
		elif args[i] == "--s1i-smoke":
			s1i_smoke_enabled = true
		elif args[i] == "--s1i-bench":
			s1i_bench_enabled = true
		elif args[i] == "--s1j-smoke":
			s1j_smoke_enabled = true
		elif args[i] == "--s1j-bench":
			s1j_bench_enabled = true
		elif args[i] == "--s1n-bench":
			s1n_bench_enabled = true
		elif args[i] == "--s1m-preview-window":
			s1m_preview_mode = "window"
		elif args[i] == "--s1m-preview-alliance":
			s1m_preview_mode = "alliance"
		elif args[i] == "--capture" and i + 1 < args.size():
			capture_path = args[i + 1]

func _build_world() -> void:
	var env_node := WorldEnvironment.new()
	world_environment = Environment.new()
	world_environment.background_mode = Environment.BG_SKY
	sky_material = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_material
	world_environment.sky = sky
	world_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_environment.ambient_light_color = Color("d4c7aa")
	world_environment.ambient_light_energy = 0.65
	env_node.environment = world_environment
	add_child(env_node)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_color = Color("ffe0a1")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 32.0
	add_child(sun)
	_apply_day_night_palette()
	_box("Yard", Vector3(0,-0.22,0), Vector3(22,0.4,18), Color("78965f"))
	_add_box_collider(Vector3(0,-0.22,0), Vector3(22,0.4,18))
	_box("StonePath", Vector3(0,0.01,4.6), Vector3(3,0.08,8), Color("aa987c"))
	_box("HouseBack", Vector3(0,1.45,-6.0), Vector3(7.3,2.9,0.22), Color("d9c89e"))
	_box("HouseLeft", Vector3(-3.55,1.45,-3.4), Vector3(0.22,2.9,5.4), Color("d9c89e"))
	_box("HouseRight", Vector3(3.55,1.45,-3.4), Vector3(0.22,2.9,5.4), Color("d9c89e"))
	_box("FrontWallLeft", Vector3(-2.2,1.45,-0.72), Vector3(2.9,2.9,0.22), Color("cdb78d"))
	front_wall = _box("FrontWallRight", Vector3(2.2,1.45,-0.72), Vector3(2.9,2.9,0.22), Color("cdb78d"))
	for p in [Vector3(0,1.45,-6.0), Vector3(-3.55,1.45,-3.4), Vector3(3.55,1.45,-3.4), Vector3(-2.2,1.45,-0.72), Vector3(2.2,1.45,-0.72)]:
		_add_box_collider(p, Vector3(7.3,2.9,0.22) if is_equal_approx(p.z,-6.0) else (Vector3(0.22,2.9,5.4) if absf(p.x)>3.0 else Vector3(2.9,2.9,0.22)))
	house_roof = Node3D.new()
	house_roof.name = "RoofFade"
	add_child(house_roof)
	_box_parent(house_roof,"Roof",Vector3(0,3.45,-3.4),Vector3(8.1,0.45,6.2),Color("594238"))
	_box_parent(house_roof,"RoofRidge",Vector3(0,3.82,-3.4),Vector3(0.45,0.3,6.4),Color("382d29"))
	_box("Door",Vector3(0,1.05,-0.52),Vector3(1.2,2.1,0.12),Color("574131"))
	for x in [-3.45,3.45]:
		for z in [-5.9,-0.8]: _box("HanokPost",Vector3(x,1.55,z),Vector3(0.2,3.1,0.2),Color("563a2a"))
	for p in [Vector3(-2.6,0,-7.0),Vector3(-7,0,-1),Vector3(7,0,3),Vector3(6,0,-6),Vector3(-7,0,5)]:
		var t := _make_tree(p)
		tree_nodes.append(t)
	fence_root = Node3D.new()
	fence_root.name = "FencePieces"
	add_child(fence_root)
	for i in range(3): _fence_piece(Vector3(-5.5 + i*1.5,0.55,5.5),0.0)
	for i in range(3): _fence_piece(Vector3(-5.5,0.55,5.5 + i*1.5),90.0)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(0, 0.05, 2.2)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.7
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = 0.84
	player.add_child(collider)
	_add_character_mesh(player, Vector3.ZERO, Color("315d83"))
	add_child(player)

func _build_training_dummy() -> void:
	training_dummy = Node3D.new()
	training_dummy.name = "PracticeDummy"
	training_dummy.position = Vector3(1.7, 0.0, 2.2)
	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.48
	capsule.height = 1.8
	mesh.mesh = capsule
	mesh.position.y = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("b65e4c")
	mesh.material_override = mat
	training_dummy.add_child(mesh)
	add_child(training_dummy)

func _build_camera() -> void:
	pivot = Node3D.new()
	add_child(pivot)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = zooms[zoom_index]
	camera.position = Vector3(0,15,15)
	camera.rotation_degrees.x = -45
	pivot.add_child(camera)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "CanvasLayer"
	layer.layer = 100
	add_child(layer)
	var backing := ColorRect.new()
	backing.position = Vector2(10,8)
	backing.size = Vector2(1040,92)
	backing.color = Color(0.035,0.045,0.06,0.82)
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(backing)
	status = Label.new()
	status.position = Vector2(18,16)
	status.size = Vector2(1020,84)
	status.z_index = 1
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_theme_font_size_override("font_size",18)
	status.add_theme_color_override("font_color",Color.WHITE)
	layer.add_child(status)
	condition_status = Label.new()
	condition_status.position = Vector2(14, 670)
	condition_status.size = Vector2(1250, 34)
	condition_status.add_theme_font_size_override("font_size", 12)
	condition_status.add_theme_color_override("font_color", Color("#f4e7cd"))
	condition_status.add_theme_color_override("font_shadow_color", Color(0,0,0,0.9))
	condition_status.add_theme_constant_override("shadow_offset_x", 1)
	condition_status.add_theme_constant_override("shadow_offset_y", 1)
	condition_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(condition_status)
	faction_relations.build_hud(layer)
	_build_diplomacy_ui(layer)
func _physics_process(delta: float) -> void:
	if bench_enabled or player == null: return
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_A): move.x -= 1.0
	if Input.is_key_pressed(KEY_D): move.x += 1.0
	if Input.is_key_pressed(KEY_W): move.y -= 1.0
	if Input.is_key_pressed(KEY_S): move.y += 1.0
	var sprinting := Input.is_key_pressed(KEY_SHIFT) and move.length() > 0.0
	condition.record_running(delta, sprinting)
	_move_player(move, delta, sprinting)

func _move_player(move: Vector2, delta: float, sprinting := false) -> void:
	if condition != null and condition.knocked_down_state:
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		return
	move = move.normalized()
	var world_move := Vector3(move.x,0,move.y).rotated(Vector3.UP, yaw)
	var speed: float = MOVE_SPEED * condition.movement_multiplier() * (1.5 if sprinting else 1.0)
	player.velocity.x = world_move.x * speed
	player.velocity.z = world_move.z * speed
	if not player.is_on_floor(): player.velocity.y -= GRAVITY * delta
	else: player.velocity.y = 0.0
	player.move_and_slide()
	pivot.position.x = player.position.x
	pivot.position.z = player.position.z

func _process(delta: float) -> void:
	save_elapsed += delta
	if save_elapsed >= 300.0:
		save_elapsed = fposmod(save_elapsed, 300.0)
		_save_game("auto")
	if save_notice_left > 0.0: save_notice_left = maxf(0.0, save_notice_left - delta)
	if Input.is_action_just_pressed("ui_cancel"): get_tree().quit()
	style_refresh_elapsed += delta
	if style_refresh_elapsed >= 1.0:
		style_refresh_elapsed = 0.0
		_refresh_cartoon_style()
	occlusion_refresh_elapsed += delta
	if occlusion_refresh_elapsed >= 0.12:
		occlusion_refresh_elapsed = 0.0
		_refresh_occlusion_silhouettes()
	if rotate_elapsed < 0.3:
		rotate_elapsed += delta
		var t := smoothstep(0.0,1.0,rotate_elapsed/0.3)
		yaw = lerp_angle(rotate_from,rotate_to,t)
		pivot.rotation.y = yaw
	if bench_enabled: _bench_step(delta)
	if combat != null:
		combat.tick(delta)
	if condition != null:
		var down_before_tick: bool = condition.knocked_down_state
		condition.tick(delta, glen_encounter.live_enemy_count() if glen_encounter != null else 0)
		if not down_before_tick and condition.knocked_down_state:
			if glen_encounter.live_enemy_count() > 0: _capture_player(glen_encounter.nearest_enemy_faction_id(player.global_position))
			else: faction_relations.set_captive_by(glen_encounter.nearest_enemy_faction_id(player.global_position))
		elif down_before_tick and not condition.knocked_down_state:
			faction_relations.record_release()
	_update_fade()
	_update_companion_hud()
	var prompt_faction_id := _nearest_faction_in_range()
	var prompt := "F %s\uC640 \uC678\uAD50" % faction_relations._get_faction(prompt_faction_id).get("name", prompt_faction_id) if not prompt_faction_id.is_empty() else ("F \uCC44\uC9D1 \uAC00\uB2A5" if _nearest_tree_in_range() != null else "\uB098\uBB34\uC5D0 \uAC00\uAE4C\uC774 \uAC00\uC11C F")
	var weapon_line := ""
	if combat != null and not combat.weapons.is_empty():
		var weapon: Dictionary = combat.weapons[combat.weapon_index]
		weapon_line = "%s [%s]  B %s | Q %s (%.1fs) | E %s (%.1fs) | R 궁극 준비 중" % [weapon.name, weapon.role, weapon.basic.name, weapon.q.name, combat.cooldowns.q, weapon.e.name, combat.cooldowns.e]
	var seed_line := "글렌 적 %d  씨숨 %d  내구 %d  세력 무리 %d명" % [glen_encounter.live_enemy_count(), glen_encounter.seed_breath_total, int(player.get_meta("health", 100)), faction_patrols.get_total_members() if faction_patrols != null else 0] if glen_encounter != null else ""
	var affiliation_line := "무소속" if faction_relations.affiliation_id.is_empty() else "%s · %s" % [faction_relations._get_faction(faction_relations.affiliation_id).get("name", faction_relations.affiliation_id), faction_relations.rank]
	var village_line := "깃발 없음 · H 빈 땅에 고을 세우기" if faction_patrols.player_settlement.is_empty() else "고을 곳간 %d · P 목재 넣기 · %.1f VP" % [int(faction_patrols.player_settlement.resources), faction_patrols.get_player_vp()]
	status.text = "STORM S1R | WASD | Q/E Rotate | Wheel Zoom | F Interact | Ctrl+Q/E Skills | R Linked Skill | U Promotion | F6 Save\n%s\n%s\n%s\n\uC18C\uC18D %s  |  \uBAA9\uC7AC %d  \uB3D9\uB8CC %d/6  \uC6B8\uD0C0\uB9AC %d  \uADF8\uB9BC\uC790 %s/%d  |  %s" % [weapon_line,seed_line,village_line,affiliation_line,wood,companions.size(),fence_count,"\uB0AE\uC74C" if shadow_resolution < 2048 else "\uBCF4\uD1B5",shadow_resolution,prompt]
	if condition_status != null and condition != null:
		var weapon_id := str(combat.weapons[combat.weapon_index].get("id", "")) if combat != null and not combat.weapons.is_empty() else ""
		var weapon_name := str(combat.weapons[combat.weapon_index].get("name", "무기")) if combat != null and not combat.weapons.is_empty() else "무기"
		condition_status.text = condition.get_hud_text(weapon_id, weapon_name) + " | " + condition.get_state_text(glen_encounter.live_enemy_count() if glen_encounter != null else 0) + " | Shift 달리기"
	if prisoner_active: condition_status.text = "포로 · " + prisoner_status.text
	if advancement_panel != null and advancement_panel.visible: _refresh_advancement_panel()
	if save_notice_left > 0.0: condition_status.text += " | " + save_notice
	if save_menu != null and save_menu.visible: status.text += "\n선택 슬롯 %d · F5 저장 · F9 불러오기 · F6 닫기" % selected_save_slot

func _toggle_advancement_panel() -> void:
	if advancement_panel == null:
		advancement_panel = PanelContainer.new()
		advancement_panel.position = Vector2(340, 150)
		advancement_panel.size = Vector2(650, 520)
		var box := VBoxContainer.new(); box.name = "AdvancementBox"
		advancement_panel.add_child(box)
		var title := Label.new(); title.text = "Promotion Path · Stage 1 → Stage 2"
		box.add_child(title)
		advancement_status = Label.new(); advancement_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(advancement_status)
		for i in range(2):
			var button := Button.new()
			button.name = "PromotionChoice%d" % i
			button.pressed.connect(func(): _choose_promotion(i))
			box.add_child(button)
		var second := Label.new(); second.name = "SecondPromotionInfo"
		second.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		second.custom_minimum_size = Vector2(560, 42)
		box.add_child(second)
		var second_button := Button.new(); second_button.name = "SecondPromotionButton"
		second_button.text = "Choose second promotion"
		second_button.pressed.connect(_choose_second_promotion)
		box.add_child(second_button)
		var event_button := Button.new(); event_button.name = "FactionEventButton"
		event_button.text = "Visit faction outpost · begin follow-up"
		event_button.pressed.connect(_start_faction_follow_up)
		box.add_child(event_button)
		advancement_event_status = Label.new(); advancement_event_status.name = "FactionEventStatus"
		advancement_event_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(advancement_event_status)
		for i in range(2):
			var event_choice := Button.new(); event_choice.name = "FactionEventChoice%d" % i
			event_choice.pressed.connect(func(): _choose_faction_follow_up(i))
			event_choice.visible = false
			advancement_event_buttons.append(event_choice)
			box.add_child(event_choice)
		var close := Button.new(); close.text = "Close (U)"; close.pressed.connect(func(): advancement_panel.hide())
		box.add_child(close)
		_hud_layer().add_child(advancement_panel)
	else:
		advancement_panel.visible = not advancement_panel.visible
	if advancement_panel.visible: _refresh_advancement_panel()

func _refresh_advancement_panel() -> void:
	if advancement_panel == null or advancement_status == null: return
	if combat == null or combat.weapons.is_empty(): return
	var weapon: Dictionary = combat.weapons[combat.weapon_index]
	var weapon_id := str(weapon.get("id", ""))
	var choices: Array = advancement.branches_for(combat.weapon_index)
	var path: Dictionary = advancement.path_for(combat.weapon_index)
	var selected: Dictionary = advancement_state.get(weapon_id, {})
	var eligible: bool = advancement.eligible_first(weapon_id, condition, faction_relations.reputation)
	var mastery := int(condition.weapon_skills.get(weapon_id, 1))
	var reputation := advancement.faction_score(combat.weapon_index, faction_relations.reputation)
	var first_state := "READY" if eligible else "LOCKED: " + advancement.first_reason(weapon_id, condition, faction_relations.reputation)
	var second_stage := "Stage 2: LOCKED"
	if selected.has("second_promotion"): second_stage = "Stage 2: " + str(selected.second_promotion.get("name", "complete"))
	advancement_status.text = "%s · %s exclusive\nStage 1 · mastery %d/3 | %s reputation %d/25 · %s\nStage 2 · mastery 6 + %s reputation 50 + follow-up choice · %s | first promotion: %s" % [weapon.get("name", "Weapon"), path.faction_name, mastery, path.faction_name, reputation, first_state, path.faction_name, second_stage, selected.get("name", "none")]
	for i in range(2):
		var choice: Dictionary = choices[i]
		var button: Button = advancement_panel.get_node("AdvancementBox/PromotionChoice%d" % i)
		button.text = "%s | changes %s: %s" % [choice.name, str(choice.slot).to_upper(), choice.variant]
		button.disabled = not eligible or not selected.is_empty()
	var second_label: Label = advancement_panel.get_node("AdvancementBox/SecondPromotionInfo")
	var second_skill := advancement.second_technique(combat.weapon_index)
	second_label.text = "Stage 2: %s\n%s" % [second_skill.name, advancement.second_reason(combat.weapon_index, condition, faction_relations.reputation, selected, advancement_events)]
	var second_button: Button = advancement_panel.get_node("AdvancementBox/SecondPromotionButton")
	second_button.disabled = not advancement.eligible_second(combat.weapon_index, condition, faction_relations.reputation, selected, advancement_events) or selected.has("second_promotion")
	second_button.text = "Stage 2 complete · %s" % selected.second_promotion.name if selected.has("second_promotion") else "Choose Stage 2: %s" % second_skill.name
	var event_button: Button = advancement_panel.get_node("AdvancementBox/FactionEventButton")
	var event_id := str(path.event)
	var event_state: Dictionary = advancement_events.get(event_id, {})
	event_button.text = "Follow-up complete · choice %s" % event_state.get("choice", "") if bool(event_state.get("completed", false)) else "Visit %s outpost · begin follow-up" % path.faction_name
	event_button.disabled = bool(event_state.get("completed", false)) or not _near_faction_outpost(str(path.faction))
	if active_advancement_event.is_empty() and bool(event_state.get("completed", false)):
		advancement_event_status.text = "Follow-up recorded · choice %s · %s" % [event_state.get("choice", ""), event_state.get("outcome", "")]
	elif active_advancement_event.is_empty():
		advancement_event_status.text = "Visit the %s outpost to begin its short follow-up." % path.faction_name
	else:
		var active_def: Dictionary = advancement_event_definitions.get(active_advancement_event, {})
		advancement_event_status.text = str(active_def.get("prompt", "Choose how to respond."))
	for i in range(advancement_event_buttons.size()):
		var button := advancement_event_buttons[i]
		button.visible = not active_advancement_event.is_empty()
		if button.visible:
			var active_def: Dictionary = advancement_event_definitions.get(active_advancement_event, {})
			var event_choices: Array = active_def.get("choices", [])
			button.text = str(event_choices[i].get("label", "Choose")) if i < event_choices.size() else "Choose"
			button.disabled = i >= event_choices.size()

func _choose_promotion(choice_index: int) -> bool:
	var weapon: Dictionary = combat.weapons[combat.weapon_index]
	var weapon_id := str(weapon.get("id", ""))
	if choice_index < 0 or choice_index >= advancement.branches_for(combat.weapon_index).size(): return false
	if not advancement.eligible_first(weapon_id, condition, faction_relations.reputation):
		_save_notice("Promotion denied ? " + advancement.first_reason(weapon_id, condition, faction_relations.reputation))
		_refresh_advancement_panel()
		return false
	if advancement_state.has(weapon_id): return false
	var choice: Dictionary = advancement.branches_for(combat.weapon_index)[choice_index]
	choice["promotion_name"] = advancement.path_for(combat.weapon_index).first
	choice["faction_id"] = advancement.path_for(combat.weapon_index).faction
	advancement_state[weapon_id] = choice.duplicate(true)
	_apply_promotion_variant(weapon_id, choice)
	_save_notice("First promotion: " + str(choice.name))
	_refresh_advancement_panel()
	return true

func _apply_promotion_variant(weapon_id: String, choice: Dictionary) -> void:
	combat.promotion_variants[weapon_id] = {"slot": choice.slot, "name": choice.variant, "power_bonus": 2 if str(choice.slot) == "q" else 0, "cooldown_bonus": 1.0, "guard_bonus": 0.5}
	if choice.has("second_promotion"):
		combat.second_promotion_techniques[weapon_id] = choice.second_promotion.duplicate(true)

func _choose_second_promotion() -> bool:
	var weapon: Dictionary = combat.weapons[combat.weapon_index]
	var weapon_id := str(weapon.get("id", ""))
	var selected: Dictionary = advancement_state.get(weapon_id, {})
	if not advancement.eligible_second(combat.weapon_index, condition, faction_relations.reputation, selected, advancement_events):
		_save_notice("Second promotion denied · " + advancement.second_reason(combat.weapon_index, condition, faction_relations.reputation, selected, advancement_events))
		_refresh_advancement_panel()
		return false
	var skill := advancement.second_technique(combat.weapon_index)
	selected["second_promotion"] = skill.duplicate(true)
	advancement_state[weapon_id] = selected
	combat.second_promotion_techniques[weapon_id] = skill.duplicate(true)
	_save_notice("Second promotion: " + str(skill.name))
	_refresh_advancement_panel()
	return true

func _load_advancement_event_definitions() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ADVANCEMENT_EVENT_DATA))
	if not parsed is Dictionary: return
	for event in parsed.get("events", []): advancement_event_definitions[str(event.get("id", ""))] = event

func _near_faction_outpost(faction_id: String) -> bool:
	if faction_patrols == null or not faction_patrols.groups.has(faction_id): return false
	var group: Dictionary = faction_patrols.groups[faction_id]
	return player.global_position.distance_to(group.root.global_position) <= 3.5

func _start_faction_follow_up() -> bool:
	var event_id := str(advancement.path_for(combat.weapon_index).event)
	var definition: Dictionary = advancement_event_definitions.get(event_id, {})
	if definition.is_empty() or not _near_faction_outpost(str(definition.get("faction", ""))): return false
	if bool(advancement_events.get(event_id, {}).get("completed", false)): return false
	active_advancement_event = event_id
	_refresh_advancement_panel()
	return true

func _choose_faction_follow_up(choice_index: int) -> bool:
	if active_advancement_event.is_empty(): return false
	var definition: Dictionary = advancement_event_definitions.get(active_advancement_event, {})
	var choices: Array = definition.get("choices", [])
	if choice_index < 0 or choice_index >= choices.size(): return false
	var choice: Dictionary = choices[choice_index]
	advancement_events[active_advancement_event] = {"completed": true, "choice": str(choice.id), "outcome": str(choice.outcome)}
	_save_notice(str(choice.outcome))
	active_advancement_event = ""
	_refresh_advancement_panel()
	return true

func _toggle_save_menu() -> void:
	if save_menu == null:
		var layer := _hud_layer()
		save_menu = PanelContainer.new()
		save_menu.position = Vector2(420, 205)
		save_menu.size = Vector2(440, 260)
		var box := VBoxContainer.new()
		save_menu.add_child(box)
		var title := Label.new()
		title.text = "게임 저장 / 불러오기"
		box.add_child(title)
		for slot in range(1, 4):
			var row := HBoxContainer.new()
			var choose := Button.new()
			choose.text = "슬롯 %d 선택" % slot
			choose.pressed.connect(func(): selected_save_slot = slot)
			row.add_child(choose)
			var save_button := Button.new()
			save_button.text = "저장"
			save_button.pressed.connect(func(): _save_game(str(slot)))
			row.add_child(save_button)
			var load_button := Button.new()
			load_button.text = "불러오기"
			load_button.pressed.connect(func(): _load_game(str(slot)))
			row.add_child(load_button)
			box.add_child(row)
		var auto_label := Label.new()
		auto_label.text = "자동 저장: 5분마다 · F6 닫기"
		box.add_child(auto_label)
		layer.add_child(save_menu)
		save_menu.visible = true
	else:
		save_menu.visible = not save_menu.visible

func _save_game(slot: String) -> bool:
	var snapshot := _capture_save_state()
	snapshot["version"] = SAVE_VERSION
	snapshot["saved_at"] = Time.get_datetime_string_from_system(true, true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(save_dir))
	var file := FileAccess.open(save_dir + "save_%s.json" % slot, FileAccess.WRITE)
	if file == null:
		_save_notice("저장 실패: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(snapshot, "\t"))
	file.close()
	_save_notice("슬롯 %s 저장 완료" % slot)
	return true

func _capture_save_state() -> Dictionary:
	var state: Dictionary = {"player": {}, "companions": [], "factions": {}, "settlement": {}, "game_time": 0.0, "advancement": advancement_state.duplicate(true), "advancement_events": advancement_events.duplicate(true)}
	var parts: Dictionary = {}
	for key in condition.body_parts:
		var part: Dictionary = condition.body_parts[key]
		parts[key] = {"health": int(part.health), "max_health": int(part.max_health)}
	state.player = {"position": _vec3_array(player.global_position), "rotation_y": player.rotation.y, "parts": parts, "skills": condition.skills.duplicate(true), "skill_xp": condition.skill_xp.duplicate(true), "weapon_skills": condition.weapon_skills.duplicate(true), "weapon_skill_xp": condition.weapon_skill_xp.duplicate(true), "items": 3, "wood": wood, "fence_count": fence_count, "affiliation": faction_relations.affiliation_id, "rank": faction_relations.rank, "reputation": faction_relations.reputation.duplicate(true), "captive_by": faction_relations.captive_by, "captive_release_count": faction_relations.captive_release_count, "prisoner_active": prisoner_active, "prisoner_faction": prisoner_faction_id, "prisoner_escape_roll": prisoner_escape_roll_override, "selected_weapon": combat.weapon_index}
	for companion in companions:
		if not is_instance_valid(companion): continue
		state.companions.append({"id": str(companion.definition.get("id", "")), "position": _vec3_array(companion.global_position), "parts": _condition_snapshot(companion.condition), "fallen": companion.fallen})
	var factions := {"reputation": faction_relations.reputation.duplicate(true), "relations": faction_patrols.relation_scores.duplicate(true), "groups": {}, "winner": faction_patrols.winner_id, "virtual_seconds": faction_patrols.virtual_seconds, "elapsed": faction_patrols.elapsed, "vp_tick": faction_patrols.vp_tick, "counter_target": faction_patrols.counter_target_id, "player_truces": faction_patrols.player_truces.duplicate(true)}
	for id in faction_patrols.groups:
		var group: Dictionary = faction_patrols.groups[id]
		factions.groups[id] = {"position": _vec3_array(group.root.global_position), "resources": group.resources, "level": group.level, "members": faction_patrols.get_group_members(str(id)), "heading_to_resource": group.heading_to_resource, "vp_fights": group.vp_fights}
	state.factions = factions
	if not faction_patrols.player_settlement.is_empty():
		var settlement: Dictionary = faction_patrols.player_settlement
		state.settlement = {"position": [settlement.position.x, settlement.position.y], "owner_id": settlement.owner_id, "resources": settlement.resources, "durability": settlement.durability, "market_trades": faction_patrols.player_market_trades}
	state.game_time = faction_patrols.virtual_seconds
	return state

func _condition_snapshot(target: Node) -> Dictionary:
	return {"parts": target.body_parts.duplicate(true), "skills": target.skills.duplicate(true), "skill_xp": target.skill_xp.duplicate(true), "weapon_skills": target.weapon_skills.duplicate(true), "weapon_skill_xp": target.weapon_skill_xp.duplicate(true), "knocked_down": target.knocked_down_state, "recovery_left": target.recovery_left}

func _load_game(slot: String) -> bool:
	var path := save_dir + "save_%s.json" % slot
	if not FileAccess.file_exists(path): _save_notice("슬롯 %s 저장 파일 없음" % slot); return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("version", -1)) != SAVE_VERSION:
		_save_notice("저장 버전이 달라 불러오기를 거부했습니다")
		return false
	var payload: Dictionary = parsed.duplicate(true)
	payload.erase("version")
	payload.erase("saved_at")
	_restore_save_state(payload)
	_save_notice("슬롯 %s 불러오기 완료" % slot)
	return true

func _restore_save_state(state: Dictionary) -> void:
	var saved: Dictionary = state.player
	player.global_position = _array_vec3(saved.position)
	player.rotation.y = float(saved.rotation_y)
	for key in saved.parts: condition.body_parts[key].health = int(saved.parts[key].health)
	condition.skills = saved.skills.duplicate(true); condition.skill_xp = saved.skill_xp.duplicate(true)
	condition.weapon_skills = saved.weapon_skills.duplicate(true); condition.weapon_skill_xp = saved.weapon_skill_xp.duplicate(true)
	faction_relations.affiliation_id = str(saved.affiliation); faction_relations.rank = str(saved.rank)
	faction_relations.reputation = saved.reputation.duplicate(true); faction_relations.captive_by = str(saved.captive_by)
	faction_relations.captive_release_count = int(saved.captive_release_count)
	wood = int(saved.get("wood", 0)); fence_count = int(saved.get("fence_count", 0))
	prisoner_active = bool(saved.get("prisoner_active", false)); prisoner_faction_id = str(saved.get("prisoner_faction", ""))
	prisoner_escape_roll_override = float(saved.get("prisoner_escape_roll", -1.0))
	advancement_state = state.get("advancement", {}).duplicate(true)
	advancement_events = state.get("advancement_events", {}).duplicate(true)
	combat.promotion_variants.clear()
	combat.second_promotion_techniques.clear()
	for weapon_id in advancement_state:
		_apply_promotion_variant(str(weapon_id), advancement_state[weapon_id])
	combat.select_weapon(int(saved.selected_weapon))
	for companion in companions: companion.queue_free()
	companions.clear()
	for entry in state.companions:
		for definition in wanderer_definitions:
			if str(definition.get("id", "")) != str(entry.id): continue
			_spawn_saved_companion(definition)
			var companion: CharacterBody3D = companions.back()
			companion.global_position = _array_vec3(entry.position)
			_restore_condition(companion.condition, entry.parts)
			companion.fallen = bool(entry.fallen)
			break
	var faction_state: Dictionary = state.factions
	faction_relations.reputation = faction_state.reputation.duplicate(true)
	faction_patrols.relation_scores = faction_state.relations.duplicate(true)
	faction_patrols.virtual_seconds = float(state.game_time)
	faction_patrols.elapsed = float(faction_state.elapsed); faction_patrols.vp_tick = float(faction_state.vp_tick)
	faction_patrols.winner_id = str(faction_state.winner); faction_patrols.counter_target_id = str(faction_state.counter_target)
	faction_patrols.player_truces = faction_state.player_truces.duplicate(true)
	for id in faction_state.groups:
		if not faction_patrols.groups.has(id): continue
		var group: Dictionary = faction_patrols.groups[id]; var g: Dictionary = faction_state.groups[id]
		group.root.global_position = _array_vec3(g.position); group.resources = int(g.resources); group.level = int(g.level)
		group.heading_to_resource = bool(g.heading_to_resource); group.vp_fights = int(g.vp_fights)
		_set_group_size(str(id), int(g.members))
	if not faction_patrols.player_settlement.is_empty(): faction_patrols.player_settlement.root.queue_free()
	faction_patrols.player_settlement.clear()
	var settlement: Dictionary = state.settlement
	if not settlement.is_empty():
		var pos: Array = settlement.position
		faction_patrols.place_player_flag(Vector3(float(pos[0]), 0.0, float(pos[1])))
		faction_patrols.player_settlement.owner_id = str(settlement.owner_id)
		faction_patrols.player_settlement.resources = int(settlement.resources)
		faction_patrols.player_settlement.durability = int(settlement.durability)
		faction_patrols.player_market_trades = int(settlement.market_trades)
	condition.changed.emit(); faction_relations.changed.emit(); faction_patrols._refresh_vp_hud(); _update_camera()
	prisoner_panel.visible = prisoner_active
	if prisoner_active:
		var score := int(faction_relations.reputation.get(prisoner_faction_id, 0))
		var ransom := _ransom_cost(prisoner_faction_id)
		prisoner_status.text = "쓰러진 뒤 적 무리에게 붙잡혔습니다. 평판 %d · 몸값 목재 %d\n탈출 확률은 부상 부위 수에 따라 낮아집니다." % [score, ransom]
		prisoner_buttons.ransom.disabled = wood < ransom
		prisoner_buttons.release.disabled = score < int(prisoner_rules.get("reputation_release_min", 30))

func _spawn_saved_companion(definition: Dictionary) -> void:
	var member := CompanionScript.new() as CharacterBody3D
	member.name = str(definition.get("name", "동료"))
	member.add_to_group("storm_companions")
	add_child(member)
	member.setup(definition, player, faction_relations, training_dummy, companions.size())
	companions.append(member)

func _restore_condition(target: Node, saved: Dictionary) -> void:
	target.body_parts = saved.parts.duplicate(true); target.skills = saved.skills.duplicate(true)
	target.skill_xp = saved.skill_xp.duplicate(true); target.weapon_skills = saved.weapon_skills.duplicate(true)
	target.weapon_skill_xp = saved.weapon_skill_xp.duplicate(true); target.knocked_down_state = bool(saved.knocked_down)
	target.recovery_left = float(saved.recovery_left); target.changed.emit()

func _set_group_size(faction_id: String, count: int) -> void:
	var group: Dictionary = faction_patrols.groups[faction_id]
	var members: Array = group.members
	while members.size() > count: members.pop_back().queue_free()
	while members.size() < count:
		var member: Node3D = faction_patrols._make_member(faction_id, members.size(), Color(str(group.definition.get("color", "#887766"))))
		group.root.add_child(member)
		members.append(member)

func _vec3_array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

func _array_vec3(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))

func _save_notice(message: String) -> void:
	save_notice = message; save_notice_left = 4.0
	print("S1O_SAVE_NOTICE %s" % message)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F5: _save_game(str(selected_save_slot))
			KEY_F9: _load_game(str(selected_save_slot))
			KEY_F6: _toggle_save_menu()
			KEY_U: _toggle_advancement_panel()
			KEY_R: combat.use_linked_technique()
			KEY_Q:
				if event.ctrl_pressed: combat.use_slot("q")
				else: _rotate_camera(-PI/2)
			KEY_E:
				if event.ctrl_pressed: combat.use_slot("e")
				else: _rotate_camera(PI/2)

			KEY_F: _interact()
			KEY_ESCAPE:
				if prisoner_active: pass
				elif recruit_panel != null and recruit_panel.visible: recruit_panel.visible = false
				elif diplomacy_panel != null and diplomacy_panel.visible: _close_diplomacy()
			KEY_G: _place_fence()
			KEY_T: _toggle_day_night()
			KEY_1: _set_shadow_quality(true)
			KEY_2: _set_shadow_quality(false)
			KEY_B: combat.use_basic()
			KEY_R: combat.use_ultimate_placeholder()
			KEY_F1: combat.select_weapon(0)
			KEY_F2: combat.select_weapon(1)
			KEY_F3: combat.select_weapon(2)
			KEY_F4: combat.select_weapon(3)
			KEY_J: _accept_faction_join()
			KEY_H:
				if faction_patrols.place_player_flag(player.global_position): print("S1J_FLAG_ACTION pass=true")
				else: print("S1J_FLAG_ACTION pass=false reason=occupied_or_exists")
			KEY_P:
				if not faction_patrols.player_settlement.is_empty() and player.global_position.distance_to(faction_patrols.player_settlement.root.global_position) <= 3.5:
					var deposited := wood
					var vp: float = faction_patrols.deposit_player_resources(deposited)
					wood = 0
					print("S1J_DEPOSIT_ACTION amount=%d player_vp=%.1f" % [deposited, vp])
				else:
					print("S1J_DEPOSIT_ACTION amount=0 reason=not_near_settlement")
			KEY_ENTER:
				if faction_patrols != null and not faction_patrols.winner_id.is_empty(): get_tree().reload_current_scene()
				else: _toggle_inside()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_index = posmod(zoom_index + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), zooms.size())
			camera.size = zooms[zoom_index]
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_select_tree_at_mouse(event.position)

func _run_combat_smoke() -> void:
	var switches_ok := true
	var bundles_ok := true
	var use_count := 0
	var cooldown_blocks := true
	var cooldown_recovers := true
	var previous_bundle := ""
	player.position = Vector3(0.0, 0.05, 0.0)
	for i in range(combat.weapons.size()):
		player.position = Vector3(0.0, 0.05, 0.0)
		combat.select_weapon(i)
		var weapon: Dictionary = combat.weapons[i]
		var bundle := "%s|%s|%s|%s" % [weapon.basic.name,weapon.q.name,weapon.e.name,weapon.ultimate.name]
		if i > 0 and bundle == previous_bundle: bundles_ok = false
		previous_bundle = bundle
		switches_ok = switches_ok and combat.weapon_index == i
		if combat.use_basic(): use_count += 1
		for slot in ["q", "e"]:
			if combat.use_slot(slot): use_count += 1
			if combat.use_slot(slot): cooldown_blocks = false
			var cooldown: float = float(weapon[slot].cooldown)
			combat.tick(cooldown + 0.05)
			if not combat.use_slot(slot): cooldown_recovers = false
			else: use_count += 1
	var ultimate_reserved: bool = not combat.use_ultimate_placeholder()
	var passed: bool = switches_ok and bundles_ok and use_count == 20 and cooldown_blocks and cooldown_recovers and ultimate_reserved
	print("WEAPON_COMBAT_SMOKE_%s weapons=%d switches=%s bundles=%s actions=%d cooldown_blocks=%s cooldown_recovers=%s ultimate_reserved=%s" % ["PASS" if passed else "FAIL",combat.weapons.size(),switches_ok,bundles_ok,use_count,cooldown_blocks,cooldown_recovers,ultimate_reserved])
	get_tree().quit(0 if passed else 1)

func _run_glen_smoke() -> void:
	var definitions_ok: bool = glen_encounter.get("definitions").size() == 2
	var coverage_ok := true
	var spawned_count := 0
	var deaths_before := int(glen_encounter.get("seed_breath_total"))
	for enemy_id in ["GLEN_EARTHHAND", "GLEN_SEEDCASTER"]:
		var spawned: CharacterBody3D = glen_encounter.spawn_enemy(enemy_id, player.global_position + Vector3(0.0, 0.0, 1.0))
		if spawned == null:
			coverage_ok = false
			continue
		spawned_count += 1
		combat.target = spawned
		for weapon_index in range(combat.weapons.size()):
			combat.select_weapon(weapon_index)
			var old_health := int(spawned.get("health"))
			combat.use_basic()
			coverage_ok = coverage_ok and int(spawned.get("health")) < old_health
		var safety_hits := 0
		while int(spawned.get("health")) > 0 and safety_hits < 12:
			combat.use_basic()
			safety_hits += 1
		coverage_ok = coverage_ok and int(spawned.get("health")) == 0
	var death_ok: bool = glen_encounter.live_enemy_count() == 2
	var seed_rule_ok: bool = int(glen_encounter.get("seed_breath_total")) - deaths_before == 2
	combat.target = training_dummy
	var passed: bool = definitions_ok and spawned_count == 2 and coverage_ok and death_ok and seed_rule_ok
	print("GLENN_ENCOUNTER_SMOKE_%s data_units=%d spawned=%d weapon_coverage=%s died_and_disappeared=%s seed_breath=%d" % ["PASS" if passed else "FAIL", glen_encounter.get("definitions").size(), spawned_count, coverage_ok, death_ok, int(glen_encounter.get("seed_breath_total"))])
	get_tree().quit(0 if passed else 1)

func _run_s1f_smoke() -> void:
	var body_ok := true
	for part in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]:
		body_ok = body_ok and condition.body_parts.has(part)
		condition.apply_damage(part, 2)
	var arm_ok := true
	condition.body_parts.right_arm.health = 0
	combat.select_weapon(0)
	arm_ok = not combat.use_basic()
	condition.body_parts.right_arm.health = 35
	condition.body_parts.left_leg.health = 0
	var leg_ok := is_equal_approx(condition.movement_multiplier(), 0.55)
	condition.body_parts.right_leg.health = 0
	leg_ok = leg_ok and is_equal_approx(condition.movement_multiplier(), 0.3)
	condition.apply_damage("head", 100)
	var down_ok: bool = condition.knocked_down_state
	condition.tick(float(condition.config.knockdown.recovery_seconds) + 0.1, 1)
	var recovery_captive_ok: bool = not condition.knocked_down_state and condition.captive_indicator and int(condition.body_parts.head.health) == 1
	condition.apply_damage("torso", 100)
	condition.tick(0.1, 1)
	var captive_ok: bool = condition.captive_indicator
	condition.tick(float(condition.config.knockdown.recovery_seconds), 0)
	var recover_ok: bool = not condition.knocked_down_state
	var old_weapon := int(condition.weapon_skills["W_환도"])
	for i in range(5): condition.record_weapon_use("W_환도")
	var weapon_training_ok := int(condition.weapon_skills["W_환도"]) == old_weapon + 1
	var old_toughness := int(condition.skills.toughness)
	for i in range(5): condition.apply_damage("left_arm", 1)
	var toughness_training_ok := int(condition.skills.toughness) == old_toughness + 1
	var old_running := int(condition.skills.running)
	condition.record_running(15.1, true)
	var running_training_ok := int(condition.skills.running) == old_running + 1
	var passed: bool = body_ok and arm_ok and leg_ok and down_ok and recovery_captive_ok and captive_ok and recover_ok and weapon_training_ok and toughness_training_ok and running_training_ok
	print("S1F_SMOKE_%s bodies=%s arm=%s legs=%s knockdown=%s recovery=%s captive_display=%s weapon_xp=%s toughness_xp=%s running_xp=%s" % ["PASS" if passed else "FAIL",body_ok,arm_ok,leg_ok,down_ok,recover_ok,captive_ok,weapon_training_ok,toughness_training_ok,running_training_ok])
	get_tree().quit(0 if passed else 1)

func _accept_faction_join() -> void:
	if not faction_relations.affiliation_id.is_empty(): return
	for faction in faction_relations.factions:
		var id := str(faction.get("id", ""))
		if faction_relations.can_join(id):
			faction_relations.join_faction(id)
			return

func _run_s1g_smoke() -> void:
	var expected_ids := ["glen", "gandharva", "silver_scale", "ure"]
	var actual_ids: Array[String] = []
	for faction in faction_relations.factions: actual_ids.append(str(faction.get("id", "")))
	var start_ok: bool = faction_relations.affiliation_id.is_empty() and faction_relations.rank.is_empty() and faction_relations.reputation.size() == 4 and actual_ids == expected_ids
	for id in faction_relations.reputation.keys(): start_ok = start_ok and int(faction_relations.reputation[id]) == 0
	var relations: Array = faction_relations.config.get("initial_relations", [])
	var relationship_ok := relations.size() == 6 and str(relations[0].get("status", "")) == "\uC801\uB300" and str(relations[0].get("a", "")) == "glen" and str(relations[0].get("b", "")) == "gandharva" and str(relations[1].get("status", "")) == "\uC911\uB9BD" and str(relations[2].get("status", "")) == "\uC911\uB9BD" and not bool(faction_relations._get_faction("ure").get("public_relation", true))
	faction_relations.on_enemy_killed("gandharva")
	var enemy_reward_ok: bool = faction_relations.reputation.gandharva == -12 and faction_relations.reputation.glen == 8 and faction_relations.reputation.ure == 0 and faction_relations.reputation.silver_scale == 0
	faction_relations.on_enemy_killed("glen")
	var member_penalty_ok: bool = faction_relations.reputation.glen == -4 and faction_relations.reputation.gandharva == -4 and faction_relations.reputation.ure == 8
	faction_relations.change_reputation("glen", 999)
	var clamp_ok: bool = faction_relations.reputation.glen == 100
	faction_relations.change_reputation("glen", -70)
	var threshold_ok: bool = faction_relations.reputation.glen == 30 and faction_relations.can_join("glen")
	var joined_ok: bool = faction_relations.join_faction("glen") and faction_relations.affiliation_id == "glen" and faction_relations.rank == "\uC77C\uAC1C\uBCD1\uC0AC"
	var rival_drop_ok: bool = faction_relations.reputation.gandharva == -24 and faction_relations.reputation.ure == -12 and not faction_relations.can_join("silver_scale")
	faction_relations.set_captive_by("glen")
	var release_ok: bool = faction_relations.record_release() == "glen" and faction_relations.last_captor_released_by == "glen" and faction_relations.captive_release_count == 1
	var passed: bool = start_ok and relationship_ok and enemy_reward_ok and member_penalty_ok and clamp_ok and threshold_ok and joined_ok and rival_drop_ok and release_ok
	print("S1G2_REPUTATION_SMOKE_%s start=%s v11_relations=%s enemy_reward=%s member_penalty=%s clamp=%s threshold=%s join_rank=%s rival_drop=%s captive_release=%s" % ["PASS" if passed else "FAIL",start_ok,relationship_ok,enemy_reward_ok,member_penalty_ok,clamp_ok,threshold_ok,joined_ok,rival_drop_ok,release_ok])
	get_tree().quit(0 if passed else 1)

func _run_s1h_smoke() -> void:
	var expected_ids := ["glen", "gandharva", "silver_scale", "ure"]
	var groups_ok: bool = faction_patrols.groups.size() == 4 and faction_patrols.get_total_members() == 16
	for faction_id in expected_ids:
		groups_ok = groups_ok and faction_patrols.get_group_members(faction_id) == 4
	var neutral_result: Dictionary = faction_patrols.resolve_encounter("silver_scale", "ure")
	var neutral_ok := str(neutral_result.get("result", "")) == "pass" and str(neutral_result.get("status", "")) == "neutral"
	var glen_before := int(faction_relations.reputation.glen)
	var gandharva_before := int(faction_relations.reputation.gandharva)
	var battle: Dictionary = faction_patrols.resolve_encounter("glen", "gandharva")
	var winner := str(battle.get("winner", ""))
	var loser := str(battle.get("loser", ""))
	var battle_ok: bool = str(battle.get("result", "")) == "fight" and winner == "glen" and loser == "gandharva" and faction_patrols.get_group_members("gandharva") == 3
	var resource_ok := int(faction_patrols.groups.glen.resources) == int(faction_patrols.config.get("battle_resource_reward", 3)) and int(faction_patrols.groups.gandharva.resources) == 0
	var reputation_ok := int(faction_relations.reputation.glen) == glen_before + int(faction_patrols.config.get("battle_reputation_reward", 3)) and int(faction_relations.reputation.gandharva) == gandharva_before + int(faction_patrols.config.get("battle_reputation_loss", -3))
	var old_position := player.position
	var old_health := int(player.get_meta("health", 100))
	var old_glen_reputation := int(faction_relations.reputation.glen)
	var reactions: Array[String] = []
	faction_patrols.player_reaction.connect(func(_faction_id: String, reaction: String): reactions.append(reaction))
	var glen_root: Node3D = faction_patrols.groups.glen.root
	player.position = glen_root.position + Vector3(0.0, 0.05, 0.0)
	faction_relations.change_reputation("glen", -31 - old_glen_reputation, "s1h_smoke")
	faction_patrols._check_player_encounters()
	var attack_ok := int(player.get_meta("health", 100)) == old_health - int(faction_patrols.config.get("player_attack_damage", 3))
	faction_relations.change_reputation("glen", 60 - int(faction_relations.reputation.glen), "s1h_smoke")
	faction_patrols.player_timers.glen = 0.0
	faction_patrols._check_player_encounters()
	faction_relations.change_reputation("glen", 0 - int(faction_relations.reputation.glen), "s1h_smoke")
	faction_patrols.player_timers.glen = 0.0
	faction_patrols._check_player_encounters()
	var reaction_ok := reactions.has("attack") and reactions.has("greet") and reactions.has("ignore")
	var passed: bool = groups_ok and neutral_ok and battle_ok and resource_ok and reputation_ok and attack_ok and reaction_ok
	player.position = old_position
	player.set_meta("health", old_health)
	faction_relations.change_reputation("glen", old_glen_reputation - int(faction_relations.reputation.glen), "s1h_smoke_restore")
	print("S1H_PATROL_SMOKE_%s factions=%s members=%s hostile_fight=%s neutral_pass=%s resources=%s battle_reputation=%s player_attack=%s player_reactions=%s" % ["PASS" if passed else "FAIL", faction_patrols.groups.size() == 4, groups_ok, battle_ok, neutral_ok, resource_ok, reputation_ok, attack_ok, reaction_ok])
	get_tree().quit(0 if passed else 1)

func _run_s1i_smoke() -> void:
	print("S1I_TIME_SCALE value=8.0 game_seconds=600 wall_seconds=75 resource_unit=integer")
	await get_tree().create_timer(75.0, true, false, true).timeout
	while faction_patrols.virtual_seconds < 600.0: await get_tree().process_frame
	faction_patrols._record_growth_minute()
	var levels_changed := false
	var has_minute_10 := false
	for line in faction_patrols.growth_log:
		if line.contains("minute=10 "): has_minute_10 = true
	for faction_id in faction_patrols.groups:
		if int(faction_patrols.groups[faction_id].level) > 1: levels_changed = true
	var richest := ""
	var richest_resources := -1
	for faction_id in faction_patrols.groups:
		var resources := int(faction_patrols.groups[faction_id].resources)
		if resources > richest_resources:
			richest = str(faction_id)
			richest_resources = resources
	var downgrade_ok := false
	if richest_resources >= 10:
		faction_patrols._set_group_resources(richest, 8, "s1i_smoke_attack")
		downgrade_ok = int(faction_patrols.groups[richest].level) == 1
	var passed: bool = has_minute_10 and levels_changed and downgrade_ok
	print("S1I_SETTLEMENT_SMOKE_%s minutes=%d level_change=%s downgrade=%s max_members=%d" % ["PASS" if passed else "FAIL", faction_patrols.growth_log.size(), levels_changed, downgrade_ok, faction_patrols.get_total_members()])
	for line in faction_patrols.growth_log: print(line)
	get_tree().quit(0 if passed else 1)

func _run_s1j_smoke() -> void:
	var flag_ok: bool = faction_patrols.place_player_flag(Vector3(0.0, 0.05, 4.0))
	var owner_ok: bool = str(faction_patrols.player_settlement.get("owner_id", "")) == "player"
	var old_player_position := player.position
	player.position = Vector3(8.0, 0.05, 6.0)
	var remote_deposit_vp: float = faction_patrols.deposit_player_resources(3)
	var distance_guard_ok: bool = is_equal_approx(remote_deposit_vp, 1.0) and int(faction_patrols.player_settlement.resources) == 0
	player.position = old_player_position
	var deposited_vp: float = faction_patrols.deposit_player_resources(12)
	var deposit_ok: bool = is_equal_approx(deposited_vp, 13.0)
	faction_patrols._update_counter_pressure()
	var counter_ok: bool = not faction_patrols.counter_target_id.is_empty()
	faction_patrols.player_settlement.root.queue_free()
	faction_patrols.player_settlement.clear()
	faction_relations.affiliation_id = "glen"
	var joined_flag_ok: bool = faction_patrols.place_player_flag(Vector3(0.0, 0.05, 4.0))
	var joined_owner_ok: bool = str(faction_patrols.player_settlement.get("owner_id", "")) == "glen"
	faction_patrols.deposit_player_resources(99)
	var faction_row_ok: bool = str(faction_patrols.vp_labels.glen.text).contains("VP")
	faction_patrols.virtual_seconds = 1800.0
	faction_patrols.victory_hold_started = 0.0
	faction_patrols._update_victory()
	var victory_ok: bool = faction_patrols.winner_id == "glen" and faction_patrols.victory_panel.visible
	faction_patrols.winner_id = ""
	faction_patrols.victory_panel.visible = false
	faction_patrols._finish_game("defeat", "glen")
	var defeat_ok: bool = faction_patrols.winner_id == "glen" and faction_patrols.victory_panel.visible and faction_patrols.victory_label.text.contains("패배")
	var passed: bool = flag_ok and owner_ok and distance_guard_ok and deposit_ok and counter_ok and joined_flag_ok and joined_owner_ok and faction_row_ok and victory_ok and defeat_ok
	print("S1J_VILLAGE_VP_SMOKE_%s flag=%s owner=%s distance_guard=%s deposit=%s counter=%s joined=%s faction_vp=%s victory=%s defeat=%s" % ["PASS" if passed else "FAIL", flag_ok, owner_ok, distance_guard_ok, deposit_ok, counter_ok, joined_owner_ok, faction_row_ok, victory_ok, defeat_ok])
	get_tree().quit(0 if passed else 1)

func _rotate_camera(amount: float) -> void:
	rotate_from = yaw
	rotate_to = yaw + amount
	rotate_elapsed = 0.0

func _run_input_smoke() -> void:
	_move_player(Vector2.RIGHT, 0.25)
	var movement_ok := absf(player.velocity.x) > 0.1 or absf(player.velocity.z) > 0.1
	var key_e := InputEventKey.new()
	key_e.pressed = true
	key_e.keycode = KEY_E
	_input(key_e)
	var e_rotation_ok := is_equal_approx(rotate_to, PI / 2.0) and rotate_elapsed == 0.0
	yaw = PI / 2.0
	var key_q := InputEventKey.new()
	key_q.pressed = true
	key_q.keycode = KEY_Q
	_input(key_q)
	var q_rotation_ok := is_equal_approx(rotate_to, 0.0) and rotate_elapsed == 0.0
	var tree := tree_nodes[0]
	var zoom_levels_ok: bool = zooms.size() == 3 and camera.size == zooms[zoom_index]
	var previous_rotation := yaw
	_rotate_camera(PI / 2.0)
	_process(0.15)
	var smooth_rotation_ok := yaw > previous_rotation and yaw < previous_rotation + PI / 2.0
	yaw = rotate_to
	pivot.rotation.y = yaw
	var pick_point := camera.unproject_position(tree.global_position + Vector3(0.0, 2.4, 0.0))
	_select_tree_at_mouse(pick_point)
	var rotated_click_ok := selected_tree == tree
	player.position = tree.position + Vector3(0.0, 0.0, 1.0)
	_interact()
	var harvest_ok := wood == 3 and not tree_nodes.has(tree)
	var passed: bool = movement_ok and e_rotation_ok and q_rotation_ok and harvest_ok and zoom_levels_ok and smooth_rotation_ok and rotated_click_ok
	print("INPUT_SMOKE_%s movement=%s rotate_qe=%s smooth_0.3s=%s zoom_levels=%d rotated_click=%s" % ["PASS" if passed else "FAIL",movement_ok,q_rotation_ok and e_rotation_ok,smooth_rotation_ok,zooms.size(),rotated_click_ok])
	get_tree().quit()

func _capture_run(path: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(path)
	print("RUN_CAPTURE path=%s error=%d size=%dx%d" % [path,error,image.get_width(),image.get_height()])
	if error == OK:
		get_tree().quit()

func _select_tree_at_mouse(mouse_pos: Vector2) -> void:
	var origin := camera.project_ray_origin(mouse_pos)
	var direction := camera.project_ray_normal(mouse_pos)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 100.0)
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	selected_tree = null
	if not hit.is_empty():
		var collider := hit.collider as Node
		while collider != null and not tree_nodes.has(collider): collider = collider.get_parent()
		if collider is Node3D and tree_nodes.has(collider): selected_tree = collider as Node3D
	print("TREE_SELECT name=%s" % (selected_tree.name if selected_tree != null else "none"))

func _interact() -> void:
	if diplomacy_panel != null and diplomacy_panel.visible: return
	if prisoner_active: return
	var wanderer := _nearest_wanderer()
	if not wanderer.is_empty():
		_open_recruit(str(wanderer.get("id", "")))
		return
	var faction_id := _nearest_faction_in_range()
	if not faction_id.is_empty():
		_open_diplomacy(faction_id)
		return
	var target := selected_tree if selected_tree != null and tree_nodes.has(selected_tree) else _nearest_tree_in_range()
	if target == null:
		print("HARVEST_BLOCKED reason=out_of_range_or_no_target")
		return
	var distance := Vector2(player.global_position.x,player.global_position.z).distance_to(Vector2(target.global_position.x,target.global_position.z))
	if distance > HARVEST_RANGE:
		print("HARVEST_BLOCKED reason=too_far distance=%.2f range=%.2f" % [distance,HARVEST_RANGE])
		return
	tree_nodes.erase(target)
	target.queue_free()
	if selected_tree == target: selected_tree = null
	wood += 3
	print("HARVEST_OK wood=%d distance=%.2f" % [wood,distance])

func _nearest_faction_in_range() -> String:
	if faction_patrols == null or player == null: return ""
	var nearest_id := ""
	var best := 3.0
	for faction_id in faction_patrols.groups:
		if str(faction_id) == "ure": continue
		var group: Dictionary = faction_patrols.groups[faction_id]
		var distance := Vector2(player.global_position.x, player.global_position.z).distance_to(Vector2(group.root.global_position.x, group.root.global_position.z))
		if distance < best:
			best = distance
			nearest_id = str(faction_id)
	return nearest_id

func _build_diplomacy_ui(layer: CanvasLayer) -> void:
	diplomacy_panel = PanelContainer.new()
	diplomacy_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	diplomacy_panel.position = Vector2(-190, -150)
	diplomacy_panel.custom_minimum_size = Vector2(380, 300)
	diplomacy_panel.visible = false
	diplomacy_panel.z_index = 20
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	diplomacy_panel.add_child(stack)
	var title := Label.new()
	title.name = "DiplomacyTitle"
	title.text = "외교 선택"
	title.custom_minimum_size = Vector2(340, 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	diplomacy_title = title
	stack.add_child(title)
	diplomacy_status = Label.new()
	diplomacy_status.custom_minimum_size = Vector2(340, 28)
	diplomacy_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(diplomacy_status)
	for entry in [["trade", "거래 · 목재 3 → 평판 +15"], ["truce", "휴전 요청 · 적대 무리 반응 정지"], ["alliance", "동맹 제안 · 평판 40 필요"], ["provoke", "도발 · 평판 −40"]]:
		var button := Button.new()
		button.text = entry[1]
		button.custom_minimum_size = Vector2(340, 38)
		var action := str(entry[0])
		button.pressed.connect(func(): _apply_diplomacy_action(action))
		diplomacy_buttons[action] = button
		stack.add_child(button)
	var close_button := Button.new()
	close_button.text = "닫기 (Esc)"
	close_button.pressed.connect(_close_diplomacy)
	stack.add_child(close_button)
	layer.add_child(diplomacy_panel)

func _hud_layer() -> CanvasLayer:
	for child in get_children():
		if child is CanvasLayer and child.name == "CanvasLayer": return child
	return null

func _load_wanderers() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(WANDERER_DATA))
	if parsed is Dictionary:
		for entry in parsed.get("wanderers", []): wanderer_definitions.append(entry.duplicate(true))
	var prisoner_data = JSON.parse_string(FileAccess.get_file_as_string(PRISONER_DATA))
	if prisoner_data is Dictionary: prisoner_rules = prisoner_data

func _spawn_wanderers() -> void:
	for definition in wanderer_definitions:
		var id := str(definition.get("id", ""))
		var point: Array = definition.get("position", [0.0, 0.05, 0.0])
		var actor := CharacterBody3D.new()
		actor.name = "Wanderer_" + id
		actor.position = Vector3(float(point[0]), float(point[1]), float(point[2]))
		actor.add_to_group("storm_wanderers")
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.32
		capsule.height = 1.6
		var collider := CollisionShape3D.new()
		collider.shape = capsule
		collider.position.y = 0.8
		actor.add_child(collider)
		var mesh := MeshInstance3D.new()
		var body := CapsuleMesh.new()
		body.radius = 0.34
		body.height = 1.55
		mesh.mesh = body
		mesh.position.y = 0.78
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(str(definition.get("color", "#71815c")))
		mesh.material_override = material
		actor.add_child(mesh)
		var tag := Label3D.new()
		tag.text = str(definition.get("name", "떠돌이")) + "  ·  F 대화"
		tag.position.y = 2.1
		tag.font_size = 30
		tag.outline_size = 6
		actor.add_child(tag)
		add_child(actor)
		wanderers.append({"id": id, "definition": definition, "actor": actor})
	print("S1N_WANDERERS_READY count=%d data_driven=true" % wanderers.size())

func _build_survival_ui(layer: CanvasLayer) -> void:
	if layer == null: return
	companion_hud = PanelContainer.new()
	companion_hud.position = Vector2(12, 545)
	companion_hud.custom_minimum_size = Vector2(330, 38)
	companion_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var companion_label := Label.new()
	companion_label.add_theme_font_size_override("font_size", 12)
	companion_label.add_theme_color_override("font_color", Color("#f4e7cd"))
	companion_hud_label = companion_label
	companion_hud.add_child(companion_label)
	layer.add_child(companion_hud)
	recruit_panel = _make_choice_panel(layer, Vector2(400, 205), Vector2(-200, -102), "떠돌이와 대화")
	recruit_status = recruit_panel.get_node("Stack/Message")
	recruit_hire_button = _add_choice_button(recruit_panel, "고용", func(): _hire_wanderer(recruit_target_id))
	_add_choice_button(recruit_panel, "돌아가기 (Esc)", func(): recruit_panel.visible = false)
	prisoner_panel = _make_choice_panel(layer, Vector2(440, 240), Vector2(-220, -120), "포로")
	prisoner_status = prisoner_panel.get_node("Stack/Message")
	prisoner_buttons["escape"] = _add_choice_button(prisoner_panel, "탈출 시도", func(): resolve_prisoner_choice("escape"))
	prisoner_buttons["ransom"] = _add_choice_button(prisoner_panel, "몸값을 내고 석방", func(): resolve_prisoner_choice("ransom"))
	prisoner_buttons["release"] = _add_choice_button(prisoner_panel, "평판으로 석방 요청", func(): resolve_prisoner_choice("release"))

func _make_choice_panel(layer: CanvasLayer, size: Vector2, offset: Vector2, title_text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = offset
	panel.custom_minimum_size = size
	panel.visible = false
	panel.z_index = 30
	var stack := VBoxContainer.new()
	stack.name = "Stack"
	stack.add_theme_constant_override("separation", 7)
	panel.add_child(stack)
	var title := Label.new()
	title.name = "Title"
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	stack.add_child(title)
	var message := Label.new()
	message.name = "Message"
	message.custom_minimum_size.y = 44
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(message)
	layer.add_child(panel)
	return panel

func _add_choice_button(panel: PanelContainer, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 34
	button.pressed.connect(callback)
	panel.get_node("Stack").add_child(button)
	return button

func _nearest_wanderer() -> Dictionary:
	var result: Dictionary = {}
	var best := 2.8
	for entry in wanderers:
		var actor: Node3D = entry.actor
		if not is_instance_valid(actor): continue
		var distance := player.global_position.distance_to(actor.global_position)
		if distance < best: best = distance; result = entry
	return result

func _open_recruit(id: String) -> void:
	for entry in wanderers:
		if str(entry.id) != id: continue
		var definition: Dictionary = entry.definition
		recruit_target_id = id
		recruit_panel.get_node("Stack/Title").text = str(definition.name) + " · " + str(definition.title)
		recruit_status.text = "%s 성향 · %s 숙련 %d · 고용비 목재 %d\n동료는 따라오며 전투·부위 부상·숙련 규칙을 같이 적용받습니다." % [definition.get("temperament", "알 수 없음"), str(definition.get("weapon_id", "무기")), int(definition.get("weapon_skill", 1)), int(definition.get("cost", 0))]
		recruit_hire_button.disabled = wood < int(definition.get("cost", 0)) or companions.size() >= 6
		recruit_panel.visible = true
		return

func _hire_wanderer(id: String, free := false) -> bool:
	if companions.size() >= 6: return false
	for i in range(wanderers.size()):
		if str(wanderers[i].id) != id: continue
		var entry: Dictionary = wanderers[i]
		var definition: Dictionary = entry.definition
		var cost := int(definition.get("cost", 0))
		if not free and wood < cost: return false
		if not free: wood -= cost
		var actor: CharacterBody3D = entry.actor
		wanderers.remove_at(i)
		actor.remove_from_group("storm_wanderers")
		actor.queue_free()
		var member := CompanionScript.new() as CharacterBody3D
		member.name = str(definition.get("name", "동료"))
		member.position = player.position + Vector3(1.2 * (companions.size() + 1), 0.05, 1.0)
		member.add_to_group("storm_companions")
		add_child(member)
		member.setup(definition, player, faction_relations, training_dummy, companions.size())
		for enemy in glen_encounter.enemies:
			if is_instance_valid(enemy): member.combat.add_target(enemy)
		companions.append(member)
		recruit_panel.visible = false
		print("S1N_COMPANION_HIRED id=%s name=%s cost=%d count=%d free=%s" % [id, member.name, 0 if free else cost, companions.size(), free])
		_update_companion_hud()
		return true
	return false

func _update_companion_hud() -> void:
	if companion_hud_label == null: return
	companion_hud.visible = not companions.is_empty()
	var lines: Array[String] = ["동료 %d/6" % companions.size()]
	for member in companions: lines.append(member.hud_text())
	companion_hud_label.text = "\n".join(lines)
	companion_hud.custom_minimum_size.y = 28 + companions.size() * 21
	for member in companions:
		if not is_instance_valid(member): continue
		member.combat.extra_targets.clear()
		for enemy in glen_encounter.enemies:
			if is_instance_valid(enemy): member.combat.add_target(enemy)

func _capture_player(faction_id: String) -> void:
	if prisoner_active or glen_encounter.live_enemy_count() <= 0: return
	if faction_id.is_empty() or not faction_patrols.groups.has(faction_id): faction_id = "glen"
	prisoner_faction_id = faction_id
	prisoner_active = true
	condition.knocked_down_state = false
	condition.recovery_left = 0.0
	condition.captive_indicator = true
	var group: Dictionary = faction_patrols.groups[faction_id]
	var camp: Vector3 = group.root.global_position
	if group.get("home") is Vector2:
		var home: Vector2 = group.home
		camp = Vector3(home.x, 0.05, home.y)
	player.global_position = camp
	var ransom := _ransom_cost(faction_id)
	var score := int(faction_relations.reputation.get(faction_id, 0))
	prisoner_panel.get_node("Stack/Title").text = str(faction_relations._get_faction(faction_id).get("name", faction_id)) + "의 거점 · 포로"
	prisoner_status.text = "쓰러진 뒤 적 무리에게 붙잡혔습니다. 평판 %d · 몸값 목재 %d\n탈출 확률은 부상 부위 수에 따라 낮아집니다." % [score, ransom]
	prisoner_buttons.escape.disabled = false
	prisoner_buttons.ransom.disabled = wood < ransom
	prisoner_buttons.release.disabled = score < int(prisoner_rules.get("reputation_release_min", 30))
	prisoner_panel.visible = true
	print("S1N_CAPTURE faction=%s camp=%.1f,%.1f wood=%d reputation=%d" % [faction_id, player.position.x, player.position.z, wood, score])

func _ransom_cost(faction_id: String) -> int:
	return int(prisoner_rules.get("ransom_wood_by_faction", {}).get(faction_id, 4))

func resolve_prisoner_choice(choice: String, forced_roll := -1.0) -> Dictionary:
	if not prisoner_active: return {"ok": false, "reason": "not_captive"}
	var faction_id := prisoner_faction_id
	var reputation := int(faction_relations.reputation.get(faction_id, 0))
	var cost := _ransom_cost(faction_id)
	var escaped := false
	var escape_chance := 0.0
	var escape_roll := 0.0
	var injury_count := 0
	match choice:
		"escape":
			for part in condition.body_parts:
				var body: Dictionary = condition.body_parts[part]
				if int(body.health) < int(body.max_health): injury_count += 1
			escape_chance = clampf(float(prisoner_rules.get("escape_base_chance", 0.42)) - injury_count * float(prisoner_rules.get("escape_injury_penalty_per_part", 0.055)), float(prisoner_rules.get("escape_min_chance", 0.12)), float(prisoner_rules.get("escape_max_chance", 0.78)))
			escape_roll = forced_roll if forced_roll >= 0.0 else (prisoner_escape_roll_override if prisoner_escape_roll_override >= 0.0 else randf())
			prisoner_escape_roll_override = -1.0
			if escape_roll >= escape_chance:
				prisoner_status.text = "탈출 실패 · 확률 %.0f%% · 부상 %d곳" % [escape_chance * 100.0, injury_count]
				print("S1N_PRISONER_ESCAPE result=FAIL chance=%.3f roll=%.3f injuries=%d" % [escape_chance, escape_roll, injury_count])
				return {"ok": false, "chance": escape_chance, "roll": escape_roll, "injuries": injury_count}
			escaped = true
		"ransom":
			if wood < cost: return {"ok": false, "reason": "need_wood", "cost": cost}
			wood -= cost
		"release":
			var min_rep := int(prisoner_rules.get("reputation_release_min", 30))
			if reputation < min_rep: return {"ok": false, "reason": "reputation_too_low", "required": min_rep}
			faction_relations.change_reputation(faction_id, -int(prisoner_rules.get("release_reputation_cost", 10)), "prisoner_release")
		_:
			return {"ok": false, "reason": "unknown_choice"}
	_end_prisoner_state(choice)
	print("S1N_PRISONER_CHOICE choice=%s faction=%s released=true wood=%d reputation=%d" % [choice, faction_id, wood, int(faction_relations.reputation.get(faction_id, 0))])
	return {"ok": true, "choice": choice, "escaped": escaped, "chance": escape_chance, "roll": escape_roll, "injuries": injury_count}

func _end_prisoner_state(choice: String) -> void:
	var group: Dictionary = faction_patrols.groups.get(prisoner_faction_id, {})
	var exit_position := player.global_position + Vector3(5.0, 0.05, 5.0)
	if not group.is_empty():
		var camp: Vector3 = group.root.global_position
		if group.get("home") is Vector2:
			var home: Vector2 = group.home
			camp = Vector3(home.x, 0.05, home.y)
		var offset: Array = prisoner_rules.get("camp_exit_offset", [5.0,0.05,5.0])
		exit_position = camp + Vector3(float(offset[0]), float(offset[1]), float(offset[2]))
	player.global_position = exit_position
	condition.captive_indicator = false
	condition.knocked_down_state = false
	condition.recovery_left = 0.0
	prisoner_active = false
	prisoner_panel.visible = false
	print("S1N_PRISONER_RELEASED choice=%s x=%.1f z=%.1f" % [choice, exit_position.x, exit_position.z])

func _open_diplomacy(faction_id: String) -> void:
	if not faction_patrols.groups.has(faction_id): return
	diplomacy_target_id = faction_id
	diplomacy_panel.visible = true
	_refresh_diplomacy_ui()
	print("DIPLOMACY_OPEN faction=%s" % faction_id)

func _refresh_diplomacy_ui() -> void:
	if diplomacy_status == null or diplomacy_target_id.is_empty(): return
	var faction: Dictionary = faction_relations._get_faction(diplomacy_target_id)
	var score := int(faction_relations.reputation.get(diplomacy_target_id, 0))
	var state := "적대" if score <= -31 else ("동맹" if faction_patrols.is_player_allied(diplomacy_target_id) else ("우호" if score >= 30 else "중립"))
	if faction_patrols.has_active_truce(diplomacy_target_id): state = "휴전"
	diplomacy_title.text = "%s와 외교" % faction.get("name", diplomacy_target_id)
	diplomacy_status.text = "평판 %d  ·  관계 %s  ·  목재 %d" % [score, state, wood]
	diplomacy_buttons["trade"].disabled = diplomacy_target_id == "ure" or wood < 3
	diplomacy_buttons["truce"].disabled = diplomacy_target_id == "ure" or faction_patrols.has_active_truce(diplomacy_target_id)
	diplomacy_buttons["alliance"].disabled = diplomacy_target_id == "ure" or faction_patrols.is_player_allied(diplomacy_target_id) or score < 40
	diplomacy_buttons["provoke"].disabled = diplomacy_target_id == "ure"

func _apply_diplomacy_action(action: String) -> void:
	if diplomacy_target_id.is_empty(): return
	var result: Dictionary = faction_patrols.resolve_player_diplomacy(diplomacy_target_id, action, wood)
	if not bool(result.get("ok", false)):
		print("DIPLOMACY_ACTION action=%s faction=%s result=REJECT reason=%s" % [action, diplomacy_target_id, result.get("reason", "invalid")])
		_refresh_diplomacy_ui()
		var reason := str(result.get("reason", "invalid"))
		diplomacy_status.text += "\n요청 거절 · " + ("목재 3 필요" if reason == "need_3_wood" else "평판 10 필요" if reason == "truce_acceptance_threshold_10" else "평판 40 필요" if reason == "alliance_requires_40" else "이미 휴전 중" if reason == "truce_already_active" else reason)
		return
	wood = int(result.get("wood", wood))
	print("DIPLOMACY_ACTION action=%s faction=%s result=PASS reputation=%d relation=%s reaction=%s" % [action, diplomacy_target_id, int(faction_relations.reputation.get(diplomacy_target_id, 0)), result.get("status", "neutral"), result.get("reaction", "idle")])
	_refresh_diplomacy_ui()
	var outcome := "거래 성사" if action == "trade" else "휴전 체결" if action == "truce" else "동맹 체결" if action == "alliance" else "도발 완료"
	diplomacy_status.text += "\n%s · 무리 반응: %s" % [outcome, result.get("reaction", "idle")]

func _close_diplomacy() -> void:
	if diplomacy_panel != null: diplomacy_panel.visible = false

func _nearest_tree_in_range() -> Node3D:
	if player == null: return null
	var nearest: Node3D
	var best := HARVEST_RANGE
	for tree in tree_nodes:
		if not is_instance_valid(tree): continue
		var d := Vector2(player.global_position.x,player.global_position.z).distance_to(Vector2(tree.global_position.x,tree.global_position.z))
		if d <= best:
			best = d
			nearest = tree
	return nearest

func _make_tree(p: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position=p
	root.name="HarvestTree"
	root.add_to_group("storm_trees")
	add_child(root)
	_box_parent(root,"Trunk",Vector3(0,1.1,0),Vector3(0.5,2.2,0.5),Color("68442d"))
	var crown := _box_parent(root,"Crown",Vector3(0,2.8,0),Vector3(2.1,2.4,2.0),Color("537c48"))
	crown.rotation_degrees.y=20
	root.set_meta("crown",crown)
	var body := StaticBody3D.new()
	body.name = "TreeHitBody"
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.05
	shape.shape = sphere
	shape.position.y = 2.5
	body.add_child(shape)
	root.add_child(body)
	return root

func _add_character_mesh(parent: Node3D,p:Vector3,c:Color) -> void:
	var root := Node3D.new()
	root.position=p
	parent.add_child(root)
	_box_parent(root,"Body",Vector3(0,0.85,0),Vector3(0.7,1.3,0.55),c)
	var head := SphereMesh.new()
	head.radius=0.34
	head.height=0.68
	var mi:=MeshInstance3D.new()
	mi.mesh=head
	mi.position.y=1.75
	mi.material_override=_mat(Color("e3b993"))
	root.add_child(mi)
	_add_outline(mi)

func _fence_piece(p: Vector3, rot: float) -> void:
	var piece := Node3D.new()
	piece.position=p
	piece.rotation_degrees.y=rot
	fence_root.add_child(piece)
	_box_parent(piece,"Rail",Vector3.ZERO,Vector3(1.35,0.85,0.16),Color("997044"))
	_box_parent(piece,"PostA",Vector3(-0.62,0,0),Vector3(0.16,1.1,0.32),Color("68482e"))
	_box_parent(piece,"PostB",Vector3(0.62,0,0),Vector3(0.16,1.1,0.32),Color("68482e"))
	fence_count += 1

func _place_fence() -> void:
	if wood < 2: return
	wood -= 2
	_fence_piece(Vector3(4.0 + float(fence_count%3)*1.5,0.55,5.2),0.0)

func _rotate_fence() -> void:
	if fence_root.get_child_count()>0: fence_root.get_child(fence_root.get_child_count()-1).rotate_y(PI/2)

func _toggle_inside() -> void:
	inside = not inside

func _toggle_day_night() -> void:
	is_night = not is_night
	_apply_day_night_palette()
	print("DAY_NIGHT mode=%s sky_top=%s ambient=%s" % ["night" if is_night else "day",sky_material.sky_top_color.to_html(),world_environment.ambient_light_color.to_html()])

func _apply_day_night_palette() -> void:
	if is_night:
		sky_material.sky_top_color = Color("111d3b")
		sky_material.sky_horizon_color = Color("485877")
		sky_material.ground_bottom_color = Color("101622")
		sky_material.ground_horizon_color = Color("343d54")
		sky_material.energy_multiplier = 0.6
		world_environment.ambient_light_color = Color("536b9d")
		world_environment.ambient_light_energy = 0.28
		if sun != null:
			sun.light_color = Color("8ba9ff")
			sun.light_energy = 0.24
	else:
		sky_material.sky_top_color = Color("5c9bd6")
		sky_material.sky_horizon_color = Color("f2c889")
		sky_material.ground_bottom_color = Color("41523a")
		sky_material.ground_horizon_color = Color("a9b27c")
		sky_material.energy_multiplier = 1.0
		world_environment.ambient_light_color = Color("d4c7aa")
		world_environment.ambient_light_energy = 0.65
		if sun != null:
			sun.light_color = Color("ffe0a1")
			sun.light_energy = 1.25

func _set_shadow_quality(low: bool) -> void:
	shadow_resolution = 1024 if low else 2048
	sun.directional_shadow_max_distance = 24.0 if low else 38.0
	RenderingServer.directional_shadow_atlas_set_size(shadow_resolution, true)
	ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/size", shadow_resolution)
	print("SHADOW_QUALITY mode=%s map_px=%d distance=%.1f" % ["low" if low else "normal",shadow_resolution,sun.directional_shadow_max_distance])

func _update_camera() -> void:
	pivot.rotation.y=yaw

func _update_fade() -> void:
	var fade := inside
	house_roof.visible = not fade
	front_wall.visible = not fade
	for tree in tree_nodes:
		if is_instance_valid(tree):
			var dist := camera.global_position.distance_to(tree.global_position)
			var crown: MeshInstance3D = tree.get_meta("crown")
			crown.transparency = 0.5 if dist < 8.0 else 0.0

func _bench_step(delta: float) -> void:
	bench_elapsed += delta
	var segment := bench_elapsed / DIRECTION_SECONDS
	var next_direction: int = mini(3,int(segment))
	if next_direction != bench_direction and bench_elapsed < bench_duration:
		_finish_direction()
		bench_direction=next_direction
		yaw=bench_direction*PI/2
		pivot.rotation.y=yaw
		await get_tree().process_frame
		await get_tree().process_frame
		_capture_angle(bench_direction)
	if fposmod(bench_elapsed, DIRECTION_SECONDS) >= DIRECTION_WARMUP_SECONDS:
		samples.append(max(delta,0.0001))
	if bench_elapsed >= bench_duration: _finish_bench()

func _capture_angle(angle: int) -> void:
	var image := get_viewport().get_texture().get_image()
	var prefix := "s1p" if s1n_bench_enabled else ("s1j" if s1j_bench_enabled else ("s1i" if s1i_bench_enabled else ("s1h" if s1h_bench_enabled else "s1g")))
	var path := "res://screenshots/%s_angle_%03d.png" % [prefix, angle*90]
	var err := image.save_png(path)
	print("CAPTURE angle=%d path=%s error=%d" % [angle*90,path,err])

func _finish_direction() -> void:
	if samples.is_empty(): return
	var fps_values: Array[float]=[]
	for frame_seconds in samples: fps_values.append(1.0/frame_seconds)
	fps_values.sort()
	var idx := clampi(int(floor(float(fps_values.size())*0.01)),0,fps_values.size()-1)
	var low: float = fps_values[idx]
	var total: float = 0.0
	for fps in fps_values: total += fps
	var mean: float = total / float(fps_values.size())
	direction_results.append({"direction_deg":bench_direction*90,"frames":fps_values.size(),"mean_fps":mean,"one_percent_low_fps":low})
	print("BENCH_DIRECTION deg=%d samples=%d mean_fps=%.2f one_percent_low_fps=%.2f" % [bench_direction*90,fps_values.size(),mean,low])
	samples.clear()

func _finish_bench() -> void:
	_finish_direction()
	var means: Array[float]=[]
	var lows: Array[float]=[]
	for d in direction_results: means.append(d.mean_fps); lows.append(d.one_percent_low_fps)
	var worst_mean: float = means.min() if not means.is_empty() else 0.0
	var worst_low: float = lows.min() if not lows.is_empty() else 0.0
	var prefix := "s1p" if s1n_bench_enabled else ("s1i" if s1i_bench_enabled else ("s1h" if s1h_bench_enabled else "s1g"))
	var screenshot_list := "res://screenshots/%s_angle_000.png,%s_angle_090.png,%s_angle_180.png,%s_angle_270.png" % [prefix, prefix, prefix, prefix]
	var result := {"engine":"Godot 4.7.2","resolution":"1280x720","graphics_adapter":RenderingServer.get_video_adapter_name(),"bench_seconds":bench_duration,"direction_seconds":DIRECTION_SECONDS,"directions":direction_results,"worst_mean_fps":worst_mean,"worst_1_percent_low_fps":worst_low,"pass":worst_mean>=30.0 and worst_low>=25.0,"shadow_map_px":shadow_resolution,"toon_outline":true,"active_companions":companions.size(),"screenshots":screenshot_list}
	var file := FileAccess.open(bench_out,FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(result,"\t")); file.close()
	print("BENCH_RESULT "+JSON.stringify(result))
	get_tree().quit()

func _add_box_collider(p: Vector3,s: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = p
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = s
	collision.shape = box
	body.add_child(collision)
	add_child(body)

func _box(n:String,p:Vector3,s:Vector3,c:Color) -> MeshInstance3D:
	return _box_parent(self,n,p,s,c)

func _box_parent(parent:Node3D,n:String,p:Vector3,s:Vector3,c:Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size=s
	var mi := MeshInstance3D.new()
	mi.name=n
	mi.mesh=mesh
	mi.position=p
	mi.material_override=_mat(c)
	parent.add_child(mi)
	_add_outline(mi)
	return mi

func _add_outline(target: MeshInstance3D) -> void:
	var outline := MeshInstance3D.new()
	outline.name = "InkOutline"
	outline.mesh = target.mesh
	outline.material_override = ShaderMaterial.new()
	(outline.material_override as ShaderMaterial).shader = outline_shader
	target.add_child(outline)

func _mat(c:Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = toon_shader
	m.set_shader_parameter("base_color", c)
	return m

