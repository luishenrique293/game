class_name WorldBuilder
extends Node3D
## Cidade procedural: asfalto rachado, ruínas habitáveis, carros enferrujados,
## vegetação, checkpoint e uma malha de navegação gerada em tempo de execução.
const TAU = PI * 2
## ângulo completo em radianos (2 * π).

var audio: AudioDirector
var player_spawn := Vector3(0.0, 0.15, 10.0)
var extraction_position := Vector3(0.0, 0.0, -62.0)
var enemy_spawns: Array[Dictionary] = []
var nav_region: NavigationRegion3D
var neon_light: OmniLight3D
var interior_light: OmniLight3D
var imported_vegetation_count := 0
var _vegetation_root: Node3D
var _rng := RandomNumberGenerator.new()
var _uid := 0

var mat_asphalt: ShaderMaterial
var mat_sidewalk: StandardMaterial3D
var mat_curb: StandardMaterial3D
var mat_roadline: StandardMaterial3D
var mat_glass: StandardMaterial3D
var mat_glass_lit: StandardMaterial3D
var mat_window_frame: StandardMaterial3D
var mat_door: StandardMaterial3D
var mat_wood: StandardMaterial3D
var mat_metal: StandardMaterial3D
var mat_metal_dark: StandardMaterial3D
var mat_concrete: StandardMaterial3D
var mat_rubble: StandardMaterial3D
var mat_bark: StandardMaterial3D
var mat_foliage: ShaderMaterial
var mat_grass: ShaderMaterial
var mat_bush: ShaderMaterial
var mat_rust: ShaderMaterial
var mat_tire: StandardMaterial3D
var mat_sandbag: StandardMaterial3D
var mat_canvas: StandardMaterial3D
var mat_warning: StandardMaterial3D
var mat_neon: StandardMaterial3D

func build() -> void:
	_rng.seed = 66193
	_create_materials()
	_build_ground()
	_build_buildings()
	_build_cars()
	_build_street_details()
	_build_interior()
	_build_vegetation()
	_build_checkpoint()
	_spawn_pickups()
	_build_navigation()
	_define_enemy_routes()

func _unique(base: String) -> String:
	_uid += 1
	return "%s_%d" % [base, _uid]

const MODEL_DIR := "res://assets/modelos/"
var _model_cache: Dictionary = {}

func _model(file: String) -> PackedScene:
	if not _model_cache.has(file):
		var path := MODEL_DIR + file
		if ResourceLoader.exists(path):
			_model_cache[file] = load(path) as PackedScene
		else:
			push_warning("Modelo ausente: " + path)
			_model_cache[file] = null
	return _model_cache[file] as PackedScene

func _spawn_model(file: String, pos: Vector3, yaw: float = 0.0, model_scale: float = 1.0,
		parent: Node3D = null, tilt: Vector3 = Vector3.ZERO) -> Node3D:
	var packed := _model(file)
	if packed == null:
		return null
	var inst := packed.instantiate() as Node3D
	if inst == null:
		push_warning("A raiz do modelo não é Node3D: " + file)
		return null
	inst.position = pos
	inst.rotation = Vector3(tilt.x, yaw, tilt.z)
	inst.scale = Vector3.ONE * model_scale
	(parent if parent else self).add_child(inst)
	_fix_imported_materials(inst)
	return inst

func _fix_imported_materials(root: Node3D) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat == null or not (mat is StandardMaterial3D):
				continue
			var std := mat as StandardMaterial3D
			match std.resource_name:
				"Folhas":
					std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					std.alpha_scissor_threshold = 0.42
					std.cull_mode = BaseMaterial3D.CULL_DISABLED
					std.albedo_color = Color(0.72, 0.8, 0.62)
					std.roughness = 0.86
				"Vidro", "VidroEscuro":
					std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					std.cull_mode = BaseMaterial3D.CULL_DISABLED
					std.albedo_color = Color(0.22, 0.27, 0.28, 0.58) if std.resource_name == "Vidro" else Color(0.07, 0.09, 0.095, 0.72)
					std.roughness = 0.12
					std.metallic = 0.35

func _apply_paint(root: Node3D, paint: Color, rust_amount: float = 0.7) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat and mat.resource_name == "Pintura":
				var rust := ShaderMaterial.new()
				rust.shader = load("res://shaders/rust.gdshader")
				rust.set_shader_parameter("paint_color", paint)
				rust.set_shader_parameter("rust_amount", rust_amount)
				mi.set_surface_override_material(i, rust)

