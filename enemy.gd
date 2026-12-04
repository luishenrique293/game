class_name Enemy
extends CharacterBody3D

signal killed(enemy: Enemy)

enum State { PATROL, INVESTIGATE, CHASE, ATTACK, STUNNED, DEAD }

# Elias e o nome do protagonista na cena; Player e o nome da classe GDScript.
# Mantenha Player aqui: a classe precisa herdar de CharacterBody3D.
var player: Player
var audio: AudioDirector
var patrol_points: PackedVector3Array = PackedVector3Array()
var state: State = State.PATROL
var awareness: float = 0.0
var last_known_position: Vector3 = Vector3.ZERO
var dead: bool = false

var nav_agent: NavigationAgent3D
var _rig: Dictionary = {}
var _state_label: Label3D
var _state_timer: float = 0.0
var _attack_timer: float = 0.0
var _attack_cooldown: float = 0.0
var _lost_timer: float = 0.0
var _patrol_wait: float = 0.0
var _patrol_index: int = 0
var _stun_timer: float = 0.0
var _scan_timer: float = 0.0
var _think_timer: float = 0.0
var _walk_phase: float = 0.0
var _time: float = 0.0
var _nav_ready: bool = false
var _seen_now: bool = false
var _last_heard_sound: float = -100.0
var _last_groan: float = 0.0
var _startle_done: bool = false
var _capsule_shape: CollisionShape3D
var _debug_vision: bool = false


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(50.0)
	up_direction = Vector3.UP

	var shape := CapsuleShape3D.new()
	shape.radius = 0.33
	shape.height = 1.72

	_capsule_shape = CollisionShape3D.new()
	_capsule_shape.shape = shape
	_capsule_shape.position = Vector3(0.0, 0.87, 0.0)
	add_child(_capsule_shape)

	nav_agent = NavigationAgent3D.new()
	nav_agent.name = "AgenteNavegacao"
	nav_agent.radius = 0.38
	nav_agent.height = 1.7
	nav_agent.path_desired_distance = 0.65
	nav_agent.target_desired_distance = 0.8
	nav_agent.path_max_distance = 3.5
	nav_agent.avoidance_enabled = false
	add_child(nav_agent)

	_rig = ModelActor.build_infected(self)
	_build_state_label()
	rotation.y = randf_range(0.0, TAU)
	last_known_position = global_position
	_start_patrol()

	await get_tree().physics_frame
	await get_tree().physics_frame
	_nav_ready = true


func _build_state_label() -> void:
	_state_label = Label3D.new()
	_state_label.name = "Alerta"
	_state_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_state_label.font_size = 58
	_state_label.pixel_size = 0.0048
	_state_label.outline_size = 14
	_state_label.modulate = Color(1.0, 0.65, 0.18)
	_state_label.outline_modulate = Color(0.02, 0.02, 0.015, 0.9)
	_state_label.position = Vector3(0.0, 2.18, 0.0)
	_state_label.text = ""
	_state_label.no_depth_test = false
	_state_label.double_sided = true
	add_child(_state_label)
	_set_label("", Color(1.0, 0.65, 0.18))


func _physics_process(delta: float) -> void:
	if dead or not is_instance_valid(player):
		return

	_time += delta
	_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	_think_timer -= delta
	_scan_timer -= delta

	# Atualiza a linha de visão em intervalos, mantendo a última leitura
	# entre as verificações. A consciência, porém, é atualizada todo frame.
	if _scan_timer <= 0.0:
		_scan_timer = 0.13
		_seen_now = _can_see_player()

	_update_awareness(delta)

	if not _nav_ready:
		velocity.y = 0.0
		move_and_slide()
		return

	if _think_timer <= 0.0:
		_think_timer = 0.2
		_think()

	match state:
		State.PATROL:
			_tick_patrol(delta)
		State.INVESTIGATE:
			_tick_investigate(delta)
		State.CHASE:
			_tick_chase(delta)
		State.ATTACK:
			_tick_attack(delta)
		State.STUNNED:
			_tick_stunned(delta)
		State.DEAD:
			pass

	_apply_gravity(delta)
	move_and_slide()
	_update_animation(delta)
	_update_label()


