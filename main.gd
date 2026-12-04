extends Node3D

var world: WorldBuilder
var player
var hud: Hud
var audio: AudioDirector
var enemies: Array[Enemy] = []

var _finished := false
var _won := false
var _extraction_open := false
var _elapsed := 0.0
var _last_warning := -100.0
var _sun: DirectionalLight3D
var _atmosphere: Node3D


func _ready() -> void:
	print("Cidade Silenciosa — construindo o mundo...")
	randomize()

	_setup_environment()
	_setup_lights()

	audio = AudioDirector.new()
	audio.name = "Audio"
	add_child(audio)

	world = WorldBuilder.new()
	world.name = "Mundo"
	world.audio = audio
	add_child(world)
	world.build()

	player = Player.new()
	player.audio = audio
	player.extraction_position = world.extraction_position
	world.add_child(player)
	player.global_position = world.player_spawn
	player.died.connect(_on_player_died)

	_spawn_enemies()
	_spawn_atmosphere()

	hud = Hud.new()
	hud.name = "HUD"
	hud.player = player
	hud.world = world
	add_child(hud)

	await get_tree().process_frame

	if hud:
		hud.notify("Atravesse a rua. Use a Escuta (Q) agachado.", 7.0)

	print(
		"Mundo pronto: %d infectados, %d vegetações importadas."
		% [enemies.size(), world.imported_vegetation_count]
	)

	var uargs := OS.get_cmdline_user_args()

	if (
		uargs.has("--shot")
		or uargs.has("--shot2")
		or uargs.has("--shot3")
		or uargs.has("--shot4")
		or uargs.has("--shot5")
		or uargs.has("--shot6")
	):
		_capture_debug()


func _capture_debug() -> void:
	if hud:
		hud.set("_intro_time", 0.0)
		hud.set("_help_visible", false)

	var args := OS.get_cmdline_user_args()
	var shot_name := "/tmp/opencode/cidade_shot.png"

	if args.has("--shot2"):
		player.global_position = Vector3(0.0, 0.15, -20.0)
		shot_name = "/tmp/opencode/cidade_shot2.png"

	elif args.has("--shot3"):
		player.global_position = Vector3(0.0, 0.15, -44.0)
		shot_name = "/tmp/opencode/cidade_shot3.png"

	elif args.has("--shot4"):
		player.global_position = Vector3(-2.0, 0.15, -28.0)
		player.set("_yaw", 0.5)
		shot_name = "/tmp/opencode/cidade_shot4.png"

	elif args.has("--shot5"):
		player.global_position = Vector3(8.25, 0.22, -3.0)
		player.set("_yaw", -PI * 0.5)
		player.set("_crouch_blend", 0.0)
		shot_name = "/tmp/opencode/cidade_shot5.png"

	elif args.has("--shot6"):
		player.global_position = Vector3(5.2, 0.15, -3.4)
		player.set("_yaw", -PI * 0.5)
		shot_name = "/tmp/opencode/cidade_shot6.png"

	for e in enemies:
		if e:
			e.set_physics_process(false)

	if args.has("--aim"):
		Input.action_press("aim")

	if args.has("--crouch"):
		player.call("_set_crouch", true)

	await get_tree().create_timer(4.0).timeout

	var image := get_viewport().get_texture().get_image()

	if image:
		image.save_png(shot_name)

	print("Captura salva em " + shot_name)
	get_tree().quit()


