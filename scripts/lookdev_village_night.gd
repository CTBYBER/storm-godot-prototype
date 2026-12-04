@tool
extends "res://scripts/main.gd"

var capture_target := ""
var capture_size := Vector2i(1280, 720)
var fps_elapsed := 0.0
var fps_frames := 0
var fps_running := false

func _set_owners(node: Node, root: Node) -> void:
	for c in node.get_children():
		c.owner = root
		_set_owners(c, root)

func _build_snow_trees() -> void:
	var pts := [Vector3(-2.6, 0, -4.5), Vector3(2.6, 0, -2.5), Vector3(-2.8, 0, 2.5), Vector3(2.8, 0, 4.5)]
	for i in range(pts.size()):
		var t := Node3D.new()
		t.name = "Tree%02d" % (i + 1)
		t.position = pts[i]
		add_child(t)
		_add_cylinder(t, "Trunk", Vector3(0, 0.9, 0), 0.22, 1.8, _look_mat("563f2e", 0.88))
		_add_sphere(t, "Leaves", Vector3(0, 2.3, 0), 1.15, _look_mat("2d4c3b", 0.85))
		_add_sphere(t, "SnowCap", Vector3(0, 2.85, 0), 0.85, _look_mat("dce6f2", 0.72))

func _ready() -> void:
	if Engine.is_editor_hint():
		if get_child_count() == 0:
			_build_environment()
			_build_alley()
			_build_snow_trees()
			_build_lookdev_camera()
			_set_owners(self, self)
		return
	print("LOOK2_READY args=", OS.get_cmdline_user_args())
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): capture_target = arg.trim_prefix("--capture=")
		if arg.begins_with("--size="):
			var bits := arg.trim_prefix("--size=").split("x")
			if bits.size() == 2: capture_size = Vector2i(int(bits[0]), int(bits[1]))
		if arg == "--fps": fps_running = true
	DisplayServer.window_set_size(capture_size)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_build_environment()
	_build_alley()
	_build_player()
	_build_lookdev_camera()
	_build_skillbar()
	_build_slash()
	if not capture_target.is_empty():
		await get_tree().create_timer(1.2).timeout
		_capture_view()
	if fps_running:
		await get_tree().create_timer(1.0).timeout
		fps_elapsed = 0.0
		fps_frames = 0

func _process(delta: float) -> void:
	if Engine.is_editor_hint(): return
	if not fps_running: return
	fps_elapsed += delta
	fps_frames += 1
	if fps_elapsed >= 10.0:
		var average := float(fps_frames) / fps_elapsed
		var report := "LOOK2_FPS seconds=%.2f frames=%d average=%.2f renderer=Forward+ size=%dx%d" % [fps_elapsed, fps_frames, average, capture_size.x, capture_size.y]
		print(report)
		var file := FileAccess.open("res://benchmarks/look2_fps.txt", FileAccess.WRITE)
		if file: file.store_line(report)
		get_tree().quit()

func _physics_process(_delta: float) -> void:
	# The inherited survival prototype expects systems created by its own _ready().
	# This isolated lookdev scene intentionally has no survival simulation.
	pass

func _build_environment() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("101827")
	sky_mat.sky_horizon_color = Color("39465b")
	sky_mat.ground_bottom_color = Color("10151f")
	sky_mat.ground_horizon_color = Color("252e3d")
	sky_mat.energy_multiplier = 0.42
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("536987")
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color("65748a")
	env.fog_density = 0.014
	env.fog_sky_affect = 0.22
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.011
	env.volumetric_fog_albedo = Color("78879c")
	env.volumetric_fog_length = 48.0
	world.environment = env
	add_child(world)
	var moon := DirectionalLight3D.new()
	moon.name = "Moonlight"
	moon.rotation_degrees = Vector3(-51, -34, 0)
	moon.light_color = Color("9cb8ff")
	moon.light_energy = 0.68
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.directional_shadow_max_distance = 48.0
	add_child(moon)