func _think() -> void:
	if not is_instance_valid(player) or player.dead:
		if state == State.CHASE or state == State.ATTACK:
			state = State.PATROL
			_start_patrol()
		return

	if _seen_now and awareness >= 1.0:
		if state != State.CHASE and state != State.ATTACK and state != State.STUNNED:
			_enter_chase()
	elif awareness > 0.34 and state == State.PATROL:
		state = State.INVESTIGATE
		_state_timer = 0.0
		last_known_position = player.global_position
		nav_agent.target_position = last_known_position
		if not _startle_done:
			_play_alert(0.7, -10.0)
			_startle_done = true


func _update_awareness(delta: float) -> void:
	if not is_instance_valid(player) or player.dead:
		awareness = maxf(0.0, awareness - delta * 0.5)
		_seen_now = false
		return

	if _seen_now:
		var dist: float = global_position.distance_to(player.global_position)
		var rate: float = 0.48

		if player.is_crouching:
			rate = 0.135
		elif player.is_sprinting:
			rate = 1.45

		if player.is_aiming:
			rate *= 0.82

		var dist_factor: float = clampf(1.75 - dist / 21.0, 0.18, 1.75)
		awareness = clampf(awareness + rate * dist_factor * delta, 0.0, 1.0)
		last_known_position = player.global_position
		_lost_timer = 0.0

		if awareness >= 1.0 and state != State.CHASE and state != State.ATTACK and state != State.STUNNED:
			_enter_chase()
	else:
		_lost_timer += delta
		if state == State.PATROL or state == State.INVESTIGATE:
			awareness = maxf(0.0, awareness - delta * 0.24)
		elif state == State.CHASE and _lost_timer > 4.2:
			state = State.INVESTIGATE
			_state_timer = 0.0
			awareness = 0.62
			nav_agent.target_position = last_known_position


func _can_see_player() -> bool:
	if not is_instance_valid(player) or player.dead:
		return false

	var eye: Vector3 = global_position + Vector3(0.0, 1.52, 0.0)
	var chest: Vector3 = player.global_position + Vector3(0.0, 1.15, 0.0)
	var to_player: Vector3 = chest - eye
	var dist: float = to_player.length()

	if dist > 22.0:
		return false

	var flat: Vector3 = Vector3(to_player.x, 0.0, to_player.z)
	if flat.length() < 0.05:
		return true

	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	if forward.length() < 0.001:
		return false
	forward = forward.normalized()

	var angle: float = acos(clampf(forward.dot(flat.normalized()), -1.0, 1.0))
	if angle > deg_to_rad(57.0):
		return false

	var query := PhysicsRayQueryParameters3D.create(eye, chest, 1 | 2 | 4)
	query.exclude = [get_rid()]
	query.collide_with_areas = false

	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true

	return hit.get("collider") == player


func _enter_chase() -> void:
	var was_chasing: bool = state == State.CHASE or state == State.ATTACK
	state = State.CHASE
	awareness = 1.0
	_lost_timer = 0.0
	_attack_timer = 0.0

	if not was_chasing:
		_play_alert(1.0, -5.0)
		if audio:
			audio.play_3d("alert", global_position, -4.0, randf_range(0.92, 1.06), 38.0)
		_state_timer = 0.0


func _tick_patrol(delta: float) -> void:
	if awareness > 0.34:
		return

	if _patrol_wait > 0.0:
		_patrol_wait -= delta
		_brake(delta, 7.0)
		rotation.y += sin(_time * 0.8) * delta * 0.45
		return

	if patrol_points.is_empty():
		_brake(delta, 8.0)
		return

	if nav_agent.is_navigation_finished() or global_position.distance_to(patrol_points[_patrol_index]) < 1.0:
		_patrol_index = (_patrol_index + 1) % patrol_points.size()
		_patrol_wait = randf_range(1.2, 3.8)
		nav_agent.target_position = patrol_points[_patrol_index]
		return

	_move_towards(patrol_points[_patrol_index], 1.15, delta)

	if _time - _last_groan > randf_range(7.0, 13.0):
		_last_groan = _time
		if audio:
			audio.play_3d("groan", global_position, -14.0, randf_range(0.85, 1.1), 22.0)