func _setup_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.21, 0.3)
	sky_mat.sky_horizon_color = Color(0.96, 0.53, 0.27)
	sky_mat.sky_curve = 0.13
	sky_mat.sky_energy_multiplier = 1.15
	sky_mat.ground_bottom_color = Color(0.035, 0.038, 0.033)
	sky_mat.ground_horizon_color = Color(0.37, 0.24, 0.14)
	sky_mat.ground_curve = 0.05
	sky_mat.sun_angle_max = 9.0
	sky_mat.sun_curve = 0.09
	sky_mat.use_debanding = true

	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.92
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.15
	env.tonemap_white = 5.0

	env.glow_enabled = true
	env.glow_intensity = 0.52
	env.glow_strength = 0.95
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.82
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN

	env.fog_enabled = true
	env.fog_light_color = Color(0.79, 0.59, 0.4)
	env.fog_light_energy = 0.55
	env.fog_density = 0.0058
	env.fog_aerial_perspective = 0.34
	env.fog_sky_affect = 0.32
	env.fog_sun_scatter = 0.32

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.008
	env.volumetric_fog_albedo = Color(0.92, 0.77, 0.58)
	env.volumetric_fog_emission = Color(0.11, 0.085, 0.06)
	env.volumetric_fog_emission_energy = 0.55
	env.volumetric_fog_anisotropy = 0.32
	env.volumetric_fog_length = 58.0
	env.volumetric_fog_detail_spread = 1.6
	env.volumetric_fog_ambient_inject = 0.35
	env.volumetric_fog_sky_affect = 0.22

	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 1.5
	env.ssao_power = 1.2

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 0.94

	var world_env := WorldEnvironment.new()
	world_env.name = "Ambiente"
	world_env.environment = env
	add_child(world_env)


func _setup_lights() -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = "SolDoFimDaTarde"
	_sun.rotation_degrees = Vector3(-17.0, 168.0, 0.0)
	_sun.light_color = Color(1.0, 0.66, 0.38)
	_sun.light_energy = 2.55
	_sun.light_angular_distance = 1.4
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 70.0
	_sun.shadow_bias = 0.045
	_sun.shadow_normal_bias = 2.2
	_sun.directional_shadow_blend_splits = true
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	add_child(_sun)

	var fill := DirectionalLight3D.new()
	fill.name = "LuzFria"
	fill.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	fill.light_color = Color(0.36, 0.48, 0.64)
	fill.light_energy = 0.56
	fill.light_specular = 0.15
	fill.shadow_enabled = false
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fill)

	var bounce := OmniLight3D.new()
	bounce.name = "BrilhoDaRua"
	bounce.position = Vector3(0.0, 5.5, -34.0)
	bounce.light_color = Color(0.88, 0.55, 0.3)
	bounce.light_energy = 0.55
	bounce.omni_range = 34.0
	bounce.omni_attenuation = 1.4
	bounce.shadow_enabled = false
	add_child(bounce)


func _spawn_enemies() -> void:
	for entry: Dictionary in world.enemy_spawns:
		var enemy := Enemy.new()
		enemy.name = String(entry["name"])
		enemy.player = player
		enemy.audio = audio

		var spawn: Vector3 = entry["pos"]
		var patrol: PackedVector3Array = entry["patrol"]

		enemy.patrol_points = patrol
		enemy.position = spawn
		world.add_child(enemy)

		enemy.killed.connect(_on_enemy_killed)
		enemies.append(enemy)


