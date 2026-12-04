class_name ModelActor
extends RefCounted
## Carrega os personagens modelados no Blender (GLB rigado) e devolve um
## dicionário compatível com o rig procedural antigo, mais o AnimationPlayer.
## Se o GLB não existir, cai de volta para o ator procedural.

const SURVIVOR_PATH := "res://assets/modelos/survivor.glb"
const INFECTED_PATH := "res://assets/modelos/infected.glb"

const LOOPING := ["idle", "walk", "run", "crouch_idle", "crouch_walk", "aim_walk"]

static func build_survivor(root: Node3D) -> Dictionary:
	return _build(root, SURVIVOR_PATH, 1.72, true)

static func build_infected(root: Node3D) -> Dictionary:
	return _build(root, INFECTED_PATH, 1.80, false)

## Transformação acumulada de um nó até o ancestral (sem incluir o ancestral).
## Evita usar global_transform, pois o nó pode ainda não estar na árvore.
static func _xform_to(node: Node3D, ancestor: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != ancestor:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t

## Procura o clipe pelo nome exato ou, se o Blender exportou com prefixo
## (ex.: "Armature|idle"), pelo sufixo. Devolve "" se não existir.
static func _resolve_clip(anim: AnimationPlayer, clip: String) -> String:
	if anim == null:
		return ""
	if anim.has_animation(clip):
		return clip
	for existing: String in anim.get_animation_list():
		if existing.ends_with("|" + clip) or existing.ends_with("/" + clip):
			return existing
	return ""

## Reserva simples (cápsula) usada quando o GLB não existe ou falha ao carregar.
## Devolve o mesmo formato de dicionário do rig normal, sem AnimationPlayer.
static func _build_placeholder(root: Node3D, human: bool) -> Dictionary:
	var holder := Node3D.new()
	holder.name = "Visual"
	root.add_child(holder)
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.33
	capsule.height = 1.7 if human else 1.8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.4, 0.3) if human else Color(0.45, 0.2, 0.18)
	capsule.material = mat
	var body := MeshInstance3D.new()
	body.name = "Corpo"
	body.mesh = capsule
	body.position.y = capsule.height * 0.5
	holder.add_child(body)
	var rig := {
		"visual": holder,
		"model": body,
		"anim": null,
		"torso": holder,
		"head": holder,
		"arm_l": holder,
		"arm_r": holder,
		"fore_l": holder,
		"fore_r": holder,
		"leg_l": holder,
		"leg_r": holder,
		"calf_l": holder,
		"calf_r": holder,
	}
	if not human:
		rig["silhouette"] = _make_silhouette(root)
	return rig

## Silhueta da "Escuta": nó invisível por padrão, ligado por set_silhouette.
static func _make_silhouette(root: Node3D) -> Node3D:
	var sil := Node3D.new()
	sil.name = "Silhueta"
	sil.visible = false
	root.add_child(sil)
	return sil

static func _build(root: Node3D, path: String, target_height: float, human: bool) -> Dictionary:
	if not ResourceLoader.exists(path):
		push_warning("Modelo ausente, usando ator procedural: " + path)
		return _build_placeholder(root, human)

	var packed := load(path) as PackedScene
	if packed == null or not packed.can_instantiate():
		push_warning("Não foi possível carregar o modelo: " + path)
		return _build_placeholder(root, human)

	var model := packed.instantiate() as Node3D
	if model == null:
		push_warning("A raiz do modelo não é Node3D: " + path)
		return _build_placeholder(root, human)

	var holder := Node3D.new()
	holder.name = "Visual"
	root.add_child(holder)
	model.name = "Corpo"
	holder.add_child(model)

	# O Blender exporta o personagem olhando para +Z; o Godot usa -Z como frente.
	model.rotation.y = PI
	improve_materials(model)

	# Mede a altura real e normaliza para a cápsula do jogo.
	var box := AABB()
	var first := true
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var mesh_box: AABB = _xform_to(mi, model) * mi.get_aabb()
		box = mesh_box if first else box.merge(mesh_box)
		first = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.visibility_range_end = 140.0
		mi.visibility_range_end_margin = 12.0

	if not first and box.size.y > 0.1:
		var scale_factor := target_height / box.size.y
		model.scale = Vector3.ONE * scale_factor
		model.position.y = -box.position.y * scale_factor

	var anim: AnimationPlayer = null
	var found := model.find_children("*", "AnimationPlayer", true, false)
	if not found.is_empty():
		anim = found[0] as AnimationPlayer
		for clip: String in LOOPING:
			var real_name := _resolve_clip(anim, clip)
			if real_name != "":
				anim.get_animation(real_name).loop_mode = Animation.LOOP_LINEAR
		var idle_name := _resolve_clip(anim, "idle")
		if idle_name != "":
			anim.play(idle_name)
			anim.seek(randf_range(0.0, 1.4), true)

	var rig := {
		"visual": holder,
		"model": model,
		"anim": anim,
		# Compatibilidade com os scripts antigos.
		"torso": holder,
		"head": holder,
		"arm_l": holder,
		"arm_r": holder,
		"fore_l": holder,
		"fore_r": holder,
		"leg_l": holder,
		"leg_r": holder,
		"calf_l": holder,
		"calf_r": holder,
	}
	if not human:
		rig["silhouette"] = _make_silhouette(root)
	return rig

static func improve_materials(model: Node3D) -> void:
	# Pele com espalhamento subsuperficial e texturas filtráveis em close.
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat == null or not (mat is StandardMaterial3D):
				continue
			var std := mat as StandardMaterial3D
			std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			match std.resource_name:
				"Pele", "PeleInfectada", "PeleMorta":
					std.normal_scale = 0.10
					std.subsurf_scatter_enabled = true
					std.subsurf_scatter_skin_mode = true
					std.subsurf_scatter_strength = 0.38 if std.resource_name == "Pele" else 0.3
				"CabeloCartoes":
					std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					std.alpha_scissor_threshold = 0.34
					std.cull_mode = BaseMaterial3D.CULL_DISABLED
					std.normal_scale = 0.9
					std.roughness = 0.6
				"Iris":
					std.normal_scale = 0.0
					std.roughness = 0.16
					std.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				"Esclera":
					std.roughness = 0.28

## Toca um clipe com crossfade, mantendo o estado atual se já estiver ativo.
static func play(rig: Dictionary, clip: String, blend: float = 0.22, speed: float = 1.0) -> void:
	if rig.is_empty():
		return
	var anim := rig.get("anim") as AnimationPlayer
	var real_name := _resolve_clip(anim, clip)
	if real_name == "":
		return
	if anim.current_animation != real_name:
		anim.play(real_name, blend)
	anim.speed_scale = speed

## Reinicia um clipe de ação única.
static func play_once(rig: Dictionary, clip: String, speed: float = 1.0) -> void:
	var anim := rig.get("anim") as AnimationPlayer
	var real_name := _resolve_clip(anim, clip)
	if real_name == "":
		return
	anim.play(real_name, 0.12)
	anim.speed_scale = speed
	anim.seek(0.0, true)