func _tick_investigate(delta: float) -> void:
	if awareness >= 1.0:
		_enter_chase()
		return

	if nav_agent.is_navigation_finished() or global_position.distance_to(last_known_position) < 1.15:
		_state_timer += delta
		_brake(delta, 8.0)
		rotation.y += sin(_time * 1.3) * delta * 0.7
		if _state_timer > 3.0 and awareness < 0.35:
			state = State.PATROL
			_start_patrol()
		return

	nav_agent.target_position = last_known_position
	_move_towards(last_known_position, 1.9, delta)

	if _time - _last_groan > 4.5:
		_last_groan = _time
		if audio:
			audio.play_3d("groan", global_position, -13.0, randf_range(0.95, 1.15), 24.0)


func _tick_chase(delta: float) -> void:
	if not is_instance_valid(player) or player.dead:
		state = State.PATROL
		_start_patrol()
		return

	var dist: float = global_position.distance_to(player.global_position)
	if dist < 1.65 and _attack_cooldown <= 0.0:
		state = State.ATTACK
		_attack_timer = 0.32
		_brake(delta, 14.0)
		if audio:
			audio.play_3d("alert", global_position, -9.0, randf_range(1.02, 1.16), 26.0)
		return

	nav_agent.target_position = player.global_position
	_move_towards(player.global_position, 4.45, delta)

	if _lost_timer > 4.2:
		state = State.INVESTIGATE
		_state_timer = 0.0
		awareness = 0.62
		nav_agent.target_position = last_known_position
		return

	if _time - _last_groan > 2.7:
		_last_groan = _time
		if audio and randf() < 0.5:
			audio.play_3d("groan", global_position, -8.0, randf_range(1.02, 1.2), 24.0)


func _tick_attack(delta: float) -> void:
	if not is_instance_valid(player):
		state = State.PATROL
		_start_patrol()
		return

	_brake(delta, 18.0)
	_attack_timer -= delta
	_face_towards(player.global_position, delta, 14.0)

	if _attack_timer <= 0.0:
		var dist: float = global_position.distance_to(player.global_position)
		if dist < 2.15 and not player.dead:
			player.take_damage(18.0, global_position)
			if audio:
				audio.play_3d("takedown", global_position, -5.0, randf_range(1.1, 1.25), 24.0)

		_attack_cooldown = 1.25
		state = State.CHASE
		_attack_timer = 0.0


func _tick_stunned(delta: float) -> void:
	_brake(delta, 16.0)
	_stun_timer -= delta

	if _stun_timer <= 0.0:
		state = State.INVESTIGATE
		if is_instance_valid(player):
			last_known_position = player.global_position
		nav_agent.target_position = last_known_position
		awareness = 0.6
		_state_timer = 0.0


func _move_towards(target: Vector3, speed: float, delta: float) -> void:
	if not _nav_ready:
		return

	nav_agent.target_position = target
	var next: Vector3 = nav_agent.get_next_path_position()
	var dir: Vector3 = next - global_position
	dir.y = 0.0

	if dir.length() < 0.08:
		# Fallback direto caso a malha de navegação ainda não tenha caminho.
		dir = target - global_position
		dir.y = 0.0

	if dir.length() < 0.05:
		_brake(delta, 10.0)
		return

	dir = dir.normalized()
	var desired: Vector3 = dir * speed
	var accel: float = 11.0
	velocity.x = move_toward(velocity.x, desired.x, accel * delta)
	velocity.z = move_toward(velocity.z, desired.z, accel * delta)
	_face_towards(target, delta, 7.0)


