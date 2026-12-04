func _draw_vitals(canvas: Control, _w: float, _h: float) -> void:
	var x := 44.0
	var y := 42.0

	_panel(canvas, Rect2(x - 18.0, y - 22.0, 250.0, 78.0))
	_text(canvas, Vector2(x, y), "VITALIDADE", 11, C_DIM, 1.5)

	var hp := _player_ratio("health_ratio", "health", "max_health")
	var hp_color := Color(0.78, 0.85, 0.62, 0.95)

	if hp < 0.35:
		hp_color = C_RED
	elif hp < 0.62:
		hp_color = C_AMBER

	_bar(canvas, Vector2(x, y + 8.0), 218.0, 5.0, hp, hp_color)

	var st := _player_ratio("stamina_ratio", "stamina", "max_stamina")

	_bar(
		canvas,
		Vector2(x, y + 20.0),
		158.0,
		2.5,
		st,
		Color(0.62, 0.78, 0.86, 0.72 if st > 0.05 else 0.3)
	)

	var stance := ""

	if player.listening:
		stance = "ESCUTA ATIVA"
	elif player.is_crouching:
		stance = "AGACHADO"
	elif player.is_sprinting:
		stance = "CORRENDO"

	if stance != "":
		var pulse := 0.62 + sin(_pulse * 3.4) * 0.25
		_text(canvas, Vector2(x, y + 40.0), stance, 10, Color(0.82, 0.72, 0.5, pulse), 1.2)


func _player_ratio(method_name: String, current_property: String, max_property: String) -> float:
	if player == null:
		return 0.0

	if player.has_method(method_name):
		return clampf(float(player.call(method_name)), 0.0, 1.0)

	var current := _player_number(current_property, 100.0)
	var maximum := _player_number(max_property, 100.0)

	if maximum <= 0.0:
		return 0.0

	return clampf(current / maximum, 0.0, 1.0)


func _player_number(property_name: String, fallback: float) -> float:
	for property: Dictionary in player.get_property_list():
		if String(property.get("name", "")) == property_name:
			return float(player.get(property_name))

	return fallback