func _build_alley() -> void:
	_add_box(self, "NightGround", Vector3(0, -0.32, 0), Vector3(23, 0.55, 29), _look_mat("24303d", 0.94))
	_add_box(self, "AlleyFoundation", Vector3(0, -0.02, 0), Vector3(5.9, 0.18, 29), _look_mat("3b4653", 0.9))
	var stones := ["596777", "657181", "4e5b6a", "707b86", "455361"]
	for row in range(21):
		for col in range(4):
			var x := -2.08 + float(col) * 1.38 + (0.22 if row % 2 == 0 else 0.0)
			var stone := _add_box(self, "SetStone_%02d_%d" % [row, col], Vector3(x, 0.12, -13.0 + float(row) * 1.28), Vector3(1.25, 0.18, 1.08), _look_mat(stones[(row * 3 + col * 2) % stones.size()], 0.86))
			stone.rotation.y = randf_range(-0.045, 0.045)
	var house_positions := [Vector3(-5.35, 0, -5.0), Vector3(5.35, 0, -1.3), Vector3(-5.35, 0, 4.0), Vector3(5.35, 0, 8.5)]
	for i in range(house_positions.size()): _build_house(i, house_positions[i], i % 2 == 0)
	for i in range(7): _build_torch(Vector3(-3.35 if i % 2 == 0 else 3.35, 0, -10.0 + float(i) * 3.5), i)
	_build_cart(Vector3(-2.7, 0, 1.2))
	_build_barrels(Vector3(2.8, 0, -5.6))
	_build_fence(Vector3(3.65, 0, 6.2))
	_build_well(Vector3(-2.4, 0, -8.1))

func _build_house(index: int, at: Vector3, left_side: bool) -> void:
	var root := Node3D.new()
	root.name = "Hanok_%02d" % (index + 1)
	root.position = at
	add_child(root)
	var wood := _look_mat(["514338", "60483a", "493b35", "68503d"][index], 0.84)
	var plaster := _look_mat(["8c8172", "706f6d", "948574", "797d7c"][index], 0.93)
	var roof := _look_mat(["30343b", "3e3a37", "313a43", "49433b"][index], 0.89)
	_add_box(root, "RaisedStoneBase", Vector3(0, 0.35, 0), Vector3(5.25, 0.7, 4.2), _look_mat("4c555e", 0.9))
	_add_box(root, "WarmPlasterWall", Vector3(0, 2.18, 0), Vector3(4.9, 3.05, 3.8), plaster)
	for x in [-2.52, 2.52]: _add_box(root, "TimberCorner", Vector3(x, 2.12, -0.06), Vector3(0.3, 3.4, 4.05), wood)
	for z in [-1.96, 1.96]: _add_box(root, "EaveBeam", Vector3(0, 3.72, z), Vector3(5.55, 0.25, 0.3), wood)
	var front := _add_box(root, "RoofPlaneFront", Vector3(0, 4.03, -1.14), Vector3(5.9, 0.27, 2.55), roof)
	front.rotation.x = -0.2
	var back := _add_box(root, "RoofPlaneBack", Vector3(0, 4.03, 1.14), Vector3(5.9, 0.27, 2.55), roof)
	back.rotation.x = 0.2
	for j in range(7): _add_box(root, "RoofRib", Vector3(-2.65 + j * 0.88, 4.2, 0), Vector3(0.09, 0.2, 4.45), _look_mat("625243", 0.86))
	for z in [-2.03, 2.03]:
		for x in [-2.65, 2.65]: _add_sphere(root, "RoofEndCap", Vector3(x, 4.07, z), 0.17, _look_mat("867456", 0.76))
	var front_z := -2.07 if left_side else 2.07
	var window_x := -1.15 if index % 2 == 0 else 1.15
	var wood_mat := wood
	_add_box(root, "PaperWindowGlow", Vector3(window_x, 2.15, front_z), Vector3(1.08, 1.12, 0.08), _look_mat("f6b969", 0.45, true))
	for dx in [-0.5, 0.5, 0.0]: _add_box(root, "WindowLatticeV", Vector3(window_x + dx, 2.15, front_z - 0.06), Vector3(0.065, 1.2, 0.1), wood_mat)
	_add_box(root, "WindowLatticeH", Vector3(window_x, 2.15, front_z - 0.07), Vector3(1.14, 0.07, 0.11), wood_mat)
	var lamp := OmniLight3D.new()
	lamp.name = "WindowLamp"
	lamp.position = Vector3(window_x, 2.1, front_z + (0.75 if left_side else -0.75))
	lamp.light_color = Color("f5b66a")
	lamp.light_energy = 0.52
	lamp.omni_range = 3.8
	root.add_child(lamp)
	var door_x := 1.55 if index % 2 == 0 else -1.55
	_add_box(root, "DarkTimberDoor", Vector3(door_x, 1.35, front_z), Vector3(1.05, 2.25, 0.15), _look_mat("302a29", 0.88))
	for x in [-2.1, 2.1]: _add_box(root, "FoundationStone", Vector3(x, 0.83, front_z + (0.18 if left_side else -0.18)), Vector3(0.5, 0.33, 0.4), _look_mat("737b80", 0.93))