func _brake(delta: float, rate: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, rate * delta)
	velocity.z = move_toward(velocity.z, 0.0, rate * delta)


func _face_towards(target: Vector3, delta: float, rate: float) -> void:
	var dir: Vector3 = target - global_position
	dir.y = 0.0
	if dir.length() < 0.02:
		return

	var target_yaw: float = atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-delta * rate))


func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 14.0 * delta
	else:
		velocity.y = -0.2


func _update_animation(delta: float) -> void:
	if _rig.is_empty():
		return

	var speed_h: float = Vector2(velocity.x, velocity.z).length()
	var moving: bool = speed_h > 0.3
	_walk_phase += delta * (3.4 + speed_h * 1.8) * (1.0 if moving else 0.35)

	if _rig.get("anim") != null:
		_update_model_animation(speed_h, moving)
		return

	var intensity: float = clampf(speed_h / 4.45, 0.0, 1.0)
	var swing: float = sin(_walk_phase) * (0.38 + intensity * 0.32) if moving else 0.0

	var visual := _rig.get("visual") as Node3D
	var torso := _rig.get("torso") as Node3D
	var arm_l := _rig.get("arm_l") as Node3D
	var arm_r := _rig.get("arm_r") as Node3D
	var leg_l := _rig.get("leg_l") as Node3D
	var leg_r := _rig.get("leg_r") as Node3D
	var calf_l := _rig.get("calf_l") as Node3D
	var calf_r := _rig.get("calf_r") as Node3D
	var head := _rig.get("head") as Node3D

	if visual == null or torso == null or arm_l == null or arm_r == null or leg_l == null or leg_r == null or calf_l == null or calf_r == null or head == null:
		return

	leg_l.rotation.x = swing
	leg_r.rotation.x = -swing
	calf_l.rotation.x = maxf(0.0, -swing) * 0.6
	calf_r.rotation.x = maxf(0.0, swing) * 0.6
	arm_l.rotation.x = -swing * 0.7 + (0.4 if state == State.CHASE else 0.1)
	arm_r.rotation.x = swing * 0.7 + (0.4 if state == State.CHASE else 0.1)
	arm_l.rotation.z = 0.18 + sin(_time * 2.1) * 0.03
	arm_r.rotation.z = -0.18 - sin(_time * 1.7) * 0.03

	var chase_lunge: float = 0.0
	if state == State.ATTACK:
		chase_lunge = sin((1.0 - _attack_timer / 0.32) * PI) * 0.3

	torso.rotation.x = 0.16 + intensity * 0.22 + chase_lunge
	torso.rotation.z = sin(_walk_phase) * 0.045 * intensity
	visual.position.y = (sin(_walk_phase * 2.0) * 0.025 * intensity) if moving else sin(_time * 1.2) * 0.006
	head.rotation.x = -0.22 - intensity * 0.12 + sin(_time * 1.6) * 0.03
	head.rotation.z = sin(_time * 0.9) * 0.05

	if state == State.STUNNED:
		torso.rotation.x = 0.4
		head.rotation.x = -0.5
		visual.position.y = -0.1


func _update_model_animation(speed_h: float, moving: bool) -> void:
	match state:
		State.STUNNED:
			ModelActor.play(_rig, "stun", 0.12, 1.0)
		State.ATTACK:
			ModelActor.play(_rig, "attack", 0.1, 1.45)
		_:
			if moving:
				if speed_h > 2.1:
					ModelActor.play(_rig, "run", 0.18, clampf(speed_h / 4.45, 0.75, 1.3))
				else:
					ModelActor.play(_rig, "walk", 0.2, clampf(speed_h / 1.15, 0.6, 1.6))
			else:
				ModelActor.play(_rig, "idle", 0.25, 0.9)