func _add_box_collision(parent: Node3D, size: Vector3, offset: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = _unique("Colisao")
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = offset
	body.add_child(col)

func _create_materials() -> void:
	mat_asphalt = ShaderMaterial.new()
	mat_asphalt.shader = load("res://shaders/asphalt.gdshader")
	mat_asphalt.set_shader_parameter("asphalt_color", Color(0.115, 0.12, 0.112))
	mat_asphalt.set_shader_parameter("moss_color", Color(0.12, 0.22, 0.07))
	if ResourceLoader.exists("res://assets/texturas/real_asphalt_02_diff.jpg"):
		mat_asphalt.set_shader_parameter("road_tex", load("res://assets/texturas/real_asphalt_02_diff.jpg"))
		mat_asphalt.set_shader_parameter("road_rough_tex", load("res://assets/texturas/real_asphalt_02_rough.jpg"))
		mat_asphalt.set_shader_parameter("tex_amount", 0.9)
		mat_asphalt.set_shader_parameter("tex_scale", 0.34)

	mat_sidewalk = _real_mat("worn_concrete_floor", Color(0.62, 0.62, 0.57), 0.95, 0.5)
	mat_curb = _real_mat("concrete_wall_003", Color(0.55, 0.55, 0.51), 0.94, 0.9)
	mat_roadline = _mat(Color(0.57, 0.49, 0.27), 0.92)
	mat_glass = _mat(Color(0.025, 0.035, 0.038), 0.18, 0.55)
	mat_glass_lit = _mat(Color(0.12, 0.075, 0.035), 0.3, 0.2)
	mat_glass_lit.emission_enabled = true
	mat_glass_lit.emission = Color(0.8, 0.38, 0.1)
	mat_glass_lit.emission_energy_multiplier = 0.55
	mat_window_frame = _mat(Color(0.14, 0.145, 0.13), 0.92)
	mat_door = _mat(Color(0.07, 0.065, 0.055), 0.95)
	mat_wood = _mat(Color(0.24, 0.17, 0.10), 0.98)
	mat_metal = _mat(Color(0.23, 0.25, 0.24), 0.48, 0.65)
	mat_metal_dark = _mat(Color(0.09, 0.10, 0.095), 0.58, 0.5)
	mat_concrete = _real_mat("concrete_wall_003", Color(0.42, 0.41, 0.37), 0.95, 0.55)
	mat_rubble = _real_mat("damaged_plaster", Color(0.36, 0.35, 0.31), 0.98, 0.7)
	mat_bark = _mat(Color(0.16, 0.12, 0.085), 0.97)
	mat_tire = _mat(Color(0.025, 0.025, 0.023), 0.96)
	mat_sandbag = _mat(Color(0.34, 0.30, 0.19), 0.98)
	mat_canvas = _mat(Color(0.19, 0.23, 0.14), 0.96)
	mat_warning = _mat(Color(0.76, 0.43, 0.07), 0.72)
	mat_warning.emission_enabled = true
	mat_warning.emission = Color(0.36, 0.12, 0.01)
	mat_warning.emission_energy_multiplier = 0.22
	mat_neon = _mat(Color(0.11, 0.35, 0.18), 0.55)
	mat_neon.emission_enabled = true
	mat_neon.emission = Color(0.18, 1.0, 0.38)
	mat_neon.emission_energy_multiplier = 2.2

	# Material de ferrugem usado nos modelos de fallback (carro/ônibus).
	mat_rust = ShaderMaterial.new()
	mat_rust.shader = load("res://shaders/rust.gdshader")
	mat_rust.set_shader_parameter("paint_color", Color(0.3, 0.26, 0.2))
	mat_rust.set_shader_parameter("rust_amount", 0.75)

	mat_foliage = ShaderMaterial.new()
	mat_foliage.shader = load("res://shaders/foliage.gdshader")
	mat_foliage.set_shader_parameter("leaf_color", Color(0.1, 0.21, 0.055))
	mat_foliage.set_shader_parameter("leaf_tip", Color(0.4, 0.47, 0.14))
	mat_foliage.set_shader_parameter("wind_strength", 0.12)

	mat_grass = ShaderMaterial.new()
	mat_grass.shader = load("res://shaders/foliage.gdshader")
	mat_grass.set_shader_parameter("leaf_color", Color(0.10, 0.18, 0.045))
	mat_grass.set_shader_parameter("leaf_tip", Color(0.39, 0.43, 0.13))
	mat_grass.set_shader_parameter("wind_strength", 0.2)

	mat_bush = ShaderMaterial.new()
	mat_bush.shader = load("res://shaders/foliage.gdshader")
	mat_bush.set_shader_parameter("leaf_color", Color(0.085, 0.18, 0.05))
	mat_bush.set_shader_parameter("leaf_tip", Color(0.32, 0.4, 0.12))
	mat_bush.set_shader_parameter("wind_strength", 0.09)

func _mat(color: Color, roughness: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

func _real_mat(tex_name: String, tint: Color, roughness: float = 0.95,
		uv_scale: float = 0.4, normal_strength: float = 1.0) -> StandardMaterial3D:
	# Material com textura fotografada (Poly Haven, CC0), triplanar no mundo.
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = roughness
	var base := "res://assets/texturas/real_" + tex_name + "_"
	if ResourceLoader.exists(base + "diff.jpg"):
		m.albedo_texture = load(base + "diff.jpg")
	if ResourceLoader.exists(base + "nor.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(base + "nor.jpg")
		m.normal_scale = normal_strength
	if ResourceLoader.exists(base + "rough.jpg"):
		m.roughness_texture = load(base + "rough.jpg")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
		m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * uv_scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _facade_texture(index: int) -> String:
	var options := ["damaged_plaster", "peeling_painted_wall", "red_brick_03", "mossy_brick", "concrete_wall_003"]
	return options[index % options.size()]

func _box_mesh(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, material: Material, rot: Vector3 = Vector3.ZERO, shadows: bool = true) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.name = _unique(node_name)
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _cyl_mesh(parent: Node3D, node_name: String, pos: Vector3, radius: float, height: float, material: Material, rot: Vector3 = Vector3.ZERO, top_radius: float = -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 2
	var mi := MeshInstance3D.new()
	mi.name = _unique(node_name)
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	mi.material_override = material
	parent.add_child(mi)
	return mi

func _sphere_mesh(parent: Node3D, node_name: String, pos: Vector3, radius: float, material: Material, mesh_scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	var mi := MeshInstance3D.new()
	mi.name = _unique(node_name)
	mi.mesh = mesh
	mi.position = pos
	mi.scale = mesh_scale
	mi.material_override = material
	parent.add_child(mi)
	return mi

func _static_box(node_name: String, pos: Vector3, size: Vector3, material: Material, rot: Vector3 = Vector3.ZERO, parent: Node3D = self) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = _unique(node_name)
	body.position = pos
	body.rotation = rot
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	_box_mesh(body, "Malha", Vector3.ZERO, size, material)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	return body

func _beam_between(parent: Node3D, node_name: String, a: Vector3, b: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mid := (a + b) * 0.5
	var dir := b - a
	var length := dir.length()
	if length < 0.001:
		return null
	var beam_basis := Basis.looking_at(dir.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius
	mesh.height = length
	mesh.radial_segments = 7
	var mi := MeshInstance3D.new()
	mi.name = _unique(node_name)
	mi.mesh = mesh
	mi.transform = Transform3D(beam_basis, mid)
	mi.material_override = material
	parent.add_child(mi)
	return mi

func _ground_height(x: float) -> float:
	return 0.16 if abs(x) > 6.55 and abs(x) < 10.0 else 0.0

# ---------------------------------------------------------------------------
# Chão, calçadas e marcações
# ---------------------------------------------------------------------------

func _build_ground() -> void:
	_static_box("Asfalto", Vector3(0.0, -0.25, -26.0), Vector3(34.0, 0.5, 112.0), mat_asphalt)
	_static_box("CalcadaEsq", Vector3(-8.2, -0.04, -26.0), Vector3(3.35, 0.4, 112.0), mat_sidewalk)
	_static_box("CalcadaDir", Vector3(8.2, -0.04, -26.0), Vector3(3.35, 0.4, 112.0), mat_sidewalk)
	_static_box("GuiaEsq", Vector3(-6.55, 0.075, -26.0), Vector3(0.2, 0.15, 112.0), mat_curb)
	_static_box("GuiaDir", Vector3(6.55, 0.075, -26.0), Vector3(0.2, 0.15, 112.0), mat_curb)

	for i in 17:
		var z := 14.0 - float(i) * 5.5
		_box_mesh(self, "Faixa", Vector3(0.0, 0.012, z), Vector3(0.14, 0.012, 2.4), mat_roadline, Vector3.ZERO, false)
	for i in 24:
		var z := 17.0 - float(i) * 3.8
		var side := -1.0 if i % 2 == 0 else 1.0
		_box_mesh(self, "JuntaCalcada", Vector3(side * 8.25, 0.166, z), Vector3(3.15, 0.008, 0.025), mat_curb, Vector3.ZERO, false)
		if i % 3 == 0:
			_box_mesh(self, "Remendo", Vector3(_rng.randf_range(-4.5, 4.5), 0.011, z), Vector3(_rng.randf_range(1.2, 3.0), 0.01, _rng.randf_range(0.4, 1.1)), mat_asphalt, Vector3(0.0, _rng.randf_range(0.0, 1.4), 0.0), false)

	# Bueiros e poças escuras.
	for i in 3:
		var bz := 4.0 - float(i) * 22.0
		var bx := -2.8 + float(i) * 2.6
		var manhole := _cyl_mesh(self, "Bueiro", Vector3(bx, 0.014, bz), 0.42, 0.025, mat_metal_dark)
		manhole.rotation.y = _rng.randf_range(0.0, PI * 2)

# ---------------------------------------------------------------------------
# Prédios em ruínas
# ---------------------------------------------------------------------------

func _build_buildings() -> void:
	var sign_names := ["MERCADO", "PENSÃO", "FARMÁCIA", "SAPATARIA", "HOTEL", "PADARIA"]
	for side: int in [-1, 1]:
		var z_cursor := 19.0
		var index := 0
		while z_cursor > -62.0:
			var width := _rng.randf_range(9.0, 12.8)
			var center_z := z_cursor - width * 0.5
			var height := _rng.randf_range(8.5, 19.0)
			if index == 2:
				height = _rng.randf_range(6.8, 9.5)
			if index == 4:
				height = _rng.randf_range(16.0, 22.0)
			var depth := _rng.randf_range(5.6, 8.2)
			var sign_text := ""
			if index % 2 == 0:
				sign_text = sign_names[(index + (1 if side > 0 else 0)) % sign_names.size()]
			_add_building(side, index, center_z, width, height, depth, sign_text, index == 2)
			z_cursor -= width + _rng.randf_range(0.25, 0.9)
			index += 1

func _add_building(side: int, index: int, center_z: float, width: float, height: float, depth: float, sign_text: String, collapsed: bool) -> void:
	var front_x := side * 9.8
	var center_x := front_x + side * depth * 0.5
	var facade_mat := ShaderMaterial.new()
	facade_mat.shader = load("res://shaders/facade.gdshader")
	var tone := _rng.randf_range(0.72, 1.08)
	var base := Color(0.56, 0.52, 0.45) * tone
	facade_mat.set_shader_parameter("wall_color", base)
	facade_mat.set_shader_parameter("wall_dark", Color(0.16, 0.155, 0.14) * tone)
	facade_mat.set_shader_parameter("damage", 0.75 if collapsed else _rng.randf_range(0.4, 0.75))
	var tex_name := _facade_texture(index)
	var tex_base := "res://assets/texturas/real_" + tex_name + "_"
	if ResourceLoader.exists(tex_base + "diff.jpg"):
		facade_mat.set_shader_parameter("wall_tex", load(tex_base + "diff.jpg"))
		facade_mat.set_shader_parameter("wall_rough_tex", load(tex_base + "rough.jpg"))
		facade_mat.set_shader_parameter("tex_amount", 0.86)
		facade_mat.set_shader_parameter("tex_scale", 0.3 if tex_name != "red_brick_03" else 0.42)

	var body := _static_box("Predio", Vector3(center_x, height * 0.5, center_z), Vector3(depth, height, width), facade_mat)
	var front_local := -side * depth * 0.5
	var outward := -side

	# Faixa/toldo do térreo.
	_box_mesh(body, "Rodape", Vector3(front_local + outward * 0.12, -height * 0.5 + 0.55, 0.0), Vector3(0.35, 0.9, width + 0.05), mat_concrete)
	_box_mesh(body, "Cornija", Vector3(front_local + outward * 0.15, height * 0.5 - 0.32, 0.0), Vector3(0.42, 0.32, width + 0.15), mat_concrete)

	# Janelas, molduras e janelas tapadas.
	var floors := int((height - 2.4) / 2.75)
	for f in floors:
		var wy := 2.55 + float(f) * 2.75
		if wy > height - 1.2:
			break
		_box_mesh(body, "Laje", Vector3(front_local + outward * 0.13, wy - 1.2, 0.0), Vector3(0.28, 0.13, width - 0.35), mat_concrete)
		var count := int((width - 1.6) / 2.15)
		for c in count:
			var wz := -width * 0.5 + 1.3 + float(c) * 2.15
			if _rng.randf() < 0.1:
				continue
			_add_window(body, front_local, outward, wy, wz, f, c)
		if f == 1 and index % 3 == 1:
			_add_balcony(body, front_local, outward, wy - 1.12, width)

	# Porta e detalhes do térreo.
	var door_z := -width * 0.5 + 1.9
	if index % 2 == 1:
		door_z = width * 0.5 - 2.2
	_box_mesh(body, "PortaMoldura", Vector3(front_local + outward * 0.1, -height * 0.5 + 1.45, door_z), Vector3(0.2, 2.9, 1.65), mat_window_frame)
	_box_mesh(body, "Porta", Vector3(front_local + outward * 0.22, -height * 0.5 + 1.38, door_z), Vector3(0.12, 2.6, 1.3), mat_door)
	_box_mesh(body, "Degrau", Vector3(front_local + outward * 0.42, -height * 0.5 + 0.1, door_z), Vector3(0.6, 0.2, 2.1), mat_concrete)

	if sign_text != "":
		_add_sign(body, side, depth, sign_text, height, center_z)
	# Canos e ar-condicionado.
	for p in 2:
		var pz := _rng.randf_range(-width * 0.42, width * 0.42)
		_cyl_mesh(body, "Cano", Vector3(front_local + outward * 0.12, _rng.randf_range(-height * 0.32, height * 0.32), pz), 0.045, _rng.randf_range(2.0, 5.0), mat_metal_dark)
	if _rng.randf() < 0.75:
		var acz := _rng.randf_range(-width * 0.36, width * 0.36)
		_box_mesh(body, "ArCondicionado", Vector3(front_local + outward * 0.35, -height * 0.5 + 3.7, acz), Vector3(0.55, 0.55, 0.75), mat_metal_dark)
		_box_mesh(body, "GradeAC", Vector3(front_local + outward * 0.64, -height * 0.5 + 3.7, acz), Vector3(0.04, 0.46, 0.64), mat_metal)

	# Escada de incêndio em alguns prédios.
	if index % 4 == 2 and height > 10.0:
		_add_fire_escape(body, front_local, outward, width, height)

	# Topo quebrado.
	_add_roof_ruin(body, side, height, width, depth, index, collapsed)

	# Trepadeiras invadindo a fachada.
	if _rng.randf() < 0.9:
		_add_facade_vines(body, side, depth, width, height, _rng.randi_range(2, 5))

	# Grande ferida de colapso em um prédio.
	if collapsed:
		var local_y := _rng.randf_range(1.2, 3.8) - height * 0.5
		for k in 5:
			var chunk := _box_mesh(body, "Ruptura", Vector3(front_local + outward * 0.05, local_y + float(k) * 0.38, _rng.randf_range(-1.8, 1.8)), Vector3(0.22, _rng.randf_range(0.5, 1.5), _rng.randf_range(1.0, 3.2)), mat_door, Vector3(0.0, 0.0, _rng.randf_range(-0.3, 0.3)))
			chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _add_window(body: Node3D, front_local: float, outward: int, wy: float, wz: float, _floor_index: int, _col_index: int) -> void:
	var x := front_local + outward * 0.035
	_box_mesh(body, "Moldura", Vector3(x, wy, wz), Vector3(0.1, 1.55, 1.32), mat_window_frame, Vector3.ZERO, false)
	var glass := mat_glass_lit if _rng.randf() < 0.035 else mat_glass
	_box_mesh(body, "Vidro", Vector3(x + outward * 0.035, wy, wz), Vector3(0.025, 1.24, 1.03), glass, Vector3.ZERO, false)
	_box_mesh(body, "Peitoril", Vector3(x + outward * 0.1, wy - 0.8, wz), Vector3(0.25, 0.12, 1.45), mat_concrete, Vector3.ZERO, false)
	if _rng.randf() < 0.22:
		_box_mesh(body, "Tabua", Vector3(x + outward * 0.06, wy + 0.2, wz), Vector3(0.06, 0.16, 1.35), mat_wood, Vector3(0.0, 0.0, _rng.randf_range(-0.06, 0.06)), false)
		_box_mesh(body, "Tabua", Vector3(x + outward * 0.07, wy - 0.22, wz), Vector3(0.06, 0.14, 1.28), mat_wood, Vector3(0.0, 0.0, _rng.randf_range(-0.08, 0.08)), false)

func _add_balcony(body: Node3D, front_local: float, outward: int, y: float, width: float) -> void:
	var z := _rng.randf_range(-width * 0.25, width * 0.25)
	_box_mesh(body, "Sacada", Vector3(front_local + outward * 0.55, y, z), Vector3(1.15, 0.16, 2.6), mat_concrete)
	for i in 8:
		var rz := z - 1.2 + float(i) * 0.34
		_box_mesh(body, "Grade", Vector3(front_local + outward * 1.1, y + 0.5, rz), Vector3(0.06, 0.85, 0.05), mat_metal_dark, Vector3.ZERO, false)
	_box_mesh(body, "Corrimao", Vector3(front_local + outward * 1.1, y + 0.95, z), Vector3(0.08, 0.08, 2.5), mat_metal_dark, Vector3.ZERO, false)

func _add_fire_escape(body: Node3D, front_local: float, outward: int, _width: float, height: float) -> void:
	for level in 2:
		var y := 2.4 + float(level) * 3.1
		if y > height - 2.0:
			break
		_box_mesh(body, "Patamar", Vector3(front_local + outward * 0.72, y, 0.0), Vector3(1.35, 0.12, 2.5), mat_metal_dark, Vector3.ZERO, false)
		_box_mesh(body, "Corrimao", Vector3(front_local + outward * 1.36, y + 0.72, 0.0), Vector3(0.06, 0.06, 2.5), mat_metal, Vector3.ZERO, false)
		for i in 7:
			_box_mesh(body, "Vertical", Vector3(front_local + outward * 1.36, y + 0.35, -1.2 + float(i) * 0.4), Vector3(0.05, 0.72, 0.05), mat_metal_dark, Vector3.ZERO, false)
		_beam_between(body, "Escada", Vector3(front_local + outward * 0.8, y, -1.25), Vector3(front_local + outward * 0.8, y + 3.1, 1.25), 0.035, mat_metal_dark)

func _add_roof_ruin(body: Node3D, side: int, height: float, width: float, depth: float, index: int, collapsed: bool) -> void:
	var top := height * 0.5
	var front_local := -side * depth * 0.5
	_box_mesh(body, "ParedeTopo", Vector3(front_local + (-side) * 0.16, top + 0.3, 0.0), Vector3(0.35, 0.65, width), mat_concrete)
	_box_mesh(body, "ParedeFundo", Vector3(-front_local, top + 0.25, 0.0), Vector3(0.35, 0.55, width), mat_concrete)
	var chunks := 4 if not collapsed else 8
	for i in chunks:
		var cx := _rng.randf_range(-depth * 0.38, depth * 0.38)
		var cz := _rng.randf_range(-width * 0.42, width * 0.42)
		var sz := Vector3(_rng.randf_range(0.5, 1.8), _rng.randf_range(0.35, 1.35), _rng.randf_range(0.5, 1.7))
		var chunk := _box_mesh(body, "EntulhoTopo", Vector3(cx, top + 0.25 + sz.y * 0.4, cz), sz, mat_concrete, Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.0, TAU), _rng.randf_range(-0.4, 0.4)))
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for i in 4:
		_cyl_mesh(body, "Ferro", Vector3(front_local + (-side) * 0.2, top + 0.9, -width * 0.3 + float(i) * 1.4), 0.018, _rng.randf_range(0.8, 2.0), mat_metal_dark, Vector3(_rng.randf_range(-0.2, 0.2), 0.0, _rng.randf_range(-0.25, 0.25)))
	if index == 4:
		_cyl_mesh(body, "CaixaDAgua", Vector3(-front_local * 0.7, top + 1.25, -width * 0.2), 0.9, 1.7, mat_metal_dark)
		for lx in [-0.55, 0.55]:
			for lz in [-0.55, 0.55]:
				_cyl_mesh(body, "PernaCaixa", Vector3(-front_local * 0.7 + lx, top + 0.35, -width * 0.2 + lz), 0.06, 0.8, mat_metal_dark)

func _add_sign(body: Node3D, side: int, depth: float, text: String, height: float, _center_z: float) -> void:
	var x := -side * (depth * 0.5 + 0.12)
	var y := 3.5 - height * 0.5
	var z := _rng.randf_range(-1.4, 1.4)
	var board_mat := mat_neon if text == "FARMÁCIA" else _mat(Color(0.12, 0.12, 0.10), 0.92)
	_box_mesh(body, "Placa", Vector3(x, y, z), Vector3(0.14, 0.85, 2.5), board_mat, Vector3.ZERO, false)
	var label := Label3D.new()
	label.name = _unique("TextoPlaca")
	label.text = text
	label.font_size = 96
	label.pixel_size = 0.0044
	label.outline_size = 10
	label.modulate = Color(0.42, 1.0, 0.58) if text == "FARMÁCIA" else Color(0.82, 0.74, 0.55)
	label.outline_modulate = Color(0.02, 0.025, 0.02)
	label.position = Vector3(x - side * 0.1, y, z)
	label.rotation.y = -side * PI * 0.5
	body.add_child(label)

	if text == "FARMÁCIA":
		var light := OmniLight3D.new()
		light.name = _unique("LuzNeon")
		light.position = Vector3(x - side * 0.75, y + 0.1, z)
		light.light_color = Color(0.26, 1.0, 0.46)
		light.light_energy = 1.25
		light.omni_range = 4.2
		light.shadow_enabled = false
		body.add_child(light)
		neon_light = light
		# O brilho da placa também aparece à distância.
		var glow := OmniLight3D.new()
		glow.position = Vector3(x - side * 0.6, y + 0.1, z)
		glow.light_color = Color(0.18, 0.9, 0.35)
		glow.light_energy = 0.55
		glow.omni_range = 7.5
		glow.shadow_enabled = false
		body.add_child(glow)

func _add_facade_vines(body: Node3D, side: int, depth: float, width: float, height: float, count: int) -> void:
	var x := -side * (depth * 0.5 + 0.05)
	for cluster in count:
		var start_z := _rng.randf_range(-width * 0.45, width * 0.45)
		var start_y := _rng.randf_range(0.5, height * 0.5 - 0.4)
		var length := _rng.randf_range(2.2, 7.0)
		var segments := int(length / 0.35)
		var points := PackedVector3Array()
		var zz := start_z
		for s in segments:
			var t := float(s) / float(maxi(segments - 1, 1))
			var yy := start_y - t * length
			zz += sin(t * 7.0 + float(cluster)) * 0.08 + _rng.randf_range(-0.035, 0.035)
			points.append(Vector3(x + _rng.randf_range(-0.035, 0.035), yy, zz))
		_add_vine_mesh(body, points, 0.018)
		# Galhos curtos saindo da trepadeira.
		for b in 2:
			if points.size() < 5:
				break
			var idx := _rng.randi_range(1, points.size() - 2)
			var bp := points[idx]
			var branch := PackedVector3Array([
				bp,
				bp + Vector3(0.0, 0.12, _rng.randf_range(-0.4, 0.4)),
				bp + Vector3(0.02, 0.25, _rng.randf_range(-0.8, 0.8)),
			])
			_add_vine_mesh(body, branch, 0.012)

func _add_vine_mesh(parent: Node3D, points: PackedVector3Array, radius: float) -> void:
	if points.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size() - 1:
		var p0 := points[i]
		var p1 := points[i + 1]
		var tangent := (p1 - p0).normalized()
		var reference := Vector3.UP if abs(tangent.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
		var side_v := tangent.cross(reference).normalized()
		var normal_v := side_v.cross(tangent).normalized()
		for j in 4:
			var a0 := TAU * float(j) / 4.0
			var a1 := TAU * float(j + 1) / 4.0
			var o0 := side_v * cos(a0) * radius + normal_v * sin(a0) * radius
			var o1 := side_v * cos(a1) * radius + normal_v * sin(a1) * radius
			var v00 := p0 + o0
			var v01 := p0 + o1
			var v10 := p1 + o0
			var v11 := p1 + o1
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(v00)
			st.set_uv(Vector2(1.0, 0.0))
			st.add_vertex(v01)
			st.set_uv(Vector2(0.0, 1.0))
			st.add_vertex(v11)
			st.set_uv(Vector2(1.0, 0.0))
			st.add_vertex(v01)
			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(v11)
			st.set_uv(Vector2(0.0, 1.0))
			st.add_vertex(v10)
		# Folhas em intervalos.
		if i % 3 == 1:
			var p := (p0 + p1) * 0.5
			var yaw := _rng.randf_range(0.0, TAU)
			var right := Vector3(cos(yaw), 0.0, sin(yaw)) * _rng.randf_range(0.055, 0.1)
			var up := Vector3(0.0, _rng.randf_range(0.09, 0.16), 0.0)
			var out := Vector3(_rng.randf_range(-0.04, 0.04), 0.0, _rng.randf_range(-0.04, 0.04))
			var a := p - right + out
			var b := p + right + out
			var c := p + right * 0.45 + up
			var d := p - right * 0.45 + up
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(a)
			st.set_uv(Vector2(1.0, 0.0))
			st.add_vertex(b)
			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(c)
			st.set_uv(Vector2(0.0, 0.0))
			st.add_vertex(a)
			st.set_uv(Vector2(1.0, 1.0))
			st.add_vertex(c)
			st.set_uv(Vector2(0.0, 1.0))
			st.add_vertex(d)
	st.generate_normals()
	var mesh := st.commit()
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = _unique("Trepadeira")
	mi.mesh = mesh
	mi.material_override = mat_foliage
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ---------------------------------------------------------------------------
# Carros, ônibus e ferrugem
# ---------------------------------------------------------------------------

func _build_cars() -> void:
	_add_car(Vector3(-2.3, 0.0, 3.0), 0.16, Color(0.18, 0.24, 0.17), 0)
	_add_car(Vector3(3.35, 0.0, -9.5), -0.28, Color(0.36, 0.27, 0.14), 1)
	_add_car(Vector3(-3.55, 0.0, -22.0), 0.37, Color(0.22, 0.18, 0.17), 0)
	_add_car(Vector3(2.75, 0.0, -37.0), 0.08, Color(0.15, 0.2, 0.24), 1)
	_add_car(Vector3(-4.0, 1.0, -45.5), 0.3, Color(0.34, 0.18, 0.12), 2)
	_add_bus(Vector3(3.1, 0.0, -54.5), -0.1)

func _add_car(pos: Vector3, yaw: float, paint: Color, variant: int) -> void:
	var root := Node3D.new()
	root.name = _unique("Carro")
	root.position = pos
	root.rotation.y = yaw + _rng.randf_range(-0.05, 0.05)
	if variant == 2:
		# Carro capotado, apoiado no teto.
		root.rotation.z = PI * 0.5
		root.position.y = 0.95
	add_child(root)

	var model := _spawn_model("carro.glb", Vector3.ZERO, PI, 1.0, root)
	if model:
		_apply_paint(model, paint, _rng.randf_range(0.62, 0.9))
		model.rotation.z = _rng.randf_range(-0.015, 0.015)
	else:
		var fallback := _box_mesh(root, "Carroceria", Vector3(0.0, 0.58, 0.0), Vector3(1.82, 0.56, 3.9), mat_rust)
		_box_mesh(root, "Cabine", Vector3(0.0, 1.05, 0.12), Vector3(1.58, 0.52, 1.82), mat_glass)
		fallback.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# Musgo e mato tomando o capô e o teto.
	if variant != 2:
		_sphere_mesh(root, "MusgoCapo", Vector3(-0.3, 0.98, -1.6), 0.24, mat_bush, Vector3(1.5, 0.2, 1.0))
		if variant == 1:
			_sphere_mesh(root, "MusgoTeto", Vector3(0.25, 1.47, 0.4), 0.2, mat_bush, Vector3(1.3, 0.18, 1.0))
	# Roda solta ao lado de alguns carros.
	if variant == 1 and _rng.randf() < 0.6:
		_spawn_model("pneu.glb", Vector3(1.35, 0.0, -0.9), _rng.randf_range(0.0, TAU), 0.9, root, Vector3(0.0, 0.0, PI * 0.5))

	_add_box_collision(root, Vector3(2.0, 1.35, 4.15), Vector3(0.0, 0.72, 0.0))

func _add_bus(pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.name = _unique("Onibus")
	root.position = pos
	root.rotation.y = yaw
	add_child(root)

	var model := _spawn_model("onibus.glb", Vector3.ZERO, PI, 1.0, root)
	if model:
		_apply_paint(model, Color(0.52, 0.40, 0.12), 0.82)
	else:
		_box_mesh(root, "Corpo", Vector3(0.0, 1.35, 0.0), Vector3(2.4, 2.35, 7.8), mat_rust)
		_box_mesh(root, "FaixaJanelas", Vector3(0.0, 1.75, -0.1), Vector3(2.42, 0.72, 6.9), mat_glass)

	_add_box_collision(root, Vector3(2.55, 2.5, 8.0), Vector3(0.0, 1.3, 0.0))

# ---------------------------------------------------------------------------
# Postes, fios, entulho e detalhes de rua
# ---------------------------------------------------------------------------

func _build_street_details() -> void:
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		_add_lamp(Vector3(side * 7.9, 0.0, 8.0 - float(i) * 20.5), side, i == 1 or i == 3)
	# Fios caídos entre postes e fachadas.
	for i in 3:
		var z := 6.0 - float(i) * 20.5
		_add_wire(Vector3(-7.7, 5.4, z), Vector3(7.7, 5.2, z - 3.0), 4)
		_add_wire(Vector3(-7.7, 5.15, z - 0.35), Vector3(7.7, 5.0, z - 3.5), 3)
	# Semáforo inclinado.
	var pole_base := Vector3(7.3, 0.0, -13.0)
	_cyl_mesh(self, "PosteSemaforo", pole_base + Vector3(0.0, 2.5, 0.0), 0.09, 5.0, mat_metal_dark)
	_beam_between(self, "Bracosemaforo", pole_base + Vector3(0.0, 4.7, 0.0), pole_base + Vector3(-1.5, 4.4, 0.0), 0.05, mat_metal_dark)
	_box_mesh(self, "Semaforo", pole_base + Vector3(-1.55, 4.2, 0.0), Vector3(0.34, 0.9, 0.3), mat_metal_dark, Vector3(0.0, 0.2, 0.12))
	_sphere_mesh(self, "LuzSemaforo", pole_base + Vector3(-1.55, 4.42, 0.17), 0.1, mat_warning)

	# Barris, caixotes e objetos abandonados modelados no Blender.
	for i in 5:
		var bx := _rng.randf_range(-8.7, 8.7)
		var bz := _rng.randf_range(-58.0, 10.0)
		if abs(bx) < 5.8:
			bx = sign(bx) * _rng.randf_range(6.8, 8.8)
		var barrel := _spawn_model("barril.glb", Vector3(bx, _ground_height(bx) + 0.16, bz), _rng.randf_range(0.0, TAU), _rng.randf_range(0.9, 1.1))
		if barrel and _rng.randf() < 0.35:
			barrel.rotation.z = PI * 0.5
			barrel.position.y = 0.35
	for i in 9:
		var side := -1.0 if i % 2 == 0 else 1.0
		var z := _rng.randf_range(-57.0, 14.0)
		var cx := side * _rng.randf_range(6.2, 8.9)
		var scl := _rng.randf_range(0.85, 1.35)
		_spawn_model("caixote.glb", Vector3(cx, _ground_height(cx) + 0.16, z), _rng.randf_range(0.0, TAU), scl)
		if _rng.randf() < 0.28:
			_spawn_model("caixote.glb", Vector3(cx + _rng.randf_range(-0.2, 0.2), _ground_height(cx) + 0.16 + scl * 0.9, z + _rng.randf_range(-0.2, 0.2)), _rng.randf_range(0.0, TAU), scl * 0.8)

	_add_street_clutter()

	# Grande pilha de concreto junto ao prédio desabado (lado direito, z ~ -30).
	for i in 18:
		var rp := Vector3(_rng.randf_range(6.6, 9.6), _rng.randf_range(0.1, 1.4), _rng.randf_range(-34.0, -26.0))
		var sz := Vector3(_rng.randf_range(0.3, 1.2), _rng.randf_range(0.2, 0.7), _rng.randf_range(0.3, 1.1))
		_box_mesh(self, "Entulho", rp, sz, mat_concrete, Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(0.0, TAU), _rng.randf_range(-0.3, 0.3)))
	# Vergalhões saindo do entulho.
	for i in 8:
		var rp := Vector3(_rng.randf_range(6.8, 9.4), 0.5, _rng.randf_range(-33.0, -27.0))
		_cyl_mesh(self, "Vergalhao", rp + Vector3(0.0, 0.6, 0.0), 0.016, _rng.randf_range(1.0, 2.3), mat_metal_dark, Vector3(_rng.randf_range(-0.8, 0.8), 0.0, _rng.randf_range(-0.8, 0.8)))

func _build_interior() -> void:
	# Pequena farmácia explorável: sala rebaixada na fachada, com balcão,
	# prateleiras, remédios, luz fluorescente e sinais de saque.
	var root := Node3D.new()
	root.name = "FarmaciaInterior"
	add_child(root)

	var wall := mat_concrete
	var floor_mat := _mat(Color(0.24, 0.235, 0.21), 0.94)
	var shelf_mat := _mat(Color(0.23, 0.2, 0.16), 0.95)
	var metal := mat_metal_dark
	var paper_mat := _mat(Color(0.64, 0.62, 0.52), 0.96)
	var blood := _mat(Color(0.12, 0.03, 0.025), 0.86)

	# Piso, paredes e teto. A frente fica aberta para a rua.
	_static_box("PisoFarmacia", Vector3(8.52, 0.18, -3.4), Vector3(2.5, 0.06, 3.9), floor_mat)
	_static_box("ParedeFundoFarmacia", Vector3(9.74, 1.55, -3.4), Vector3(0.16, 3.1, 3.9), wall)
	_static_box("ParedeLateralFarmacia", Vector3(8.55, 1.55, -5.32), Vector3(2.5, 3.1, 0.14), wall)
	_static_box("ParedeLateralFarmacia", Vector3(8.55, 1.55, -1.48), Vector3(2.5, 3.1, 0.14), wall)
	_static_box("VigaFarmacia", Vector3(7.36, 2.82, -3.4), Vector3(0.16, 0.56, 3.9), wall)
	_static_box("TelhadoFarmacia", Vector3(8.55, 3.16, -3.4), Vector3(2.65, 0.18, 4.0), wall)

	# Toldo listrado sobre a entrada.
	_box_mesh(root, "ToldoFarmacia", Vector3(6.95, 2.62, -3.4), Vector3(1.0, 0.08, 4.0), mat_canvas, Vector3(0.0, 0.0, -0.13))
	for i in 7:
		_box_mesh(root, "ListraToldo", Vector3(6.95, 2.665, -5.25 + float(i) * 0.62), Vector3(1.0, 0.015, 0.3), _mat(Color(0.32, 0.31, 0.26), 0.9), Vector3(0.0, 0.0, -0.13), false)
	for sz in [-5.2, -1.6]:
		_cyl_mesh(root, "PosteToldo", Vector3(6.5, 1.31, sz), 0.035, 2.62, metal)

	# Placa da farmácia.
	var sign_mat := _mat(Color(0.08, 0.13, 0.09), 0.88)
	_box_mesh(root, "PlacaFarmacia", Vector3(7.28, 2.45, -3.4), Vector3(0.1, 0.5, 1.9), sign_mat, Vector3.ZERO, false)
	var label := Label3D.new()
	label.name = "TextoFarmacia"
	label.text = "FARMÁCIA"
	label.font_size = 72
	label.pixel_size = 0.0042
	label.outline_size = 8
	label.modulate = Color(0.55, 1.0, 0.64)
	label.outline_modulate = Color(0.02, 0.03, 0.02)
	label.position = Vector3(7.21, 2.45, -3.4)
	label.rotation.y = -PI * 0.5
	root.add_child(label)

	# Prateleiras na parede do fundo.
	for i in 3:
		var sz := -4.55 + float(i) * 1.15
		_static_box("EstanteFarmacia", Vector3(9.36, 1.1, sz), Vector3(0.42, 2.0, 0.92), shelf_mat)
		for level in 4:
			var y := 0.28 + float(level) * 0.52
			_box_mesh(root, "Prateleira", Vector3(9.13, y, sz), Vector3(0.12, 0.04, 0.86), shelf_mat, Vector3.ZERO, false)
			for b in 3:
				var bz := sz - 0.3 + float(b) * 0.3
				var bottle := _cyl_mesh(root, "Remedio", Vector3(9.09, y + 0.11, bz), 0.045, 0.19, _mat(Color(0.55, 0.5, 0.36), 0.5) if b % 2 == 0 else _mat(Color(0.34, 0.42, 0.3), 0.45))
				bottle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Caixas de remédio caídas.
		_box_mesh(root, "CaixaRemedio", Vector3(9.02, 0.24, sz + 0.22), Vector3(0.14, 0.06, 0.2), paper_mat, Vector3(0.0, 0.3, 0.0), false)

	# Balcão e caixa registradora.
	_static_box("BalcaoFarmacia", Vector3(8.45, 0.72, -4.3), Vector3(0.62, 1.05, 1.45), shelf_mat)
	_box_mesh(root, "TampoBalcao", Vector3(8.42, 1.27, -4.3), Vector3(0.72, 0.08, 1.55), _mat(Color(0.14, 0.13, 0.11), 0.6))
	_box_mesh(root, "Registradora", Vector3(8.52, 1.45, -4.65), Vector3(0.34, 0.3, 0.42), metal)
	_box_mesh(root, "VisorRegistradora", Vector3(8.34, 1.5, -4.55), Vector3(0.03, 0.16, 0.28), mat_glass_lit, Vector3.ZERO, false)
	# Dinheiro e papéis espalhados.
	for i in 5:
		_box_mesh(root, "Papel", Vector3(8.3 + _rng.randf_range(-0.1, 0.1), 0.22, -4.1 + float(i) * 0.24), Vector3(0.22, 0.008, 0.3), paper_mat, Vector3(0.0, _rng.randf_range(0.0, TAU), 0.0), false)
	# Mancha de sangue no piso.
	_box_mesh(root, "Sangue", Vector3(8.9, 0.215, -2.0), Vector3(0.75, 0.008, 0.5), blood, Vector3(0.0, 0.4, 0.0), false)

	# Luz fluorescente fria e piscante.
	_box_mesh(root, "LuminariaFarmacia", Vector3(8.5, 3.0, -3.4), Vector3(0.3, 0.06, 2.2), mat_glass_lit, Vector3.ZERO, false)
	interior_light = OmniLight3D.new()
	interior_light.name = "LuzFarmacia"
	interior_light.position = Vector3(8.45, 2.82, -3.4)
	interior_light.light_color = Color(0.62, 0.92, 0.72)
	interior_light.light_energy = 1.35
	interior_light.omni_range = 5.4
	interior_light.omni_attenuation = 1.5
	interior_light.shadow_enabled = false
	root.add_child(interior_light)

	# Entulho na entrada e uma cadeira caída.
	_spawn_model("cadeira.glb", Vector3(8.0, 0.2, -2.1), 1.2, 1.0, root, Vector3(0.0, 0.0, 1.5))
	for i in 4:
		_box_mesh(root, "EntulhoFarmacia", Vector3(7.6 + _rng.randf_range(-0.15, 0.3), 0.2, -5.0 + _rng.randf_range(0.0, 0.5)), Vector3(_rng.randf_range(0.1, 0.3), _rng.randf_range(0.06, 0.2), _rng.randf_range(0.1, 0.32)), wall, Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf_range(0.0, TAU), _rng.randf_range(-0.3, 0.3)), false)

func _add_street_clutter() -> void:
	# Lixeiras grandes encostadas nas fachadas.
	var dumpsters := [
		Vector3(-7.35, 0.16, 2.2), Vector3(7.3, 0.16, -10.5),
		Vector3(-7.3, 0.16, -25.5), Vector3(7.35, 0.16, -45.0),
	]
	for dp: Vector3 in dumpsters:
		var dump := Node3D.new()
		dump.name = _unique("LixeiraGrande")
		dump.position = dp
		dump.rotation.y = PI * 0.5 if dp.x < 0 else -PI * 0.5
		add_child(dump)
		_spawn_model("lixeira.glb", Vector3.ZERO, 0.0, 1.0, dump)
		_add_box_collision(dump, Vector3(2.1, 1.5, 1.3), Vector3(0.0, 0.75, 0.0))
		# Sacos de lixo ao lado.
		for k in 3:
			_spawn_model("sacolixo.glb", dp + Vector3(_rng.randf_range(-0.8, 0.8), 0.0, _rng.randf_range(0.9, 1.6)), _rng.randf_range(0.0, TAU), _rng.randf_range(0.7, 1.0))

	# Mesas e cadeiras de um café abandonado.
	var table_pos := Vector3(-7.7, 0.16, -5.4)
	_spawn_model("mesa.glb", table_pos, -PI * 0.5, 1.0)
	for k in 3:
		var chair: Node3D = _spawn_model("cadeira.glb", table_pos + Vector3(_rng.randf_range(-0.9, 0.2), 0.0, _rng.randf_range(-0.8, 0.8)), _rng.randf_range(0.0, TAU), 1.0)
		if chair and k == 2:
			chair.rotation.z = PI * 0.5
			chair.position.y += 0.28
	# Outra mesa do outro lado da rua.
	_spawn_model("mesa.glb", Vector3(7.8, 0.16, -18.2), PI * 0.5 + 0.2, 1.0)
	_spawn_model("cadeira.glb", Vector3(7.1, 0.16, -18.8), 0.5, 1.0)

	# Pneus velhos, cones e restos.
	var tires := [
		Vector3(-6.9, 0.16, -12.0), Vector3(6.9, 0.16, -22.6),
		Vector3(-6.6, 0.16, -41.0), Vector3(3.4, 0.0, -52.0),
		Vector3(-3.0, 0.0, -60.0), Vector3(7.2, 0.16, 5.5),
	]
	for tp: Vector3 in tires:
		var tire: Node3D = _spawn_model("pneu.glb", tp, _rng.randf_range(0.0, TAU), 1.0)
		if tire and _rng.randf() < 0.5:
			tire.rotation.z = PI * 0.5
			tire.position.y += 0.28
	for i in 3:
		_spawn_model("cone.glb", Vector3(1.1 + i * 0.7, 0.01, -61.0 + i * 0.4), _rng.randf_range(0.0, TAU), 1.0)
	for i in 3:
		_spawn_model("caveira.glb", Vector3(_rng.randf_range(6.8, 9.0), 0.05, _rng.randf_range(-35.0, -27.0)), _rng.randf_range(0.0, TAU), _rng.randf_range(0.9, 1.1), null, Vector3(0.0, 0.0, 1.2))
	# Sacos de lixo soltos.
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		_spawn_model("sacolixo.glb", Vector3(side * _rng.randf_range(6.8, 8.8), 0.16, _rng.randf_range(-50.0, 8.0)), _rng.randf_range(0.0, TAU), _rng.randf_range(0.8, 1.1))

func _add_lamp(pos: Vector3, side: float, add_light: bool) -> void:
	_cyl_mesh(self, "Poste", pos + Vector3(0.0, 3.15, 0.0), 0.09, 6.3, mat_metal_dark)
	_beam_between(self, "Bracolampada", pos + Vector3(0.0, 6.1, 0.0), pos + Vector3(-side * 1.3, 5.8, 0.0), 0.06, mat_metal_dark)
	var head := _box_mesh(self, "Luminaria", pos + Vector3(-side * 1.45, 5.72, 0.0), Vector3(0.48, 0.16, 0.28), mat_metal_dark)
	head.rotation.z = side * 0.12
	_box_mesh(self, "LuzLampada", pos + Vector3(-side * 1.46, 5.63, 0.0), Vector3(0.34, 0.025, 0.18), mat_glass_lit, Vector3.ZERO, false)
	if add_light:
		var light := OmniLight3D.new()
		light.position = pos + Vector3(-side * 1.45, 5.35, 0.0)
		light.light_color = Color(1.0, 0.54, 0.23)
		light.light_energy = 0.55
		light.omni_range = 7.0
		light.shadow_enabled = false
		add_child(light)

func _add_wire(a: Vector3, b: Vector3, sag_steps: int) -> void:
	var prev := a
	for i in range(1, sag_steps + 1):
		var t := float(i) / float(sag_steps)
		var p := a.lerp(b, t)
		p.y -= sin(t * PI) * 0.6
		_beam_between(self, "Fio", prev, p, 0.012, mat_metal_dark)
		prev = p

# ---------------------------------------------------------------------------
# Vegetação
# ---------------------------------------------------------------------------

func _build_vegetation() -> void:
	# Árvores crescendo na calçada, na rua e até dentro de um carro.
	_add_tree(Vector3(-8.5, 0.16, -16.0), 1.05)
	_add_tree(Vector3(8.6, 0.16, -20.0), 0.92)
	_add_tree(Vector3(-8.3, 0.16, -38.0), 1.18)
	_add_tree(Vector3(0.8, 0.0, -31.0), 1.22)
	_add_tree(Vector3(-8.2, 0.16, -52.0), 0.88)
	_add_tree(Vector3(8.5, 0.16, 1.0), 0.82)
	_add_tree(Vector3(2.75, 0.9, -37.0), 0.52)
	_add_tree(Vector3(-2.3, 0.75, 3.0), 0.48)

	_vegetation_root = Node3D.new()
	_vegetation_root.name = "VegetacaoCC0"
	add_child(_vegetation_root)
	imported_vegetation_count = _scatter_imported_vegetation()

	# Tufos procedurais extras preenchem os cantos e servem de fallback caso
	# os recursos importados ainda não estejam disponíveis na primeira execução.
	if imported_vegetation_count == 0:
		_scatter_grass(980)
		_scatter_bushes(72)
	_scatter_rubble(120)
	# Manchas de hera no asfalto: discretas quando já há vegetação importada.
	if imported_vegetation_count == 0:
		for i in 26:
			var x := _rng.randf_range(-9.4, 9.4)
			var z := _rng.randf_range(-62.0, 16.0)
			var y := _ground_height(x) + 0.02
			_sphere_mesh(self, "Hera", Vector3(x, y, z), _rng.randf_range(0.28, 0.75), mat_bush, Vector3(1.0, 0.08, _rng.randf_range(0.7, 1.3)))

# ---------------------------------------------------------------------------
# Vegetação importada (Poly Haven · CC0)
# ---------------------------------------------------------------------------

func _scatter_imported_vegetation() -> int:
	var total := 0
	total += _scatter_vegetation_asset(
		"grass_bermuda_01", 1500, 0.10, 0.22,
		Color(0.84, 0.98, 0.7), 0.1, 0.34,
		"grass", false, 42.0
	)
	total += _scatter_vegetation_asset(
		"weed_plant_02", 130, 0.18, 0.4,
		Color(0.72, 0.86, 0.5), 0.08, 0.3,
		"weed", false, 52.0
	)
	total += _scatter_vegetation_asset(
		"fern_02", 44, 0.26, 0.48,
		Color(0.72, 0.9, 0.62), 0.07, 0.42,
		"edge", true, 60.0
	)
	total += _scatter_vegetation_asset(
		"shrub_03", 70, 0.45, 0.95,
		Color(0.8, 0.94, 0.68), 0.06, 0.44,
		"edge", true, 66.0
	)
	return total

func _scatter_vegetation_asset(asset_id: String, count: int, height_min: float, height_max: float, tint: Color, wind: float, translucency: float, spot_kind: String, shadows: bool, view_distance: float) -> int:
	var mesh := _load_vegetation_mesh(asset_id)
	if mesh == null:
		return 0
	var aabb := mesh.get_aabb()
	var material := _make_vegetation_material(asset_id, tint, maxf(aabb.size.y, 0.02), wind, translucency)
	if material == null:
		return 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		var p := _pick_vegetation_spot(spot_kind)
		var target_height := _rng.randf_range(height_min, height_max)
		var sy := target_height / maxf(aabb.size.y, 0.001)
		var s := sy * _rng.randf_range(0.9, 1.1)
		if spot_kind == "edge":
			s *= 0.78
		var yaw := _rng.randf_range(0.0, TAU)
		var inst_basis := Basis(Vector3.UP, yaw).scaled(Vector3(s, sy, s))
		var base_y := _ground_height(p.x) + 0.006 - aabb.position.y * sy
		mm.set_instance_transform(i, Transform3D(inst_basis, Vector3(p.x, base_y, p.z)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = _unique("Vegetacao_" + asset_id)
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = view_distance
	mmi.visibility_range_end_margin = 6.0
	mmi.extra_cull_margin = 1.0
	_vegetation_root.add_child(mmi)
	return count

func _load_vegetation_mesh(asset_id: String) -> ArrayMesh:
	var path := "res://assets/vegetacao/%s/%s_1k.gltf" % [asset_id, asset_id]
	if not ResourceLoader.exists(path):
		push_warning("Vegetação CC0 ausente: " + path)
		return null
	var packed: PackedScene = load(path)
	if packed == null:
		return null
	var root: Node = packed.instantiate()
	# O glTF do Poly Haven traz uma planta dividida em vários MeshInstance3D.
	# Sem juntar as partes, cada folha/galho virava uma "planta" solta e
	# gigante. Mergemos tudo num único ArrayMesh preservando as UVs.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var found := false
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		for si in mi.mesh.get_surface_count():
			st.append_from(mi.mesh, si, xf)
			found = true
	root.free()
	if not found:
		return null
	return st.commit()

func _make_vegetation_material(asset_id: String, tint: Color, local_height: float, wind: float, translucency: float) -> ShaderMaterial:
	var dir := "res://assets/vegetacao/%s/textures/" % asset_id
	var diffuse_path := dir + asset_id + "_diff_1k.jpg"
	var alpha_path := dir + asset_id + "_alpha_1k.png"
	var normal_path := dir + asset_id + "_nor_gl_1k.jpg"
	var arm_path := dir + asset_id + "_arm_1k.jpg"
	if not (ResourceLoader.exists(diffuse_path) and ResourceLoader.exists(alpha_path) and ResourceLoader.exists(normal_path) and ResourceLoader.exists(arm_path)):
		push_warning("Texturas PBR ausentes para " + asset_id)
		return null
	var diffuse: Texture2D = load(diffuse_path)
	var alpha: Texture2D = load(alpha_path)
	var normal: Texture2D = load(normal_path)
	var arm: Texture2D = load(arm_path)
	if diffuse == null or alpha == null or normal == null or arm == null:
		return null
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/vegetation.gdshader")
	mat.set_shader_parameter("albedo_tex", diffuse)
	mat.set_shader_parameter("alpha_tex", alpha)
	mat.set_shader_parameter("normal_tex", normal)
	mat.set_shader_parameter("arm_tex", arm)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("alpha_cutoff", 0.38)
	mat.set_shader_parameter("wind_strength", wind)
	mat.set_shader_parameter("wind_speed", _rng.randf_range(1.02, 1.32))
	mat.set_shader_parameter("local_max_height", local_height)
	mat.set_shader_parameter("translucency", translucency)
	mat.set_shader_parameter("roughness_scale", 1.0)
	return mat

func _pick_vegetation_spot(kind: String) -> Vector3:
	var x := 0.0
	var z := _rng.randf_range(-63.0, 17.0)
	match kind:
		"grass":
			x = _rng.randf_range(-9.45, 9.45)
			if abs(x) < 5.7 and _rng.randf() < 0.42:
				# Cresce nas emendas e rachaduras centrais do asfalto.
				x = _rng.randf_range(-2.4, 2.4)
			elif abs(x) > 5.5:
				x += sign(x) * _rng.randf_range(0.0, 0.5)
		"weed":
			x = _rng.randf_range(-9.4, 9.4)
			if abs(x) < 4.6 and _rng.randf() < 0.68:
				x = sign(x) * _rng.randf_range(4.8, 9.3)
		_:
			x = sign(_rng.randf_range(-1.0, 1.0)) * _rng.randf_range(6.1, 9.45)
			if _rng.randf() < 0.06:
				x = _rng.randf_range(-5.5, 5.5)
	x = clampf(x, -9.45, 9.45)
	return Vector3(x, 0.0, z)

func _add_tree(pos: Vector3, tree_scale: float) -> void:
	var root := Node3D.new()
	root.name = _unique("Arvore")
	root.position = pos
	root.rotation.y = _rng.randf_range(0.0, TAU)
	root.scale = Vector3.ONE * tree_scale * 1.18
	add_child(root)

	var model := _spawn_model("arvore.glb", Vector3.ZERO, 0.0, 1.0, root)
	if model:
		# Folhagem é alpha cutout: garante recorte e duas faces no import glTF.
		for node in model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null:
				continue
			for si in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(si)
				if mat is StandardMaterial3D and (mat as StandardMaterial3D).resource_name == "Folhas":
					var std := mat as StandardMaterial3D
					std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					std.alpha_scissor_threshold = 0.34
					std.cull_mode = BaseMaterial3D.CULL_DISABLED
					std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if model == null:
		_beam_between(root, "Tronco", Vector3.ZERO, Vector3(0.2, 2.4, 0.1), 0.28, mat_bark)
		_sphere_mesh(root, "Copa", Vector3(0.0, 4.8, 0.0), 1.3, mat_foliage, Vector3(1.0, 0.8, 1.0))

	var body := StaticBody3D.new()
	body.name = _unique("TroncoColisao")
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3(0.0, 1.8, 0.0)
	root.add_child(body)
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.3
	shape.height = 3.6
	col.shape = shape
	body.add_child(col)

func _make_grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var angle := TAU * float(i) / 4.0
		var right := Vector3(cos(angle), 0.0, sin(angle)) * 0.04
		var height := 0.52 + 0.16 * float(i % 2)
		var lean := Vector3(cos(angle + 1.7), 0.0, sin(angle + 1.7)) * 0.07
		var a := -right
		var b := right
		var c := lean + Vector3(0.0, height, 0.0)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(b)
		st.set_uv(Vector2(0.5, 1.0))
		st.add_vertex(c)
	st.generate_normals()
	return st.commit()

func _scatter_grass(count: int) -> void:
	var blade := _make_grass_mesh()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = blade
	multimesh.instance_count = count
	var placed := 0
	var attempts := 0
	while placed < count and attempts < count * 6:
		attempts += 1
		var x := _rng.randf_range(-9.5, 9.5)
		var z := _rng.randf_range(-64.0, 17.0)
		if abs(x) < 4.6 and _rng.randf() < 0.8:
			continue
		var y := _ground_height(x)
		var s := _rng.randf_range(0.55, 1.5)
		var blade_basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * _rng.randf_range(0.85, 1.35), s))
		multimesh.set_instance_transform(placed, Transform3D(blade_basis, Vector3(x, y + 0.01, z)))
		placed += 1
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Mato"
	mmi.multimesh = multimesh
	mmi.material_override = mat_grass
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _scatter_bushes(count: int) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 7
	mesh.rings = 4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		var x := _rng.randf_range(-9.4, 9.4)
		var z := _rng.randf_range(-63.0, 16.0)
		if abs(x) < 5.8:
			x = sign(x) * _rng.randf_range(5.9, 9.4)
		var y := _ground_height(x)
		var s := _rng.randf_range(0.25, 0.66)
		var bush_basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3(s * _rng.randf_range(0.8, 1.5), s * _rng.randf_range(0.6, 1.35), s * _rng.randf_range(0.8, 1.4)))
		mm.set_instance_transform(i, Transform3D(bush_basis, Vector3(x, y + s * 0.42, z)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Arbustos"
	mmi.multimesh = mm
	mmi.material_override = mat_bush
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

func _scatter_rubble(count: int) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.35
	mesh.height = 0.7
	mesh.radial_segments = 5
	mesh.rings = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count:
		var x := _rng.randf_range(-9.4, 9.4)
		var z := _rng.randf_range(-63.0, 16.0)
		if abs(x) < 4.0 and _rng.randf() < 0.7:
			x = sign(x) * _rng.randf_range(4.2, 9.4)
		var y := _ground_height(x)
		var s := _rng.randf_range(0.18, 0.72)
		var rock_basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)) * Basis(Vector3.RIGHT, _rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * _rng.randf_range(0.4, 0.9), s * _rng.randf_range(0.7, 1.3)))
		mm.set_instance_transform(i, Transform3D(rock_basis, Vector3(x, y + 0.08 * s, z)))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Pedras"
	mmi.multimesh = mm
	mmi.material_override = mat_rubble
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

# ---------------------------------------------------------------------------
# Checkpoint de quarentena
# ---------------------------------------------------------------------------

func _build_checkpoint() -> void:
	var fence_z := -66.0
	# Cerca de arame nas laterais, com um portão central entreaberto.
	for side: int in [-1, 1]:
		var center := Vector3(side * 6.6, 2.4, fence_z)
		_box_mesh(self, "PosteCerca", center + Vector3(side * -5.3, 0.0, 0.0), Vector3(0.12, 4.8, 0.12), mat_metal_dark)
		_box_mesh(self, "PosteCerca", center + Vector3(side * 4.4, 0.0, 0.0), Vector3(0.12, 4.8, 0.12), mat_metal_dark)
		_box_mesh(self, "TravessaCerca", center + Vector3(0.0, 2.25, 0.0), Vector3(10.0, 0.08, 0.08), mat_metal_dark)
		var fence := MeshInstance3D.new()
		fence.name = _unique("Cerca")
		var quad := QuadMesh.new()
		quad.size = Vector2(9.7, 4.5)
		fence.mesh = quad
		fence.position = center
		var chain := ShaderMaterial.new()
		chain.shader = load("res://shaders/chainlink.gdshader")
		chain.set_shader_parameter("density", Vector2(30.0, 7.5))
		fence.material_override = chain
		fence.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fence)

	# Estrutura do portão.
	var gate_left := Vector3(-2.0, 2.4, fence_z)
	var gate_right := Vector3(2.0, 2.4, fence_z)
	_box_mesh(self, "Portal", gate_left + Vector3(0.0, 2.4, 0.0), Vector3(0.18, 5.0, 0.18), mat_metal_dark)
	_box_mesh(self, "Portal", gate_right + Vector3(0.0, 2.4, 0.0), Vector3(0.18, 5.0, 0.18), mat_metal_dark)
	_box_mesh(self, "PortalTopo", Vector3(0.0, 4.85, fence_z), Vector3(4.3, 0.2, 0.2), mat_metal_dark)
	# Portão de grades aberto, virado para dentro.
	var gate_root := Node3D.new()
	gate_root.name = "Portao"
	gate_root.position = gate_left + Vector3(0.0, 0.0, 0.0)
	gate_root.rotation.y = -0.85
	add_child(gate_root)
	for i in 5:
		_box_mesh(gate_root, "Grade", Vector3(float(i) * 0.85, 2.1, 0.0), Vector3(0.07, 3.8, 0.07), mat_metal_dark)
	_box_mesh(gate_root, "Travessa", Vector3(1.7, 0.4, 0.0), Vector3(3.5, 0.08, 0.08), mat_metal_dark)
	_box_mesh(gate_root, "Travessa", Vector3(1.7, 3.8, 0.0), Vector3(3.5, 0.08, 0.08), mat_metal_dark)

	# Placa de quarentena e barreira.
	_box_mesh(self, "PlacaQuarentena", Vector3(0.0, 5.3, fence_z + 0.15), Vector3(4.5, 1.0, 0.12), mat_metal_dark)
	var label := Label3D.new()
	label.text = "ZONA DE QUARENTENA"
	label.font_size = 74
	label.pixel_size = 0.0058
	label.outline_size = 12
	label.modulate = Color(0.92, 0.73, 0.35)
	label.outline_modulate = Color(0.03, 0.02, 0.015)
	label.position = Vector3(0.0, 5.3, fence_z + 0.23)
	add_child(label)
	var label2 := Label3D.new()
	label2.text = "NÃO CRUZE A CERCA"
	label2.font_size = 38
	label2.pixel_size = 0.005
	label2.outline_size = 8
	label2.modulate = Color(0.68, 0.22, 0.12)
	label2.position = Vector3(0.0, 4.65, fence_z + 0.23)
	add_child(label2)

	# Barreiras de concreto criando um funil antes do portão.
	for side: int in [-1, 1]:
		var bx := side * 3.2
		var barrier := _static_box("Barreira", Vector3(bx, 0.48, -57.5), Vector3(2.8, 0.95, 0.72), mat_concrete, Vector3(0.0, side * 0.17, 0.0))
		_box_mesh(barrier, "Faixa", Vector3(0.0, 0.22, 0.37), Vector3(2.4, 0.18, 0.02), mat_warning, Vector3.ZERO, false)
		_box_mesh(barrier, "Faixa", Vector3(0.0, -0.18, 0.37), Vector3(2.4, 0.18, 0.02), mat_warning, Vector3.ZERO, false)

	# Sacos de areia e tenda militar.
	var sandbag_body := StaticBody3D.new()
	sandbag_body.name = "SacosAreia"
	sandbag_body.collision_layer = 1
	sandbag_body.position = Vector3(-6.6, 0.0, -58.7)
	add_child(sandbag_body)
	for row in 3:
		for i in 4:
			_sphere_mesh(sandbag_body, "Saco", Vector3(-0.75 + float(i) * 0.5, 0.17 + float(row) * 0.22, 0.0), 0.25, mat_sandbag, Vector3(1.0, 0.48, 1.5))
	var sand_col := CollisionShape3D.new()
	var sand_shape := BoxShape3D.new()
	sand_shape.size = Vector3(2.3, 0.8, 0.7)
	sand_col.shape = sand_shape
	sand_col.position = Vector3(0.0, 0.4, 0.0)
	sandbag_body.add_child(sand_col)

	var tent := Node3D.new()
	tent.name = "Tenda"
	tent.position = Vector3(-7.5, 0.0, -63.0)
	add_child(tent)
	_box_mesh(tent, "Lona", Vector3(0.0, 1.05, 0.0), Vector3(3.1, 1.8, 3.8), mat_canvas)
	_box_mesh(tent, "LonaTopo", Vector3(0.0, 2.0, 0.0), Vector3(3.3, 0.12, 4.0), mat_canvas, Vector3(0.0, 0.0, 0.1))
	_box_mesh(tent, "PortaTenda", Vector3(1.58, 0.85, 0.0), Vector3(0.04, 1.6, 1.2), mat_door)

	# Marcador de extração: feixe verde e fumaceira.
	var beam_mat := ShaderMaterial.new()
	beam_mat.shader = load("res://shaders/godray.gdshader")
	beam_mat.set_shader_parameter("ray_color", Color(0.19, 1.0, 0.48))
	beam_mat.set_shader_parameter("intensity", 0.2)
	var beam := MeshInstance3D.new()
	beam.name = "FeixeExtracao"
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.15
	cylinder.bottom_radius = 0.7
	cylinder.height = 8.0
	cylinder.radial_segments = 12
	beam.mesh = cylinder
	beam.material_override = beam_mat
	beam.position = Vector3(0.0, 4.0, -62.5)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	var glow := OmniLight3D.new()
	glow.name = "LuzExtracao"
	glow.position = Vector3(0.0, 1.6, -62.5)
	glow.light_color = Color(0.16, 1.0, 0.45)
	glow.light_energy = 2.0
	glow.omni_range = 7.5
	glow.shadow_enabled = false
	add_child(glow)
	var ring := _cyl_mesh(self, "AnelExtracao", Vector3(0.0, 0.03, -62.5), 1.6, 0.02, mat_neon, Vector3.ZERO, 1.58)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Faíscas verdes de sinalização.
	var particles := GPUParticles3D.new()
	particles.amount = 50
	particles.lifetime = 3.5
	particles.preprocess = 2.0
	particles.emitting = true
	particles.position = Vector3(0.0, 0.3, -62.5)
	particles.visibility_aabb = AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 9.0, 6.0))
	add_child(particles)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.5
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 18.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.75
	pm.gravity = Vector3(0.0, 0.35, 0.0)
	pm.scale_min = 0.3
	pm.scale_max = 1.0
	pm.color = Color(0.26, 1.0, 0.46, 0.65)
	particles.process_material = pm
	var spark := SphereMesh.new()
	spark.radius = 0.035
	spark.height = 0.07
	spark.radial_segments = 5
	spark.rings = 3
	var spark_mat := StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.albedo_color = Color(0.3, 1.0, 0.5, 0.75)
	spark_mat.emission_enabled = true
	spark_mat.emission = Color(0.15, 1.0, 0.4)
	spark_mat.emission_energy_multiplier = 1.5
	spark.material = spark_mat
	particles.draw_pass_1 = spark

