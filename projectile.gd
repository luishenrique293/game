class_name ThrowableProjectile
extends RigidBody3D

var kind := 0
var audio: AudioDirector
var _done := false
var _audio_played := false

static func create(p_kind: int, spawn_transform: Transform3D, launch_velocity: Vector3, p_audio: AudioDirector) -> ThrowableProjectile:
	var p := ThrowableProjectile.new()
	p.kind = p_kind
	p.audio = p_audio
	p.transform = spawn_transform
	p.linear_velocity = launch_velocity
	return p

func _ready() -> void:
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	mass = 0.35
	gravity_scale = 1.15
	linear_damp = 0.08
	angular_damp = 0.1
	collision_layer = 8
	collision_mask = 1 | 4
	add_to_group("projectiles")

	var shape := SphereShape3D.new()
	shape.radius = 0.11
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)

	var visual := Node3D.new()
	add_child(visual)
	if kind == 0:
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.22, 0.48, 0.28, 0.78)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.roughness = 0.1
		var body := CylinderMesh.new()
		body.top_radius = 0.045
		body.bottom_radius = 0.055
		body.height = 0.23
		body.radial_segments = 9
		var mi := MeshInstance3D.new()
		mi.mesh = body
		mi.material_override = glass
		visual.add_child(mi)
		var neck := CylinderMesh.new()
		neck.top_radius = 0.022
		neck.bottom_radius = 0.04
		neck.height = 0.09
		neck.radial_segments = 8
		var ni := MeshInstance3D.new()
		ni.mesh = neck
		ni.material_override = glass
		ni.position.y = 0.16
		visual.add_child(ni)
	else:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.37, 0.14, 0.07)
		mat.roughness = 0.98
		var body := BoxMesh.new()
		body.size = Vector3(0.21, 0.1, 0.12)
		var mi := MeshInstance3D.new()
		mi.mesh = body
		mi.material_override = mat
		visual.add_child(mi)

	body_entered.connect(_on_body_entered)
	get_tree().create_timer(14.0).timeout.connect(queue_free)

func _physics_process(_delta: float) -> void:
	if not _done and linear_velocity.length() > 2.0:
		# Gira no ar para reforçar a leitura do arremesso.
		visual_rotation(linear_velocity)
	if global_position.y < -3.0:
		queue_free()

func visual_rotation(vel: Vector3) -> void:
	rotation.x += vel.z * 0.0006
	rotation.z -= vel.x * 0.0006

func _on_body_entered(body: Node) -> void:
	if _done:
		return
	var is_enemy := body.is_in_group("enemies") and body.has_method("stun")
	if kind == 0:
		_shatter()
	else:
		if not _audio_played:
			_audio_played = true
			if audio:
				audio.play_3d("brick_hit", global_position, -1.0, randf_range(0.92, 1.06), 35.0)
			_make_noise(8.5)
			_spawn_pulse(8.5, Color(0.85, 0.62, 0.28))
		if is_enemy:
			body.stun(4.6)
		if linear_velocity.length() < 2.0:
			_done = true
			await get_tree().create_timer(4.0).timeout
			queue_free()

func _shatter() -> void:
	_done = true
	if audio:
		audio.play_3d("bottle_break", global_position, 1.0, randf_range(0.92, 1.12), 42.0)
	_make_noise(14.0)
	_spawn_pulse(14.0, Color(0.4, 0.8, 0.68))
	_spawn_glass()
	queue_free()

func _make_noise(radius: float) -> void:
	get_tree().call_group("enemies", "hear_noise", global_position, radius, 1.0)

func _spawn_pulse(radius: float, color: Color) -> void:
	var holder := Node3D.new()
	get_tree().current_scene.add_child(holder)
	holder.global_position = Vector3(global_position.x, 0.06, global_position.z)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(color.r, color.g, color.b, 0.5)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.9
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 3
	var mi := MeshInstance3D.new()
	mi.mesh = torus
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(mi)
	holder.scale = Vector3(0.15, 0.15, 0.15)
	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(holder, "scale", Vector3(radius, 1.0, radius), 0.7).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.7)
	tw.chain().tween_callback(holder.queue_free)

func _spawn_glass() -> void:
	var particles := GPUParticles3D.new()
	particles.one_shot = true
	particles.amount = 22
	particles.lifetime = 0.8
	particles.explosiveness = 0.95
	particles.emitting = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(particles)
	particles.global_position = global_position

	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0.0, -12.0, 0.0)
	pm.scale_min = 0.4
	pm.scale_max = 1.3
	pm.damping_min = 1.0
	pm.damping_max = 3.0
	pm.color = Color(0.55, 0.85, 0.68, 0.85)
	particles.process_material = pm

	var shard := BoxMesh.new()
	shard.size = Vector3(0.035, 0.035, 0.012)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.8, 0.58, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.1, 0.3, 0.16)
	mat.emission_energy_multiplier = 1.0
	shard.material = mat
	particles.draw_pass_1 = shard
	particles.emitting = true
	get_tree().create_timer(1.2).timeout.connect(particles.queue_free)
