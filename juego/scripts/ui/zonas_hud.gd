class_name ZonasHud
extends Control
## Cuarto de seguridad: lectura en pantalla del tablero de zonas para que el jugador sepa qué
## encender. Arriba a la derecha, siempre durante el arranque: carga contra el límite, avance
## del arranque y cada zona con su tipo (obligatoria, carnada o puerta) y si está encendida.
## Junto al tablero, además, una tarjeta que explica qué hace cada tipo.

const C_OBL := Color("3ecf6e")
const C_CAR := Color("f2b81c")
const C_PTA := Color("d0342c")
const SHORT := {"pasillo_norte": "Pasillo N.", "sala_control": "S. control", "servicios": "Servicios",
	"taller": "Taller", "bodega": "Bodega", "comedor": "Comedor", "maquinas": "Máquinas",
	"puerta_blindada": "P.blindada"}
const TAG := {"obligatoria": "OBL", "carnada": "CAR", "puerta": "PTA"}
## Qué tan cerca del tablero se muestra la tarjeta de ayuda.
const NEAR_BOARD := 90.0

var lv: Node


static func type_color(tipo: String) -> Color:
	match tipo:
		"obligatoria":
			return C_OBL
		"carnada":
			return C_CAR
	return C_PTA


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	visible = lv != null and lv.state in ["arranque", "atrapado"] and not Radio.active
	queue_redraw()


func near_board() -> bool:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	return p != null and p.global_position.distance_to(lv.TABLERO_FOOT) < NEAR_BOARD


func _draw() -> void:
	if lv == null:
		return
	var font := get_theme_default_font()
	var z: ZonasModel = lv.zonas
	var x := 300.0
	var y := 22.0
	var w := 122.0
	var ids := z.ids()
	var h := 40.0 + ids.size() * 10.0
	draw_rect(Rect2(x, y, w, h), Color(GameState.C_BG, 0.82))
	draw_rect(Rect2(x, y, w, h), GameState.C_LINE, false, 1.0)
	draw_string(font, Vector2(x + 4, y + 10), "TABLERO DE ZONAS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GameState.C_TEXT)
	# Carga contra el límite
	var load_kw := z.total()
	var over := load_kw > z.capacity
	var ratio := clampf(load_kw / z.capacity, 0.0, 1.0)
	var bar := Rect2(x + 4, y + 14, 70, 6)
	draw_rect(bar, Color("2b303b"))
	var col := GameState.C_RED if over or z.tripped else (GameState.C_YELLOW if ratio > 0.84 else GameState.C_GREEN)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), col)
	draw_string(font, Vector2(x + 78, y + 21), "%d/%d kW" % [roundi(load_kw), roundi(z.capacity)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		col if z.tripped or over else GameState.C_TEXT)
	# Arranque
	var br := z.boot_ratio()
	draw_string(font, Vector2(x + 4, y + 32), "ARRANQUE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GameState.C_DIM)
	draw_rect(Rect2(x + 52, y + 26, 44, 5), Color("2b303b"))
	draw_rect(Rect2(x + 52, y + 26, 44 * br, 5), GameState.C_BLUE)
	draw_string(font, Vector2(x + 99, y + 32), "%d%%" % roundi(br * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GameState.C_BLUE)
	if z.tripped and int(Time.get_ticks_msec() / 300) % 2 == 0:
		draw_rect(Rect2(x, y + h, w, 12), Color(GameState.C_RED, 0.85))
		draw_string(font, Vector2(x + 4, y + h + 10), "¡SALTÓ EL PRINCIPAL!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	# Zonas
	var ry := y + 38.0
	for id: String in ids:
		var zd := z.zone(id)
		var tipo := String(zd["tipo"])
		var tc := type_color(tipo)
		var on := z.is_on(id)
		var powered := z.powered(id)
		draw_rect(Rect2(x + 4, ry + 1, 17, 8), tc if on else Color(tc, 0.28))
		draw_string(font, Vector2(x + 5, ry + 9), TAG[tipo], HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			GameState.C_BG if on else Color(tc, 0.9))
		draw_string(font, Vector2(x + 24, ry + 9), SHORT.get(id, String(zd["nombre"])), HORIZONTAL_ALIGNMENT_LEFT, 70, 12,
			Color.WHITE if powered else GameState.C_DIM)
		draw_string(font, Vector2(x + 96, ry + 9), "%d" % roundi(float(zd["carga"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GameState.C_DIM)
		draw_circle(Vector2(x + 113, ry + 5), 2.5, (GameState.C_GREEN if powered else GameState.C_RED) if on else Color("2b303b"))
		ry += 10.0
	if near_board():
		_draw_help(font)


## Tarjeta junto al tablero: qué hace cada tipo de zona y la regla de los 12 kW.
func _draw_help(font: Font) -> void:
	var lines := [
		[C_OBL, "OBL", "Súbelas las 3 para el arranque (10 kW)"],
		[C_CAR, "CAR", "Atrae a los compañeros a ese cuarto"],
		[C_PTA, "PTA", "Cierra la puerta blindada (3 kW)"],
		[GameState.C_TEXT, "MÁX", "12 kW o salta el PRINCIPAL (oeste)"],
	]
	var r := Rect2(8, 132, 288, 52)
	draw_rect(r, Color(GameState.C_BG, 0.85))
	draw_rect(r, GameState.C_YELLOW, false, 1.0)
	for i in lines.size():
		var l: Array = lines[i]
		var yy := r.position.y + 4 + i * 12
		draw_rect(Rect2(r.position.x + 4, yy + 1, 19, 9), l[0])
		draw_string(font, Vector2(r.position.x + 5, yy + 9), l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GameState.C_BG)
		draw_string(font, Vector2(r.position.x + 27, yy + 9), l[2], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 30, 12, Color.WHITE)
