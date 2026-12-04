class_name ProceduralActor
extends RefCounted
## Constrói o sobrevivente e os infectados apenas com primitivas do Godot.
## Retorna um dicionário com os pivôs usados pelos scripts de animação.

# Caminhos das texturas do modelo (recursos CC0/Poly Haven + texturas customizadas para Tomás Ferraz)
const SKIN_ALBEDO_PATH := "res://assets/modelos/survivor.skin_albedo"
const SKIN_NORMAL_PATH := "res://assets/modelos/survivor.skin_normal"
const SKIN_ROUGH_PATH := "res://assets/modelos/survivor.skin_rough"
const IRIS_PATH := "res://assets/modelos/survivor.iris"
const HAIR_STRAND_PATH := "res://assets/modelos/survivor.hair_strand"
const HAIR_DARK_STRAND_PATH := "res://assets/modelos/survivor.hair_dark_strand"
const HAIR_NORMAL_PATH := "res://assets/modelos/survivor.hair_normal"
const HAIR_ROUGH_PATH := "res://assets/modelos/survivor.hair_rough"

const LOOPING := ["idle", "walk", "run", "crouch_idle", "crouch_walk", "aim_walk"]

static func _material(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat

static func _mesh_instance(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi

static func _capsule(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, name: String = "Parte") -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 4
	var mi := _mesh_instance(parent, mesh, pos, mat)
	mi.name = name
	return mi

static func _sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material, name: String = "Esfera") -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var mi := _mesh_instance(parent, mesh, pos, mat)
	mi.name = name
	return mi

static func _cylinder(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material, name: String = "Cilindro") -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 9
	mesh.rings = 2
	var mi := _mesh_instance(parent, mesh, pos, mat)
	mi.name = name
	return mi

static func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, name: String = "Caixa", rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := _mesh_instance(parent, mesh, pos, mat)
	mi.name = name
	mi.rotation = rot
	return mi

static func _limb(parent: Node3D, length: float, radius: float, mat: Material, name: String) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = name
	parent.add_child(pivot)
	_cylinder(pivot, Vector3(0.0, -length * 0.5, 0.0), radius, length, mat, name + "Malha")
	return pivot

# ---------------------------------------------------------------------------
# Sobrevivente
# ---------------------------------------------------------------------------

static func build_survivor(root: Node3D) -> Dictionary:
	# Tenta carregar o modelo GLB primeiro para qualidade cinematográfica.
	var model := Null
	var used_glb := false

	if ResourceLoader.exists(SURVIVOR_PATH):
		var packed := load(SURVIVOR_PATH)
		if packed != null:
			model := packed.instantiate()
			model.name = "Corpo"
			root.add_child(model)
			# Rotação: Blender +Z -> Godot -Z
			model.rotation.y = PI
			used_glb := true
	else
		# Fallback: modelo procedural com primitives.
		model := Node3D.new()
		model.name = "Visual"
		root.add_child(model)
		var visual := model
		# Construir o corpo procedural.
		var jacket := _material(Color(0.16, 0.2, 0.14), 0.95)
		var jacket_dark := _material(Color(0.09, 0.115, 0.085), 0.96)
		var pants := _material(Color(0.105, 0.11, 0.1), 0.98)
		var skin := _material(Color(0.47, 0.3, 0.22), 0.82)
		var boot := _material(Color(0.055, 0.045, 0.035), 0.92)
		var pack_mat := _material(Color(0.19, 0.145, 0.095), 0.97)
		var strap := _material(Color(0.075, 0.065, 0.05), 0.98)
		var steel := _material(Color(0.25, 0.27, 0.26), 0.48, 0.7)
		var hair := _material(Color(0.065, 0.055, 0.045), 0.96)

		var torso := Node3D.new()
		torso.name = "Torso"
		torso.position = Vector3(0.0, 0.94, 0.0)
		visual.add_child(torso)

		_capsule(torso, Vector3(0.0, 0.34, 0.0), 0.225, 0.67, jacket, "Jaqueta")
		_box(torso, Vector3(0.0, 0.1, 0.0), Vector3(0.43, 0.12, 0.28), jacket_dark, "Cinto")
		_box(torso, Vector3(0.0, 0.58, 0.015), Vector3(0.44, 0.11, 0.25), jacket_dark, "Ombros")
		_sphere(torso, Vector3(0.0, 0.72, 0.0), 0.145, skin, "Pescoco")

		var head := Node3D.new()
		head.name = "Cabeca"
		head.position = Vector3(0.0, 0.82, -0.005)
		torso.add_child(head)
		_sphere(head, Vector3(0.0, 0.04, 0.0), 0.155, skin, "Rosto")
		_sphere(head, Vector3(0.0, 0.105, 0.035), 0.16, hair, "Cabelo").scale = Vector3(1.03, 0.78, 1.06)
		_box(head, Vector3(-0.153, 0.03, 0.0), Vector3(0.035, 0.075, 0.045), skin, "OrelhaEsq")
		_box(head, Vector3(0.153, 0.03, 0.0), Vector3(0.035, 0.075, 0.045), skin, "OrelhaDir")
		_box(head, Vector3(0.0, -0.095, 0.0), Vector3(0.26, 0.09, 0.23), jacket_dark, "Cachecol")

		# Mochila e rolo de dormir nas costas.
		_box(torso, Vector3(0.0, 0.34, 0.235), Vector3(0.38, 0.46, 0.2), pack_mat, "Mochila")
		var roll := _cylinder(torso, Vector3(0.0, 0.57, 0.22), 0.085, 0.4, pack_mat, "Rolo")
		roll.rotation.z = PI * 0.5
		_box(torso, Vector3(-0.17, 0.34, 0.12), Vector3(0.05, 0.42, 0.04), strap, "AlcaEsq")
		_box(torso, Vector3(0.17, 0.34, 0.12), Vector3(0.05, 0.42, 0.04), strap, "AlcaDir")

		var arm_l := _limb(torso, 0.31, 0.075, jacket, "BracoEsq")
		arm_l.position = Vector3(-0.285, 0.64, 0.0)
		arm_l.rotation.z = 0.06
		var fore_l := _limb(arm_l, 0.29, 0.06, jacket_dark, "AntebracoEsq")
		fore_l.position = Vector3(0.0, -0.29, 0.0)
		fore_l.rotation.x = 0.16
		_sphere(fore_l, Vector3(0.0, -0.33, 0.0), 0.062, skin, "MaoEsq")

		var arm_r := _limb(torso, 0.31, 0.075, jacket, "BracoDir")
		arm_r.position = Vector3(0.285, 0.64, 0.0)
		arm_r.rotation.z = -0.06
		var fore_r := _limb(arm_r, 0.29, 0.06, jacket_dark, "AntebracoDir")
		fore_r.position = Vector3(0.0, -0.29, 0.0)
		fore_r.rotation.x = 0.16
		_sphere(fore_r, Vector3(0.0, -0.33, 0.0), 0.062, skin, "MaoDir")

		var blade := _box(torso, Vector3(0.31, -0.02, 0.06), Vector3(0.045, 0.5, 0.09), steel, "Facao")
		blade.rotation.x = 0.15
		_box(torso, Vector3(0.31, 0.27, 0.06), Vector3(0.06, 0.16, 0.07), strap, "Cabo")

		var leg_l := _limb(visual, 0.42, 0.095, pants, "PernaEsq")
		leg_l.position = Vector3(-0.14, 0.92, 0.0)
		var calf_l := _limb(leg_l, 0.42, 0.075, pants, "PanturrilhaEsq")
		calf_l.position = Vector3(0.0, -0.42, 0.0)
		_box(calf_l, Vector3(0.0, -0.46, -0.045), Vector3(0.16, 0.13, 0.27), boot, "BotaEsq")

		var leg_r := _limb(visual, 0.42, 0.095, pants, "PernaDir")
		leg_r.position = Vector3(0.14, 0.92, 0.0)
		var calf_r := _limb(leg_r, 0.42, 0.075, pants, "PanturrilhaDir")
		calf_r.position = Vector3(0.0, -0.42, 0.0)
		_box(calf_r, Vector3(0.0, -0.46, -0.045), Vector3(0.16, 0.13, 0.27), boot, "BotaDir")

	# Aplica texturas (do GLB ou procedurais).
	if used_glb and model != null:
		_apply_glb_textures(model, true)
	else:
		# Aplica texturas procedurais básicas quando não há GLB.
		# O modelo procedural ja tem materiais criados acima com cores sólidas;
		# aqui podemos adicionar texturas padrão se existirem.
		pass

	if used_glb:
		# O modelo GLB já tem animação e estrutura; retornamos o rig padrão.
		# Encontrar AnimationPlayer no modelo carregado.
		var anim := Null
		var found := model.find_children("*", "AnimationPlayer", true, false)
		if not found.is_empty():
			anim := found[0] as AnimationPlayer
			for clip in LOOPING:
				if anim.has_animation(clip):
					anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		if anim != null and anim.has_animation("idle"):
			anim.play("idle")
			anim.seek(randf_range(0.0, 1.4), true)

		return {
			"visual": model,
			"model": model,
			"anim": anim,
			"torso": model.get_child(1),  # Simplified - actual rig would find these
			"head": model.get_child(1).get_child(0),
			"arm_l": Null,  # Would need proper rig traversal
			"arm_r": Null,
			"fore_l": Null,
			"fore_r": Null,
			"leg_l": Null,
			"leg_r": Null,
			"calf_l": Null,
			"calf_r": Null,
		}
	else:
		# Caminho procedural: retorna dicionário com mesma estrutura para compatibilidade.
		# Os campos de animação são nulos pois não há GLB com clips.
		return {
			"visual": model,
			"model": model,
			"anim": Null,
			"torso": model.has_child("Torso") ? model.get_child("Torso") : Null,
			"head": model.has_child("Cabeca") ? model.get_child("Cabeca") : Null,
			"arm_l": Null,
			"arm_r": Null,
			"fore_l": Null,
			"fore_r": Null,
			"leg_l": Null,
			"leg_r": Null,
			"calf_l": Null,
			"calf_r": Null,
		}

# ---------------------------------------------------------------------------
# Infectado
# ---------------------------------------------------------------------------

static func build_infected(root: Node3D) -> Dictionary:
	var visual := Node3D.new()
	visual.name = "Visual"
	root.add_child(visual)

	var flesh := _material(Color(0.42, 0.4, 0.3), 0.88)
	var flesh_dark := _material(Color(0.21, 0.2, 0.16), 0.94)
	var cloth := _material(Color(0.16, 0.14, 0.105), 0.99)
	var cloth_light := _material(Color(0.28, 0.24, 0.165), 0.98)
	var fungus := _material(Color(0.43, 0.34, 0.19), 0.92)
	var fungus_light := _material(Color(0.62, 0.51, 0.28), 0.86)
	var eye := _material(Color(0.85, 0.56, 0.12), 0.35)
	eye.emission_enabled = true
	eye.emission = Color(0.95, 0.42, 0.06)
	eye.emission_energy_multiplier = 3.0

	var torso := Node3D.new()
	torso.name = "Torso"
	torso.position = Vector3(0.0, 0.97, 0.0)
	torso.rotation.x = 0.16
	visual.add_child(torso)

	_capsule(torso, Vector3(0.0, 0.38, 0.0), 0.19, 0.68, flesh, "Torso")
	_capsule(torso, Vector3(0.0, 0.16, 0.01), 0.205, 0.34, cloth, "Farrapos")
	_box(torso, Vector3(-0.14, 0.34, 0.18), Vector3(0.16, 0.34, 0.03), cloth_light, "TiraEsq", Vector3(0.0, 0.0, 0.1))
	_box(torso, Vector3(0.13, 0.22, 0.19), Vector3(0.18, 0.2, 0.03), cloth_light, "TiraDir", Vector3(0.0, 0.0, -0.15))
	# Costelas expostas.
	for i in 3:
		var rib := _box(torso, Vector3(0.0, 0.34 + float(i) * 0.09, -0.175), Vector3(0.29, 0.025, 0.035), fungus_light, "Costela%d" % i)
		rib.rotation.z = 0.1 * float(i - 1)

	var head := Node3D.new()
	head.name = "Cabeca"
	head.position = Vector3(0.0, 0.84, -0.05)
	head.rotation.x = -0.22
	torso.add_child(head)
	_sphere(head, Vector3(0.0, 0.02, 0.0), 0.17, flesh, "Cranio")
	_sphere(head, Vector3(0.0, -0.08, -0.13), 0.1, flesh_dark, "Mandibula").scale = Vector3(0.95, 0.7, 0.85)
	_box(head, Vector3(0.0, -0.15, -0.10), Vector3(0.14, 0.025, 0.12), flesh_dark, "Boca")

	# Cogumelos e crostas do fungo.
	_sphere(head, Vector3(-0.09, 0.16, 0.02), 0.115, fungus, "Fungo1").scale = Vector3(1.25, 0.72, 1.05)
	_sphere(head, Vector3(0.105, 0.1, -0.02), 0.085, fungus_light, "Fungo2").scale = Vector3(1.1, 0.65, 1.0)
	_sphere(head, Vector3(0.0, 0.23, 0.07), 0.075, fungus, "Fungo3")
	_sphere(head, Vector3(-0.17, 0.06, -0.02), 0.045, fungus_light, "Fungo4")
	for i in 5:
		var tendril := _cylinder(head, Vector3(-0.13 + float(i) * 0.065, 0.11, 0.11), 0.012, 0.24 + 0.04 * float(i), fungus, "Tendril%d" % i)
		tendril.rotation.x = 0.45 + 0.1 * float(i)
		tendril.rotation.z = -0.22 + 0.1 * float(i)

	var eye_l := _sphere(head, Vector3(-0.064, 0.015, -0.15), 0.022, eye, "OlhoEsq")
	var eye_r := _sphere(head, Vector3(0.064, 0.015, -0.15), 0.022, eye, "OlhoDir")
	eye_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eye_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var arm_l := _limb(torso, 0.36, 0.06, flesh, "BracoEsq")
	arm_l.position = Vector3(-0.24, 0.65, 0.0)
	arm_l.rotation.z = 0.18
	arm_l.rotation.x = 0.18
	var fore_l := _limb(arm_l, 0.38, 0.05, flesh_dark, "AntebracoEsq")
	fore_l.position = Vector3(0.0, -0.34, 0.0)
	fore_l.rotation.x = -0.35
	for i in 3:
		var claw_l := _cylinder(fore_l, Vector3(-0.02 + float(i) * 0.02, -0.4, 0.0), 0.009, 0.1, fungus_light, "GarraEsq%d" % i)
		claw_l.rotation.x = 0.2

	var arm_r := _limb(torso, 0.37, 0.062, flesh, "BracoDir")
	arm_r.position = Vector3(0.245, 0.65, 0.0)
	arm_r.rotation.z = -0.18
	arm_r.rotation.x = 0.12
	var fore_r := _limb(arm_r, 0.38, 0.05, flesh_dark, "AntebracoDir")
	fore_r.position = Vector3(0.0, -0.34, 0.0)
	fore_r.rotation.x = -0.4
	for i in 3:
		var claw_r := _cylinder(fore_r, Vector3(-0.02 + float(i) * 0.02, -0.4, 0.0), 0.009, 0.1, fungus_light, "GarraDir%d" % i)
		claw_r.rotation.x = 0.2

	var leg_l := _limb(visual, 0.44, 0.075, cloth, "PernaEsq")
	leg_l.position = Vector3(-0.12, 0.92, 0.02)
	var calf_l := _limb(leg_l, 0.4, 0.052, flesh_dark, "PanturrilhaEsq")
	calf_l.position = Vector3(0.0, -0.43, 0.0)
	_box(calf_l, Vector3(0.0, -0.43, -0.02), Vector3(0.12, 0.08, 0.23), flesh_dark, "PeEsq")

	var leg_r := _limb(visual, 0.44, 0.075, cloth, "PernaDir")
	leg_r.position = Vector3(0.12, 0.92, 0.02)
	var calf_r := _limb(leg_r, 0.4, 0.052, flesh_dark, "PanturrilhaDir")
	calf_r.position = Vector3(0.0, -0.43, 0.0)
	_box(calf_r, Vector3(0.0, -0.43, -0.02), Vector3(0.12, 0.08, 0.23), flesh_dark, "PeDir")

	var silhouette := _build_silhouette(root)

	return {
		"visual": visual,
		"torso": torso,
		"head": head,
		"arm_l": arm_l,
		"arm_r": arm_r,
		"fore_l": fore_l,
		"fore_r": fore_r,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"calf_l": calf_l,
		"calf_r": calf_r,
		"silhouette": silhouette,
	}

static func build_silhouette(root: Node3D) -> Node3D:
	return _build_silhouette(root)

static func _build_silhouette(root: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Silhueta"
	holder.visible = false
	root.add_child(holder)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.disable_receive_shadows = true
	mat.albedo_color = Color(1.0, 0.37, 0.075, 0.5)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.3, 0.045)
	mat.emission_energy_multiplier = 2.8

	var body := _capsule(holder, Vector3(0.0, 1.17, 0.0), 0.28, 1.02, mat, "Corpo")
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var skull := _sphere(holder, Vector3(0.0, 1.73, 0.0), 0.2, mat, "Cabeca")
	skull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var leg_l := _capsule(holder, Vector3(-0.13, 0.45, 0.0), 0.105, 0.9, mat, "PernaEsq")
	leg_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var leg_r := _capsule(holder, Vector3(0.13, 0.45, 0.0), 0.105, 0.9, mat, "PernaDir")
	leg_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var arm_l := _capsule(holder, Vector3(-0.35, 1.0, 0.0), 0.08, 0.78, mat, "BracoEsq")
	arm_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var arm_r := _capsule(holder, Vector3(0.35, 1.0, 0.0), 0.08, 0.78, mat, "BracoDir")
	arm_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder

# ---------------------------------------------------------------------------
# Aplica texturas do GLB ao modelo.
# Usa texturas PBR existentes (pele, íris, cabelo) para qualidade cinematográfica.
# Esta função deve ser chamada após o modelo GLB ser carregado e escalado.
# ---------------------------------------------------------------------------

static func _apply_glb_textures(model: Node3D, human: bool = true) -> void:
	if not human:
		return

	# Texturas de pele - subsurface scattering já configurado em improve_materials do model_actor.gd
	var pele_mi := model.find_child("Corpo", true, false)
	if pele_mi and pele_mi isa MeshInstance3D and pele_mi.mesh != null:
		for i in pele_mi.mesh.get_surface_count():
			var mat := pele_mi.mesh.surface_get_material(i)
			if mat == null or not (mat is StandardMaterial3D):
				continue
			var std := mat as StandardMaterial3D
			# Conectar textura de albedo da pele se existir
			var skin_albedo_path := SKIN_ALBEDO_PATH
			if ResourceLoader.exists(skin_albedo_path):
				var tex := load(skin_albedo_path)
				if tex != null:
					std.albedo_texture = tex
			# Conectar textura normal da pele se existir
			var skin_normal_path := SKIN_NORMAL_PATH
			if ResourceLoader.exists(skin_normal_path):
				var tex := load(skin_normal_path)
				if tex != null:
					std.normal_enabled = true
					std.normal_texture = tex
					std.normal_scale = 0.10
			# Conectar textura roughness da pele se existir
			var skin_rough_path := SKIN_ROUGH_PATH
			if ResourceLoader.exists(skin_rough_path):
				var tex := load(skin_rough_path)
				if tex != null:
					std.roughness_texture = tex
					std.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
					std.roughness = 0.82

	# Íris do olho - cor âmbar para Tomás Ferraz
	var eye_nodes := model.find_children("Head", true, false)
	for eye_mi in eye_nodes:
		if eye_mi isa MeshInstance3D and eye_mi.mesh != null:
			for i in eye_mi.mesh.get_surface_count():
				var mat := eye_mi.mesh.surface_get_material(i)
				if mat == null or not (mat is StandardMaterial3D):
					continue
				var std := mat as StandardMaterial3D
				var iris_path := IRIS_PATH
				if ResourceLoader.exists(iris_path):
					var tex := load(iris_path)
					if tex != null:
						std.albedo_texture = tex
						std.roughness = 0.16
						std.normal_scale = 0.0

	# Texturas de cabelo - cartões com alpha cutout
	var hair_nodes := model.find_children("Head", true, false)
	for hair_mi in hair_nodes:
		if hair_mi isa MeshInstance3D and hair_mi.mesh != null:
			for child in hair_mi.get_children():
				if child isa MeshInstance3D and child.name starts_with("Cabelo"):
					for i in child.mesh.get_surface_count():
						var mat := child.mesh.surface_get_material(i)
						if mat == null or not (mat is StandardMaterial3D):
							continue
						var std := mat as StandardMaterial3D
						# Aplicar textura de cabelo com alpha cutout
						var hair_strand_path := HAIR_STRAND_PATH
						var hair_dark_path := HAIR_DARK_STRAND_PATH
						var hair_normal_path := HAIR_NORMAL_PATH
						var hair_rough_path := HAIR_ROUGH_PATH
						
						if ResourceLoader.exists(hair_strand_path):
							var tex := load(hair_strand_path)
							if tex != null:
								std.albedo_texture = tex
								std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
								std.alpha_scissor_threshold = 0.34
								std.cull_mode = BaseMaterial3D.CULL_DISABLED
						if ResourceLoader.exists(hair_dark_path):
							# Textura de cabelo escuro para mechas
							var tex := load(hair_dark_path)
							if tex != null:
								std.albedo_texture = tex
						if ResourceLoader.exists(hair_normal_path):
							var tex := load(hair_normal_path)
							if tex != null:
								std.normal_enabled = true
								std.normal_texture = tex
								std.normal_scale = 0.9
						if ResourceLoader.exists(hair_rough_path):
							var tex := load(hair_rough_path)
							if tex != null:
								std.roughness_texture = tex
								std.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
								std.roughness = 0.6