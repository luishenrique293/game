class_name Hud
extends CanvasLayer
## HUD minimalista desenhado em tempo real, sem texturas externas.

const C_INK := Color(0.91, 0.89, 0.8, 0.95)
const C_DIM := Color(0.72, 0.71, 0.62, 0.58)
const C_FAINT := Color(0.72, 0.71, 0.62, 0.26)
const C_AMBER := Color(0.94, 0.67, 0.32, 0.96)
const C_RED := Color(0.94, 0.27, 0.16, 0.96)
const C_GREEN := Color(0.43, 0.95, 0.58, 0.96)
const C_SHADOW := Color(0.015, 0.017, 0.014, 0.62)
const C_PANEL := Color(0.015, 0.018, 0.016, 0.72)
const C_PANEL_SOFT := Color(0.012, 0.015, 0.013, 0.3)

var player: Player
var world: WorldBuilder

var _font: Font
var _draw_layer: Control
var _vignette: ColorRect
var _listen: ColorRect
var _damage: ColorRect
var _listen_blend := 0.0
var _intro_time := 11.0
var _help_visible := false
var _toast_text := ""
var _toast_until := 0.0
var _victory := false
var _death := false
var _pulse := 0.0
var _objective := "ELIMINE OS INFECTADOS"

class DrawLayer:
	extends Control
	var callback: Callable

	func _draw() -> void:
		callback.call(self)

func _ready() -> void:
	layer = 10
	_font = ThemeDB.fallback_font

	_vignette = _make_rect("res://shaders/vignette.gdshader")
	var vignette_material := _vignette.material as ShaderMaterial
	if vignette_material != null:
		vignette_material.set_shader_parameter("strength", 0.66)

	_listen = _make_rect("res://shaders/listen.gdshader")
	_listen.visible = false

	_damage = ColorRect.new()
	_damage.color = Color(0.5, 0.03, 0.0, 0.0)
	_damage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_damage)
	_damage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_draw_layer = DrawLayer.new()
	_draw_layer.callback = Callable(self, "_draw_hud")
	_draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_draw_layer)
	_draw_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	set_process(true)

func _make_rect(shader_path: String) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load(shader_path)
	rect.material = mat
	add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect

func _process(delta: float) -> void:
	_pulse += delta
	if _intro_time > 0.0:
		_intro_time = maxf(0.0, _intro_time - delta)

	var listening: bool = player != null and player.listening and not player.dead
	_listen_blend = move_toward(_listen_blend, 1.0 if listening else 0.0, delta * 3.2)
	_listen.visible = _listen_blend > 0.01
	var listen_material := _listen.material as ShaderMaterial
	if _listen.visible and listen_material != null:
		listen_material.set_shader_parameter("active", _listen_blend)
		listen_material.set_shader_parameter("time", _pulse)

	var flash := 0.0
	if player != null and not player.dead:
		flash = player.damage_flash
	_damage.color = Color(0.46, 0.02, 0.0, flash * 0.3)

	_draw_layer.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		_help_visible = not _help_visible
		if _help_visible:
			_intro_time = 0.0
		get_viewport().set_input_as_handled()

func notify(text: String, duration: float = 4.0) -> void:
	_toast_text = text
	_toast_until = Time.get_ticks_msec() + int(duration * 1000.0)

func show_death() -> void:
	_death = true
	_victory = false

func show_victory() -> void:
	_victory = true
	_death = false

# ---------------------------------------------------------------------------
# Desenho
# ---------------------------------------------------------------------------

func _draw_hud(canvas: Control) -> void:
	if canvas.size.x < 10.0 or canvas.size.y < 10.0:
		return
	var w := canvas.size.x
	var h := canvas.size.y

	if _death:
		_draw_death(canvas, w, h)
		return
	if _victory:
		_draw_victory(canvas, w, h)
		return

	if player == null:
		return

	_draw_vitals(canvas, w, h)
	_draw_inventory(canvas, w, h)
	_draw_objective(canvas, w, h)
	_draw_reticle(canvas, w, h)
	_draw_prompts(canvas, w, h)

	if _toast_text != "" and Time.get_ticks_msec() < _toast_until:
		_draw_centered(canvas, w * 0.5, 116.0, _toast_text, 14, C_AMBER, 1.0)

	if _intro_time > 0.0:
		_draw_intro(canvas, w, h)
	elif _help_visible:
		_draw_help(canvas, w, h)

