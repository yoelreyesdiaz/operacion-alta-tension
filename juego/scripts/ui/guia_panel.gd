class_name GuiaPanel
extends Control
## Tarjeta de instrucciones a pantalla completa (pausa el juego). Se cierra con E, Enter o ESC.
## `pasos`: [color, etiqueta, texto]. Emite `closed` al cerrarse.

signal closed

var titulo := ""
var pasos: Array = []
var _t := 0.0
var _done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _input(event: InputEvent) -> void:
	if _done or _t < 0.4:
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	if _done:
		return
	_done = true
	var hud := get_tree().get_first_node_in_group("hud")
	if hud and hud.get("_overlay") == self:
		hud.close_overlay()
	else:
		queue_free()
	closed.emit()


func _draw() -> void:
	var font := get_theme_default_font()
	draw_rect(Rect2(0, 0, 426, 240), Color(0, 0, 0, 0.55))
	var h := 34.0 + pasos.size() * 24.0
	var r := Rect2(14, (240 - h) / 2.0, 398, h)
	draw_rect(r, GameState.C_PANEL)
	draw_rect(r, GameState.C_YELLOW, false, 1.0)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 14)), GameState.C_YELLOW)
	draw_string(font, r.position + Vector2(5, 11), titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GameState.C_BG)
	var y := r.position.y + 20
	for p: Array in pasos:
		draw_rect(Rect2(r.position.x + 6, y + 1, 22, 9), p[0])
		draw_string(font, Vector2(r.position.x + 7, y + 9), p[1], HORIZONTAL_ALIGNMENT_LEFT, 21, 12, GameState.C_BG)
		draw_multiline_string(font, Vector2(r.position.x + 33, y + 9), p[2], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 38, 12, 2,
			Color.WHITE)
		y += 24
	if _t > 0.4 and int(_t * 2.0) % 2 == 0:
		draw_string(font, Vector2(r.end.x - 86, r.end.y - 4), "[E] Entendido", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GameState.C_YELLOW)