func _build_torch(at: Vector3, index: int) -> void:
	var root := Node3D.new()
	root.name = "Torch_%02d" % (index + 1)
	root.position = at
	add_child(root)
	_add_box(root, "IronFoot", Vector3(0, 0.2, 0), Vector3(0.35, 0.38, 0.34), _look_mat("56504a", 0.5, false, true))
	_add_cylinder(root, "OakStake", Vector3(0, 1.05, 0), 0.11, 1.7, _look_mat("57402f", 0.87))
	_add_cylinder(root, "IronBrazier", Vector3(0, 1.92, 0), 0.29, 0.18, _look_mat("665448", 0.45, false, true))
	_add_sphere(root, "AmberFlame", Vector3(0, 2.2, 0), 0.22, _look_mat("ff9a52", 0.38, true))
	_add_sphere(root, "FlameCore", Vector3(0, 2.18, 0), 0.11, _look_mat("ffd58a", 0.35, true))
	var light := OmniLight3D.new()
	light.name = "TorchLight"
	light.position = Vector3(0, 2.15, 0)
	light.light_color = Color("ff9a52")
	light.light_energy = 1.2
	light.omni_range = 6.2
	light.shadow_enabled = index < 2
	root.add_child(light)

func _build_cart(at: Vector3) -> void:
	var cart := Node3D.new()
	cart.name = "Handcart"
	cart.position = at
	cart.rotation.y = -0.28
	add_child(cart)
	var timber := _look_mat("705337", 0.84)
	for x in [-0.75, 0.75]: _add_box(cart, "CartBed", Vector3(x * 0.35, 0.74, 0), Vector3(0.16, 0.16, 2.1), timber)
	for z in [-0.88, 0, 0.88]: _add_box(cart, "CartSlat", Vector3(0, 0.84, z), Vector3(1.4, 0.15, 0.18), timber)
	for x in [-0.6, 0.6]: _add_box(cart, "CartSide", Vector3(x, 1.13, 0), Vector3(0.13, 0.65, 1.95), _look_mat("624a35", 0.88))
	_add_cylinder(cart, "Axle", Vector3(0, 0.55, 0), 0.1, 1.7, _look_mat("39383a", 0.54, false, true), Vector3(0, 0, PI / 2))
	for side in [-1, 1]:
		var wheel := _add_torus(cart, "WoodWheel", Vector3(side * 0.93, 0.56, 0), 0.56, 0.085, _look_mat("49372c", 0.87))
		wheel.rotation.z = PI / 2
		for spoke in range(8):
			var theta := TAU * spoke / 8.0
			var beam := _add_box(cart, "WheelSpoke", Vector3(side * 0.94, 0.56 + cos(theta) * 0.27, sin(theta) * 0.27), Vector3(0.08, 0.56, 0.08), timber)
			beam.rotation.x = theta