func _spawn_pickups() -> void:
	var spots := [
		[Pickup.Kind.BOTTLE, Vector3(-5.35, 0.18, 7.1)],
		[Pickup.Kind.BOTTLE, Vector3(4.7, 0.03, -3.2)],
		[Pickup.Kind.BRICK, Vector3(-4.2, 0.03, -9.9)],
		[Pickup.Kind.BOTTLE, Vector3(2.4, 0.03, -17.2)],
		[Pickup.Kind.BRICK, Vector3(-5.6, 0.03, -26.6)],
		[Pickup.Kind.BOTTLE, Vector3(5.9, 0.18, -39.5)],
		[Pickup.Kind.BOTTLE, Vector3(-2.0, 0.03, -46.0)],
		[Pickup.Kind.BRICK, Vector3(3.7, 0.03, -50.8)],
		[Pickup.Kind.BOTTLE, Vector3(0.4, 0.03, -58.2)],
		[Pickup.Kind.BOTTLE, Vector3(-8.8, 0.18, -21.0)],
		[Pickup.Kind.BOTTLE, Vector3(8.55, 0.24, -2.9)],
		[Pickup.Kind.BRICK, Vector3(8.35, 1.32, -4.1)],
	]
	for entry: Array in spots:
		var kind: int = entry[0]
		var p: Vector3 = entry[1]
		var pickup := Pickup.create(kind, p, audio)
		add_child(pickup)