func _update_label() -> void:
	match state:
		State.INVESTIGATE:
			_set_label("?", Color(1.0, 0.72, 0.18))
		State.CHASE, State.ATTACK:
			_set_label("!", Color(1.0, 0.16, 0.08))
		State.STUNNED:
			_set_label("✷", Color(0.65, 0.8, 1.0))
		_:
			_set_label("", Color(1.0, 0.65, 0.18))


func _set_label(text: String, color: Color) -> void:
	if _state_label == null:
		return
	_state_label.text = text
	_state_label.modulate = color


func _start_patrol() -> void:
	if patrol_points.is_empty():
		return

	_patrol_index = clampi(_patrol_index, 0, patrol_points.size() - 1)
	nav_agent.target_position = patrol_points[_patrol_index]
	_patrol_wait = randf_range(0.4, 1.8)


func hear_noise(world_pos: Vector3, radius: float, _intensity: float = 1.0) -> void:
	if dead or not is_instance_valid(player):
		return
	if state == State.CHASE or state == State.STUNNED:
		return

	var dist: float = global_position.distance_to(world_pos)
	if dist > radius:
		return

	last_known_position = world_pos
	awareness = maxf(awareness, 0.5)
	if state == State.PATROL:
		state = State.INVESTIGATE
		_state_timer = 0.0
		nav_agent.target_position = world_pos
		if _time - _last_heard_sound > 1.6:
			_last_heard_sound = _time
			if audio:
				audio.play_3d("alert", global_position, -13.0, randf_range(0.85, 0.95), 20.0)


func stun(duration: float) -> void:
	if dead:
		return

	state = State.STUNNED
	_stun_timer = duration
	awareness = 0.0
	velocity = Vector3.ZERO
	_attack_cooldown = maxf(_attack_cooldown, 1.0)
	if audio:
		audio.play_3d("hurt", global_position, -5.0, randf_range(0.8, 0.95), 26.0)


func can_be_taken_down(candidate: Player) -> bool:
	if dead or not is_instance_valid(candidate) or candidate.dead:
		return false
	if not candidate.is_crouching:
		return false
	if state == State.CHASE or state == State.ATTACK:
		return false
	if awareness > 0.9:
		return false

	var dist: float = global_position.distance_to(candidate.global_position)
	if dist > 2.15:
		return false

	var forward: Vector3 = -global_transform.basis.z
	forward.y = 0.0
	var to_player: Vector3 = candidate.global_position - global_position
	to_player.y = 0.0
	if to_player.length() < 0.01:
		return true

	return forward.normalized().dot(to_player.normalized()) < -0.12


func take_down() -> void:
	if dead:
		return

	dead = true
	state = State.DEAD
	awareness = 0.0
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_capsule_shape.set_deferred("disabled", true)
	_set_label("", Color.WHITE)

	if _state_label != null:
		_state_label.visible = false
	if _rig.has("silhouette") and _rig.get("silhouette") is Node3D:
		(_rig.get("silhouette") as Node3D).visible = false

	if is_in_group("enemies"):
		remove_from_group("enemies")

	killed.emit(self)
	if audio:
		audio.play_3d("groan", global_position, -10.0, 0.72, 18.0)

	if _rig.get("anim") != null:
		ModelActor.play_once(_rig, "death", 0.9)
	else:
		var visual := _rig.get("visual") as Node3D
		if visual != null:
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(visual, "rotation:z", PI * 0.47, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw.tween_property(visual, "rotation:x", 0.25, 0.55)
			tw.tween_property(visual, "position:y", -0.78, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	get_tree().create_timer(6.0).timeout.connect(queue_free)


func set_silhouette(value: bool) -> void:
	if dead:
		return
	if _rig.get("silhouette") is Node3D:
		(_rig.get("silhouette") as Node3D).visible = value


func get_awareness() -> float:
	return awareness


func is_chasing() -> bool:
	return not dead and (state == State.CHASE or state == State.ATTACK)


func is_dead() -> bool:
	return dead


func _play_alert(_volume: float, _db: float) -> void:
	if audio:
		audio.play_3d("alert", global_position, -7.0, randf_range(0.94, 1.08), 32.0)