func _build_barrels(at: Vector3) -> void:
	for i in range(3):
		var p := at + Vector3(float(i % 2) * 0.75, 0, float(i / 2) * 0.8)
		_add_cylinder(self, "BarrelBody", p + Vector3(0, 0.58, 0), 0.39, 1.15, _look_mat("694c35", 0.88))
		for y in [0.16, 0.98]: _add_torus(self, "BarrelHoop", p + Vector3(0, y, 0), 0.4, 0.045, _look_mat("77716a", 0.52, false, true))

func _build_fence(at: Vector3) -> void:
	var fence := Node3D.new()
	fence.name = "SplitRailFence"
	fence.position = at
	add_child(fence)
	for i in range(5): _add_box(fence, "FencePost", Vector3(-1.8 + i * 0.9, 0.8, 0), Vector3(0.18, 1.6, 0.18), _look_mat("564332", 0.87))
	for y in [0.55, 1.15]: _add_box(fence, "FenceRail", Vector3(0, y, 0), Vector3(4.1, 0.15, 0.15), _look_mat("77573c", 0.86))

func _build_well(at: Vector3) -> void:
	var well := Node3D.new()
	well.name = "StoneWell"
	well.position = at
	add_child(well)
	_add_cylinder(well, "WellRim", Vector3(0, 0.52, 0), 0.78, 0.92, _look_mat("59636a", 0.88))
	_add_cylinder(well, "DarkWater", Vector3(0, 1.01, 0), 0.56, 0.06, _look_mat("182634", 0.24, false, true))
	for x in [-0.72, 0.72]: _add_box(well, "WellSupport", Vector3(x, 1.65, 0), Vector3(0.13, 1.4, 0.13), _look_mat("4c3b2f", 0.86))
	_add_box(well, "WellCrossbar", Vector3(0, 2.3, 0), Vector3(1.7, 0.15, 0.18), _look_mat("4c3b2f", 0.86))

func _build_player() -> void:
	# Reuse the existing S1S actor and collider, then replace only its placeholder look.
	super._build_player()
	player.position = Vector3(0.45, 0.08, 1.9)
	var existing_look := player.get_child(1) as Node3D
	existing_look.visible = false
	var cloth := _look_mat("315d83", 0.84)
	var dark_cloth := _look_mat("253e58", 0.9)
	var skin := _look_mat("d2ad8c", 0.8)
	var torso := MeshInstance3D.new()
	torso.name = "ExistingS1SPlayerTorso"
	var torso_mesh := CapsuleMesh.new()
	torso_mesh.radius = 0.32
	torso_mesh.height = 0.96
	torso.mesh = torso_mesh
	torso.material_override = cloth
	torso.position = Vector3(0, 1.08, 0)
	player.add_child(torso)
	_add_sphere(player, "Head", Vector3(0, 1.83, -0.015), 0.25, skin)
	_add_sphere(player, "HairCap", Vector3(0, 2.02, -0.015), 0.24, _look_mat("2c2928", 0.94))
	for side in [-1, 1]:
		var leg := _add_cylinder(player, "Trousers", Vector3(side * 0.17, 0.43, 0), 0.13, 0.62, dark_cloth)
		leg.rotation.z = side * -0.04
		_add_box(player, "LeatherBoot", Vector3(side * 0.17, 0.12, -0.07), Vector3(0.24, 0.2, 0.36), _look_mat("4b382e", 0.78))
		var arm := _add_cylinder(player, "Sleeve", Vector3(side * 0.39, 1.1, 0), 0.12, 0.66, cloth)
		arm.rotation.z = side * -0.23
		_add_sphere(player, "Hand", Vector3(side * 0.47, 0.77, 0), 0.105, skin)
	_add_box(player, "WovenBelt", Vector3(0, 0.79, 0), Vector3(0.61, 0.12, 0.47), _look_mat("766046", 0.84))
	_add_box(player, "ShoulderMantle", Vector3(0, 1.46, 0.13), Vector3(0.68, 0.18, 0.55), dark_cloth)
	_add_box(player, "BackScabbard", Vector3(-0.34, 0.92, 0.12), Vector3(0.16, 1.0, 0.18), _look_mat("352c28", 0.78))
	_add_box(player, "SheathedBlade", Vector3(-0.46, 1.02, 0.02), Vector3(0.09, 1.22, 0.08), _look_mat("a4b2c0", 0.28, false, true))