func _draw_vitals(canvas: Control, _w: float, _h: float) -> void:
	var x := 44.0
	var y := 42.0
	_panel(canvas, Rect2(x - 18.0, y - 22.0, 250.0, 78.0))
	_text(canvas, Vector2(x, y), "VITALIDADE", 11, C_DIM, 1.5)
	var hp := clampf(player.health_ratio(), 0.0, 1.0)
	var hp_color := Color(0.78, 0.85, 0.62, 0.95)
	if hp < 0.35:
		hp_color = C_RED
	elif hp < 0.62:
		hp_color = C_AMBER
	_bar(canvas, Vector2(x, y + 8.0), 218.0, 5.0, hp, hp_color)

	var st := clampf(player.stamina_ratio(), 0.0, 1.0)
	_bar(canvas, Vector2(x, y + 20.0), 158.0, 2.5, st, Color(0.62, 0.78, 0.86, 0.72 if st > 0.05 else 0.3))

	# Estado de postura discreto.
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

func _draw_inventory(canvas: Control, _w: float, h: float) -> void:
	var x := 44.0
	var base := h - 98.0
	_panel(canvas, Rect2(x - 18.0, base - 52.0, 196.0, 98.0))
	_text(canvas, Vector2(x, base - 20.0), "INVENTÁRIO", 10, C_FAINT, 1.6)
	_item_row(canvas, Vector2(x, base), "1", "GARRAFA", player.bottles, player.selected_item == 0)
	_item_row(canvas, Vector2(x, base + 25.0), "2", "TIJOLO", player.bricks, player.selected_item == 1)
	if player.is_aiming:
		_text(canvas, Vector2(x, base + 54.0), "ARREMESSO DISPONÍVEL  ·  BOTÃO ESQUERDO", 9, C_DIM, 1.1)

func _item_row(canvas: Control, pos: Vector2, key: String, label: String, count: int, selected: bool) -> void:
	if selected:
		canvas.draw_rect(Rect2(pos + Vector2(-12.0, -12.0), Vector2(3.0, 18.0)), C_AMBER)
	var key_color := C_AMBER if selected else C_FAINT
	var label_color := C_INK if selected else C_DIM
	_text(canvas, pos, key, 11, key_color, 1.1)
	_text(canvas, pos + Vector2(16.0, 0.0), label, 11, label_color, 1.3)
	var count_text := "×%d" % count
	var count_w := _font.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	_text(canvas, pos + Vector2(16.0 + 92.0 - count_w, 0.0), count_text, 11, label_color, 1.1)

func _draw_objective(canvas: Control, w: float, _h: float) -> void:
	var remaining := 0
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		if not node.is_queued_for_deletion():
			remaining += 1
	var dist := 0.0
	if world:
		dist = player.global_position.distance_to(world.extraction_position)

	var right_x := w - 44.0
	_panel(canvas, Rect2(right_x - 276.0, 24.0, 294.0, 76.0))
	_text_right(canvas, right_x, 42.0, "OBJETIVO", 10, C_FAINT, 1.6)
	if remaining > 0:
		_text_right(canvas, right_x, 62.0, "INFECTADOS  %d" % remaining, 14, C_INK, 1.4)
		_text_right(canvas, right_x, 80.0, "EXTRAÇÃO  %d m" % int(dist), 10, C_DIM, 1.2)
	else:
		_text_right(canvas, right_x, 62.0, "SINAL VERDE ATIVO", 14, C_GREEN, 1.4)
		_text_right(canvas, right_x, 80.0, "EXTRAÇÃO  %d m" % int(dist), 10, C_DIM, 1.2)