# ---------------------------------------------------------------------------
# Navegação e rotas
# ---------------------------------------------------------------------------

func _build_navigation() -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Navegacao"
	add_child(nav_region)

	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.42
	nav_mesh.agent_height = 1.75
	nav_mesh.agent_max_climb = 0.35
	nav_mesh.agent_max_slope = 45.0
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.2
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_collision_mask = 1
	nav_mesh.filter_walkable_low_height_spans = true

	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nav_mesh, source, self)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	if nav_mesh.get_polygon_count() == 0:
		# Fallback: corredor principal, caso o bake não encontre geometria.
		nav_mesh.vertices = PackedVector3Array([
			Vector3(-9.2, 0.05, 17.0),
			Vector3(9.2, 0.05, 17.0),
			Vector3(9.2, 0.05, -63.0),
			Vector3(-9.2, 0.05, -63.0),
		])
		nav_mesh.add_polygon(PackedInt32Array([0, 1, 2, 3]))
	nav_region.navigation_mesh = nav_mesh

func _define_enemy_routes() -> void:
	enemy_spawns = [
		{
			"name": "Infectado · Vigia",
			"pos": Vector3(-2.6, 0.1, -4.8),
			"patrol": PackedVector3Array([
				Vector3(-3.2, 0.1, -3.0),
				Vector3(2.8, 0.1, -5.8),
				Vector3(0.2, 0.1, -12.5),
				Vector3(-4.7, 0.1, -8.5),
			]),
		},
		{
			"name": "Infectado · Faminto",
			"pos": Vector3(4.4, 0.1, -18.0),
			"patrol": PackedVector3Array([
				Vector3(4.8, 0.1, -15.0),
				Vector3(-2.5, 0.1, -17.0),
				Vector3(-4.5, 0.1, -24.0),
				Vector3(3.4, 0.1, -26.0),
			]),
		},
		{
			"name": "Infectado · Cego",
			"pos": Vector3(-3.8, 0.1, -33.0),
			"patrol": PackedVector3Array([
				Vector3(-4.8, 0.1, -28.5),
				Vector3(2.3, 0.1, -32.0),
				Vector3(4.8, 0.1, -39.0),
				Vector3(-1.0, 0.1, -41.5),
			]),
		},
		{
			"name": "Infectado · Sentinela",
			"pos": Vector3(2.0, 0.1, -47.0),
			"patrol": PackedVector3Array([
				Vector3(2.5, 0.1, -44.0),
				Vector3(-3.2, 0.1, -48.5),
				Vector3(-1.0, 0.1, -56.0),
				Vector3(5.2, 0.1, -55.0),
			]),
		},
	]

func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	if neon_light and is_instance_valid(neon_light):
		neon_light.light_energy = 1.1 + sin(t * 17.0) * 0.09 + (0.22 if fmod(t, 3.7) < 0.08 else 0.0)
	if interior_light and is_instance_valid(interior_light):
		var flicker := sin(t * 41.0) * 0.06 + sin(t * 7.3) * 0.04
		if fmod(t, 6.1) < 0.16:
			flicker -= 0.85
		interior_light.light_energy = 1.3 + flicker