func _build_lookdev_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "LookdevCamera"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	var portrait := capture_size.x < 600
	camera.fov = 42.0 if portrait else 38.0
	camera.near = 0.1
	camera.far = 180.0
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.position = Vector3(0, 17.0, 7.0 if portrait else 8.5)
	camera.current = true
	add_child(camera)
	camera.look_at(Vector3(0, 1.0, -0.7), Vector3.UP)

func _build_slash() -> void:
	var ring := _add_torus(self, "CircularSlashOnce", Vector3(0.55, 0.13, 1.9), 1.35, 0.105, _look_mat("ffd58a", 0.28, true))
	var core := _add_torus(self, "SlashBrightCore", Vector3(0.55, 0.16, 1.9), 1.22, 0.035, _look_mat("fff0c8", 0.22, true))
	var light := OmniLight3D.new()
	light.position = Vector3(0.55, 0.5, 1.9)
	light.light_color = Color("ffcf7a")
	light.light_energy = 1.5
	light.omni_range = 4.4
	add_child(light)

func _build_skillbar() -> void:
	var layer := CanvasLayer.new()
	layer.name = "LookdevHUD"
	add_child(layer)
	var panel := PanelContainer.new()
	panel.name = "BottomSkillbar"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	var panel_width := minf(516.0, float(capture_size.x) - 20.0)
	panel.offset_left = -panel_width * 0.5
	panel.offset_right = panel_width * 0.5
	panel.offset_top = -96
	panel.offset_bottom = -16
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.065, 0.082, 0.94)
	style.border_color = Color("837451")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	panel.add_child(row)
	for entry in [["HP", "82", "9f4f49"], ["Q", "호월참", "8c7044"], ["E", "철산격", "455a70"], ["R", "연환", "66547b"], ["기력", "74", "3e655e"]]:
		var cell := PanelContainer.new()
		cell.custom_minimum_size = Vector2(maxf(42.0, (panel_width - 50.0) / 5.0), 58)
		var cell_style := StyleBoxFlat.new()
		cell_style.bg_color = Color(str(entry[2])).darkened(0.68)
		cell_style.border_color = Color(str(entry[2])).lightened(0.3)
		cell_style.set_border_width_all(1)
		cell_style.set_corner_radius_all(8)
		cell.add_theme_stylebox_override("panel", cell_style)
		row.add_child(cell)
		var label := Label.new()
		label.text = "%s\n%s" % [entry[0], entry[1]]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", Color("f2ead9"))
		cell.add_child(label)

func _capture_view() -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if not capture_target.is_absolute_path(): capture_target = ProjectSettings.globalize_path(capture_target)
	DirAccess.make_dir_recursive_absolute(capture_target.get_base_dir())
	var error := image.save_png(capture_target)
	print("LOOK2_CAPTURE path=%s size=%dx%d error=%d" % [capture_target, image.get_width(), image.get_height(), error])
	get_tree().quit()

func _look_mat(hex: String, roughness := 0.82, glow := false, metallic := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(hex)
	material.roughness = roughness
	material.metallic = 0.55 if metallic else 0.0
	if glow:
		material.emission_enabled = true
		material.emission = Color(hex)
		material.emission_energy_multiplier = 1.25
	return material

func _add_box(parent: Node3D, node_name: String, at: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node

func _add_cylinder(parent: Node3D, node_name: String, at: Vector3, radius: float, height: float, material: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation = turn
	parent.add_child(node)
	return node

func _add_sphere(parent: Node3D, node_name: String, at: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 8
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node

func _add_torus(parent: Node3D, node_name: String, at: Vector3, radius: float, thickness: float, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thickness
	mesh.outer_radius = radius + thickness
	mesh.rings = 24
	mesh.ring_segments = 8
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node