func _draw_reticle(canvas: Control, w: float, h: float) -> void:
	var center := Vector2(w * 0.5, h * 0.5)
	var awareness: float = float(player.nearest_threat_awareness())
	var col := Color(0.9, 0.89, 0.8, 0.55)
	if awareness > 0.08:
		col = C_AMBER.lerp(C_RED, clampf((awareness - 0.35) / 0.65, 0.0, 1.0))
		col.a = 0.85
	if player.is_aiming:
		canvas.draw_circle(center, 1.7, col)
		var gap := 7.0
		var ln := 7.0
		canvas.draw_line(center + Vector2(-gap - ln, 0.0), center + Vector2(-gap, 0.0), col, 1.2)
		canvas.draw_line(center + Vector2(gap, 0.0), center + Vector2(gap + ln, 0.0), col, 1.2)
		canvas.draw_line(center + Vector2(0.0, -gap - ln), center + Vector2(0.0, -gap), col, 1.2)
		canvas.draw_line(center + Vector2(0.0, gap), center + Vector2(0.0, gap + ln), col, 1.2)
	else:
		canvas.draw_circle(center, 1.3, Color(0.9, 0.89, 0.8, 0.32))

	if awareness > 0.04 and not player.dead:
		var ring := Color(0.95, 0.66, 0.3, 0.18 + awareness * 0.6)
		canvas.draw_arc(center, 33.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(awareness, 0.0, 1.0), 42, ring, 2.0, true)

func _draw_prompts(canvas: Control, w: float, h: float) -> void:
	var y := h - 146.0
	if player.takedown_available and not player.dead:
		_text_centered(canvas, w * 0.5, y - 24.0, "[F]  EXECUÇÃO SILENCIOSA", 13, C_RED, 1.5)
	elif player.interaction_text != "":
		_text_centered(canvas, w * 0.5, y - 24.0, "[E]  " + player.interaction_text.to_upper(), 12, C_INK, 1.3)

	if player.has_active_message():
		_text_centered(canvas, w * 0.5, y, player.hud_message, 13, C_INK, 1.1)

	if player.is_crouching and not player.listening and not player.dead:
		_text_centered(canvas, w * 0.5, h - 34.0, "Q  ESCUTA", 9, C_FAINT, 1.4)

# ---------------------------------------------------------------------------
# Telas
# ---------------------------------------------------------------------------

func _draw_intro(canvas: Control, w: float, h: float) -> void:
	var fade := clampf(_intro_time / 2.2, 0.0, 1.0)
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.01, 0.014, 0.012, 0.82 * fade))
	var cx := w * 0.5
	var top := h * 0.5 - 190.0
	_text_centered(canvas, cx, top, "CIDADE SILENCIOSA", 44, Color(C_INK.r, C_INK.g, C_INK.b, fade), 2.0)
	canvas.draw_line(Vector2(cx - 130.0, top + 18.0), Vector2(cx + 130.0, top + 18.0), Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.5 * fade), 1.0)
	_text_centered(canvas, cx, top + 44.0, "A rua pertence a eles. O sinal verde é a saída.", 13, Color(C_DIM.r, C_DIM.g, C_DIM.b, fade), 1.1)

	_draw_controls(canvas, cx - 196.0, top + 88.0, fade)
	_text_centered(canvas, cx, h - 64.0, "H  CONTROLES     ·     R  RECOMEÇAR", 10, Color(C_FAINT.r, C_FAINT.g, C_FAINT.b, fade), 1.6)

func _draw_help(canvas: Control, w: float, h: float) -> void:
	var panel := Rect2(w * 0.5 - 300.0, h * 0.5 - 210.0, 600.0, 420.0)
	canvas.draw_rect(panel, C_PANEL)
	canvas.draw_rect(panel, Color(0.94, 0.67, 0.32, 0.35), false, 1.0)
	_text_centered(canvas, w * 0.5, panel.position.y + 42.0, "CONTROLES", 18, C_INK, 2.0)
	_draw_controls(canvas, panel.position.x + 48.0, panel.position.y + 82.0, 1.0)
	_text_centered(canvas, w * 0.5, panel.position.y + panel.size.y - 26.0, "H  FECHAR", 10, C_FAINT, 1.4)

func _draw_controls(canvas: Control, x: float, y: float, alpha: float) -> void:
	var rows := [
		["WASD", "Mover"],
		["SHIFT", "Correr"],
		["CTRL / C", "Agachar"],
		["ESPAÇO", "Saltar"],
		["BOTÃO DIREITO", "Mirar"],
		["BOTÃO ESQUERDO", "Arremessar"],
		["Q", "Escuta (agachado)"],
		["E", "Recolher item"],
		["F", "Execução pelas costas"],
		["1 / 2", "Garrafa / Tijolo"],
	]
	var col_w := 300.0
	for i in rows.size():
		var col := i / 5
		var row := i % 5
		var px := x + float(col) * col_w
		var py := y + float(row) * 27.0
		var key: String = rows[i][0]
		var label: String = rows[i][1]
		_text(canvas, Vector2(px, py), key, 10, Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, alpha * 0.9), 1.2)
		_text(canvas, Vector2(px + 150.0, py), label, 11, Color(C_DIM.r, C_DIM.g, C_DIM.b, alpha), 1.1)