func _spawn_atmosphere() -> void:
	_atmosphere = Node3D.new()
	_atmosphere.name = "Atmosfera"
	add_child(_atmosphere)

	var ray_mat := ShaderMaterial.new()
	ray_mat.shader = load("res://shaders/godray.gdshader")
	ray_mat.set_shader_parameter("ray_color", Color(1.0, 0.65, 0.33))
	ray_mat.set_shader_parameter("intensity", 0.11)

	var quad := QuadMesh.new()
	quad.size = Vector2(7.0, 17.0)

	for i in 6:
		var shaft := MeshInstance3D.new()
		shaft.name = "FeixeSol_%d" % i
		shaft.mesh = quad
		shaft.material_override = ray_mat
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.position = Vector3(
			-7.6 + float(i) * 3.1,
			8.2 + sin(float(i) * 1.7) * 1.1,
			6.0 - float(i) * 10.0
		)
		shaft.rotation_degrees = Vector3(
			-15.0,
			20.0 + float(i) * 4.0,
			12.0 - float(i) * 2.0
		)
		_atmosphere.add_child(shaft)

	var spore_mesh := SphereMesh.new()
	spore_mesh.radius = 0.017
	spore_mesh.height = 0.034
	spore_mesh.radial_segments = 5
	spore_mesh.rings = 3

	var spore_mat := StandardMaterial3D.new()
	spore_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spore_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spore_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spore_mat.albedo_color = Color(1.0, 0.76, 0.44, 0.55)
	spore_mat.emission_enabled = true
	spore_mat.emission = Color(1.0, 0.58, 0.26)
	spore_mat.emission_energy_multiplier = 1.3
	spore_mat.disable_receive_shadows = true
	spore_mesh.material = spore_mat

	var spores := GPUParticles3D.new()
	spores.name = "Esporos"
	spores.amount = 340
	spores.lifetime = 17.0
	spores.preprocess = 13.0
	spores.emitting = true
	spores.position = Vector3(0.0, 5.0, -25.0)
	spores.visibility_aabb = AABB(
		Vector3(-22.0, -8.0, -50.0),
		Vector3(44.0, 18.0, 100.0)
	)
	spores.draw_pass_1 = spore_mesh

	var spore_pm := ParticleProcessMaterial.new()
	spore_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spore_pm.emission_box_extents = Vector3(15.0, 4.5, 44.0)
	spore_pm.direction = Vector3(0.35, 0.25, -0.5)
	spore_pm.spread = 180.0
	spore_pm.initial_velocity_min = 0.06
	spore_pm.initial_velocity_max = 0.42
	spore_pm.gravity = Vector3(0.015, -0.035, 0.01)
	spore_pm.scale_min = 0.35
	spore_pm.scale_max = 1.2
	spore_pm.color = Color(1.0, 0.78, 0.5, 0.5)

	spores.process_material = spore_pm
	_atmosphere.add_child(spores)

	var dust := GPUParticles3D.new()
	dust.name = "PoeiraBaixa"
	dust.amount = 180
	dust.lifetime = 9.0
	dust.preprocess = 7.0
	dust.emitting = true
	dust.position = Vector3(0.0, 0.9, -18.0)
	dust.visibility_aabb = AABB(
		Vector3(-14.0, -2.0, -34.0),
		Vector3(28.0, 12.0, 70.0)
	)
	dust.draw_pass_1 = spore_mesh

	var dust_pm := ParticleProcessMaterial.new()
	dust_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dust_pm.emission_box_extents = Vector3(13.0, 2.0, 30.0)
	dust_pm.direction = Vector3(0.7, 0.2, -0.4)
	dust_pm.spread = 120.0
	dust_pm.initial_velocity_min = 0.03
	dust_pm.initial_velocity_max = 0.22
	dust_pm.gravity = Vector3(0.02, -0.01, 0.0)
	dust_pm.scale_min = 0.2
	dust_pm.scale_max = 0.6
	dust_pm.color = Color(0.95, 0.72, 0.48, 0.28)

	dust.process_material = dust_pm
	_atmosphere.add_child(dust)


func _process(delta: float) -> void:
	if player == null or _finished:
		return

	_elapsed += delta

	var remaining := get_tree().get_nodes_in_group("enemies").size()

	if remaining == 0 and not _extraction_open:
		_open_extraction()

	if remaining > 0:
		if (
			player.global_position.distance_to(world.extraction_position) < 4.5
			and _elapsed - _last_warning > 5.5
		):
			_last_warning = _elapsed
			player.call("_message", "Os infectados ainda bloqueiam a saída.")

			if audio:
				audio.play_ui("alert", -21.0, 0.7)

		return

	if player.global_position.distance_to(world.extraction_position) < 2.7:
		_win()


func _open_extraction() -> void:
	_extraction_open = true

	if hud:
		hud.notify("A rua está limpa. Alcance o sinal verde.", 6.0)

	if audio:
		audio.play_ui("victory", -20.0, 0.85)


func _win() -> void:
	if _finished or _won:
		return

	_won = true
	_finished = true

	if hud:
		hud.show_victory()

	if audio:
		audio.play_ui("victory", -6.0, 1.0)

	player.set_physics_process(false)
	player.is_aiming = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_player_died() -> void:
	if _finished:
		return

	_finished = true

	if hud:
		hud.show_death()

	if audio:
		audio.play_ui("takedown", -8.0, 0.55)


func _on_enemy_killed(_enemy: Enemy) -> void:
	var remaining := get_tree().get_nodes_in_group("enemies").size()

	if hud and remaining > 0:
		hud.notify("Infectado eliminado. Restam %d." % remaining, 2.2)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart") and (
		_finished or (player != null and player.dead)
	):
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_tree().reload_current_scene()
