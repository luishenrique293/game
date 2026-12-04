class_name Pickup
extends Node3D

enum Kind { BOTTLE, BRICK }

var kind: int = Kind.BOTTLE
var collected := false
var _visual: Node3D
var _ring: MeshInstance3D
var _phase := 0.0
var _audio: AudioDirector

static func create(p_kind: int, world_pos: Vector3, audio: AudioDirector) -> Pickup:
	var p := Pickup.new()
	p.kind = p_kind
	p._audio = audio
	p.position = world_pos
	return p

func _ready() -> void:
	add_to_group("pickups")
	_phase = randf() * TAU
	_build()

func _build() -> void:
	_visual = Node3D.new()
	_visual.name = "Item"
	add_child(_visual)

	if kind == Kind.BOTTLE:
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.17, 0.36, 0.22, 0.72)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.roughness = 0.12
		glass.metallic = 0.05
		glass.emission_enabled = true
		glass.emission = Color(0.08, 0.23, 0.1)
		glass.emission_energy_multiplier = 0.3

		var body := CylinderMesh.new()
		body.top_radius = 0.055
		body.bottom_radius = 0.06
		body.height = 0.23
		body.radial_segments = 10
		var mi := MeshInstance3D.new()
		mi.mesh = body
		mi.material_override = glass
		mi.position.y = 0.12
		_visual.add_child(mi)

		var neck := CylinderMesh.new()
		neck.top_radius = 0.027
		neck.bottom_radius = 0.043
		neck.height = 0.1
		neck.radial_segments = 9
		var ni := MeshInstance3D.new()
		ni.mesh = neck
		ni.material_override = glass
		ni.position.y = 0.285
		_visual.add_child(ni)

		var cork := CylinderMesh.new()
		cork.top_radius = 0.028
		cork.bottom_radius = 0.03
		cork.height = 0.035
		cork.radial_segments = 8
		var ci := MeshInstance3D.new()
		ci.mesh = cork
		ci.material_override = _flat_material(Color(0.31, 0.21, 0.11), 0.95)
		ci.position.y = 0.352
		_visual.add_child(ci)
	else:
		var brick_mat := _flat_material(Color(0.36, 0.15, 0.08), 0.98)
		var brick_mat2 := _flat_material(Color(0.27, 0.105, 0.055), 0.99)
		var box := BoxMesh.new()
		box.size = Vector3(0.3, 0.13, 0.16)
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = brick_mat
		mi.position.y = 0.075
		_visual.add_child(mi)
		var chip := BoxMesh.new()
		chip.size = Vector3(0.12, 0.135, 0.12)
		var ci := MeshInstance3D.new()
		ci.mesh = chip
		ci.material_override = brick_mat2
		ci.position = Vector3(0.1, 0.08, 0.04)
		ci.rotation.z = 0.12
		_visual.add_child(ci)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(0.86, 0.7, 0.35, 0.24)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.8, 0.52, 0.18)
	ring_mat.emission_energy_multiplier = 0.8
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring_mat.no_depth_test = false

	var torus := TorusMesh.new()
	torus.inner_radius = 0.19
	torus.outer_radius = 0.225
	torus.rings = 20
	torus.ring_segments = 4
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	_ring.material_override = ring_mat
	_ring.position.y = 0.02
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

func _flat_material(color: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m

func _process(delta: float) -> void:
	_phase += delta
	if _visual:
		_visual.position.y = 0.045 + sin(_phase * 1.8) * 0.025
		_visual.rotation.y += delta * 0.7
	if _ring:
		_ring.scale = Vector3.ONE * (1.0 + sin(_phase * 2.2) * 0.08)

func get_prompt() -> String:
	return "Pegar garrafa" if kind == Kind.BOTTLE else "Pegar tijolo"

func collect(player: Node) -> bool:
	if collected:
		return false
	var wanted := 1 if kind == Kind.BOTTLE else 2
	if player.add_item(wanted):
		collected = true
		if _audio:
			_audio.play_3d("pickup", global_position, -8.0, randf_range(0.92, 1.08), 12.0)
		queue_free()
		return true
	return false