func _draw_death(canvas: Control, w: float, h: float) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.03, 0.008, 0.006, 0.78))
	var cx := w * 0.5
	var cy := h * 0.5
	_text_centered(canvas, cx, cy - 24.0, "VOCÊ MORREU", 42, Color(0.86, 0.3, 0.2, 0.96), 2.4)
	_text_centered(canvas, cx, cy + 18.0, "A rua cobrou mais uma vida.", 13, C_DIM, 1.1)
	_text_centered(canvas, cx, cy + 74.0, "[R]  RECOMEÇAR", 12, C_INK, 1.8)

func _draw_victory(canvas: Control, w: float, h: float) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.006, 0.03, 0.016, 0.8))
	var cx := w * 0.5
	var cy := h * 0.5
	_text_centered(canvas, cx, cy - 24.0, "VOCÊ ATRAVESSOU A QUARENTENA", 32, C_GREEN, 2.0)
	_text_centered(canvas, cx, cy + 18.0, "A rua está em silêncio. Por enquanto.", 13, C_DIM, 1.1)
	_text_centered(canvas, cx, cy + 74.0, "[R]  JOGAR NOVAMENTE", 12, C_INK, 1.8)

# ---------------------------------------------------------------------------
# Helpers de desenho
# ---------------------------------------------------------------------------

func _panel(canvas: Control, rect: Rect2) -> void:
	canvas.draw_rect(rect, C_PANEL_SOFT)
	canvas.draw_line(rect.position + Vector2(0.0, rect.size.y), rect.position + Vector2(rect.size.x, rect.size.y), Color(0.94, 0.67, 0.32, 0.14), 1.0)

func _bar(canvas: Control, pos: Vector2, width: float, height: float, ratio: float, fill: Color) -> void:
	canvas.draw_rect(Rect2(pos, Vector2(width, height)), Color(0.015, 0.017, 0.015, 0.66))
	var inner := Vector2(maxf(0.0, (width - 2.0) * clampf(ratio, 0.0, 1.0)), maxf(1.0, height - 2.0))
	if inner.x > 0.0:
		canvas.draw_rect(Rect2(pos + Vector2(1.0, 1.0), inner), fill)
	canvas.draw_line(pos + Vector2(width, 0.0), pos + Vector2(width, -2.0), C_FAINT, 1.0)

func _text(canvas: Control, pos: Vector2, text: String, size: int, color: Color, spacing: float = 1.0) -> void:
	canvas.draw_string(_font, pos + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(C_SHADOW.r, C_SHADOW.g, C_SHADOW.b, color.a * 0.7))
	if is_equal_approx(spacing, 1.0):
		canvas.draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	else:
		_spaced_text(canvas, pos, text, size, color, spacing)

func _text_right(canvas: Control, right_x: float, y: float, text: String, size: int, color: Color, spacing: float = 1.0) -> void:
	var width := _spaced_width(text, size, spacing)
	_text(canvas, Vector2(right_x - width, y), text, size, color, spacing)

func _text_centered(canvas: Control, center_x: float, y: float, text: String, size: int, color: Color, spacing: float = 1.0) -> void:
	var width := _spaced_width(text, size, spacing)
	_text(canvas, Vector2(center_x - width * 0.5, y), text, size, color, spacing)

func _draw_centered(canvas: Control, center_x: float, y: float, text: String, size: int, color: Color, spacing: float = 1.0) -> void:
	_text_centered(canvas, center_x, y, text, size, color, spacing)

func _spaced_width(text: String, size: int, spacing: float) -> float:
	if is_equal_approx(spacing, 1.0):
		return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var total := 0.0
	for i in text.length():
		total += _font.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing
	return maxf(0.0, total - spacing)

func _spaced_text(canvas: Control, pos: Vector2, text: String, size: int, color: Color, spacing: float) -> void:
	var cursor := pos
	for i in text.length():
		var ch := text[i]
		canvas.draw_string(_font, cursor + Vector2(1.0, 1.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(C_SHADOW.r, C_SHADOW.g, C_SHADOW.b, color.a * 0.7))
		canvas.draw_string(_font, cursor, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
		cursor.x += _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing
