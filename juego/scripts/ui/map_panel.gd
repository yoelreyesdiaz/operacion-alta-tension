extends Control
## Plano de papel de la zona actual. Se dibuja a partir del nivel real (tiles y objetos),
## así que siempre coincide con lo que el jugador recorre. Al abrir, Leo lo despliega
## en sus manos: sube doblado, se abre en tres paneles y luego a lo alto.

const PAPER := Rect2(3, 3, 420, 226)
const PLAN_BOX := Rect2(17, 16, 300, 200)  # área del dibujo dentro del papel
const SIDE_X := 322  # columna de simbología (desde el borde del papel)
const LEGEND := {"leo": "Leo (tú)", "objetivo": "Objetivo", "edificio": "Edificio", "malla": "Malla",
	"interruptor": "Interruptor", "barra": "Barra", "cable": "Cable subt.", "evacuacion": "Evacuación",
	"cuadrilla": "Cuadrilla", "peligro": "Peligro", "luz": "Con luz", "puerta": "Puerta",
	"cerrada": "Cerrada", "camara": "Cámara"}
## Muebles y equipo de interiores: se dibujan como un rectángulo en planta.
const FURNITURE := ["banco_taller", "maquina", "estante", "cajas", "archivero", "rack", "consola",
	"consola_seguridad", "mesa_comedor", "tablero_zonas", "medidor", "principal_on", "principal_off",
	"rack_tierras", "cuchillas_cerradas", "cuchillas_abiertas", "silla"]
const OPEN_TIME := 0.55
const CLOSE_SPEED := 1.7

const C_PAPER := Color8(226, 212, 172)
const C_PAPER_D := Color8(196, 180, 138)
const C_PAPER_L := Color8(238, 228, 196)
const C_INK := Color8(52, 46, 40)
const C_INK_L := Color8(120, 108, 88)
const C_BLUE_INK := Color8(58, 78, 112)
const C_PEN := Color8(196, 40, 34)
const C_GLOVE := Color8(242, 184, 28)
const C_GLOVE_D := Color8(185, 134, 18)
const C_SLEEVE := Color8(185, 167, 122)
const C_OUT := Color8(11, 13, 18)

enum { GRAVA, GRAVA_B, ASFALTO, ASFALTO_L, CONCRETO, LOSETA, MURO, MALLA, CHARCO, FRANJA, LEJANA, BARDA }

## La hoja se genera una sola vez por partida (es costosa de pintar).
static var _paper_cache: ImageTexture

var _t := 0.0
var _open := 0.0  # 0 doblado .. 1 abierto
var _closing := false
var _on_closed: Callable
var _paper_tex: ImageTexture
var _plan_tex: ImageTexture
var _plan_pos := Vector2.ZERO
var _scale := 1.0  # píxeles del plano por píxel del mundo
var _info := {}
var _has_plan := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _paper_cache == null:
		_paper_cache = ImageTexture.create_from_image(_paper_image())
	_paper_tex = _paper_cache
	_build_plan()
	AudioManager.play("papel", -4.0, 0.05)


## Pliega el plano y luego llama `done` (lo usa el HUD al cerrar).
func fold(done: Callable) -> void:
	if _closing:
		return
	_closing = true
	_on_closed = done
	AudioManager.play("papel", -8.0, 0.05)


func _process(delta: float) -> void:
	delta = minf(delta, 1.0 / 30.0)  # sin saltos si un cuadro tarda (p. ej. al construir el plano)
	_t += delta
	if _closing:
		_open = max(0.0, _open - delta * CLOSE_SPEED / OPEN_TIME)
		if _open <= 0.0 and _on_closed.is_valid():
			var cb := _on_closed
			_on_closed = Callable()
			cb.call()
	else:
		_open = min(1.0, _open + delta / OPEN_TIME)
	queue_redraw()


# ------------------------------------------------------------------ construcción
func _level() -> Node:
	return get_tree().current_scene


func _build_plan() -> void:
	var lvl := _level()
	if lvl == null or not lvl.has_method("map_info"):
		return
	_info = lvl.map_info()
	var tiles := lvl.get("_tiles") as TileMapLayer
	var ents := lvl.get("_entities") as Node2D
	if tiles == null:
		return
	var used := tiles.get_used_rect()
	var ts: int = tiles.tile_set.tile_size.x
	var px := int(floor(min(PLAN_BOX.size.x / used.size.x, PLAN_BOX.size.y / used.size.y)))
	px = max(px, 2)
	_scale = float(px) / ts
	var img := Image.create(used.size.x * px, used.size.y * px, false, Image.FORMAT_RGBA8)
	for ty in used.size.y:
		for tx in used.size.x:
			var at := tiles.get_cell_atlas_coords(Vector2i(tx, ty) + used.position)
			if at.x < 0:
				continue
			_paint_tile(img, tx * px, ty * px, px, at.y * 8 + at.x)
	if ents:
		for b in ents.get_children():
			if b is StaticBody2D:
				for c in b.get_children():
					if c is Sprite2D:
						_paint_prop(img, c, b.position)
						break
	_plan_tex = ImageTexture.create_from_image(img)
	_plan_pos = (PLAN_BOX.position + Vector2((PLAN_BOX.size.x - img.get_width()) / 2.0, 0)).floor()
	_has_plan = true


func _hash(x: int, y: int) -> int:
	return absi((x * 73856093) ^ (y * 19349663)) % 997


func _paint_tile(img: Image, x0: int, y0: int, s: int, id: int) -> void:
	for v in s:
		for u in s:
			var x := x0 + u
			var y := y0 + v
			var h := _hash(x, y)
			var c := Color(0, 0, 0, 0)
			match id:
				GRAVA, GRAVA_B:
					if h % 29 == 0:
						c = Color(C_INK_L, 0.45)
				ASFALTO:
					c = Color8(170, 160, 138) if h % 11 else Color8(158, 148, 126)
				ASFALTO_L:
					c = Color8(170, 160, 138)
					if u >= s / 2 - 1 and u <= s / 2 and v < s / 2:
						c = C_PAPER_L
				CONCRETO:
					c = Color8(214, 202, 168) if (u > 0 and v > 0) else Color8(198, 186, 150)
				LOSETA:
					c = Color8(222, 210, 180) if ((x / 2 + y / 2) % 2) else Color8(212, 199, 167)
				MURO:
					c = C_INK
				BARDA:
					c = Color8(78, 68, 56)
				MALLA:
					if (u + v) % 3 == 0 or (u - v + s) % 3 == 0:
						c = Color(C_INK, 0.75)
				CHARCO:
					c = Color8(150, 168, 176) if h % 7 else Color8(170, 188, 194)
				FRANJA:
					c = Color8(214, 168, 48) if ((x + y) / 2) % 2 else Color8(70, 60, 48)
				LEJANA:
					if (x + y) % 4 == 0:
						c = Color(C_INK_L, 0.35)
			if c.a > 0.0:
				img.set_pixel(x, y, c)


func _rect_px(r: Rect2) -> Rect2i:
	var p := (r.position * _scale).floor()
	var e := ((r.position + r.size) * _scale).ceil()
	return Rect2i(Vector2i(p), Vector2i(e - p))


func _box(img: Image, r: Rect2i, fill: Color, edge: Color, hatch := false) -> void:
	var lim := Rect2i(Vector2i.ZERO, img.get_size())
	r = r.intersection(lim)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var border := x == r.position.x or y == r.position.y or x == r.end.x - 1 or y == r.end.y - 1
			var c := edge if border else fill
			if not border and hatch and (x + y) % 4 == 0:
				c = fill.darkened(0.18)
			img.set_pixel(x, y, c)


func _paint_prop(img: Image, s: Sprite2D, foot: Vector2) -> void:
	var name := s.texture.resource_path.get_file().get_basename()
	var r: Rect2 = s.get_global_transform() * s.get_rect()
	var f := Vector2i((foot * _scale).floor())
	match name:
		"nave_grande", "nave_larga":
			_paint_nave(img, _rect_px(r))
		"oficina":
			_paint_rooms(img, _rect_px(r), 3)
		"caseta_blanca":
			_paint_rooms(img, _rect_px(r), 2)
		"trafo":
			_paint_trafo(img, _rect_px(r.grow_individual(-r.size.x * 0.12, -r.size.y * 0.45, -r.size.x * 0.12, 0)))
		"tsa_off", "tsa_on", "gabinete", "escritorio", "camioneta":
			_box(img, _rect_px(r.grow_individual(0, -r.size.y * 0.35, 0, 0)), Color8(150, 138, 112), C_INK)
		_ when name in FURNITURE:
			_box(img, _rect_px(r.grow_individual(0, -r.size.y * 0.4, 0, 0)), Color8(184, 170, 140), C_INK_L)
		"tanque":
			_paint_tank(img, _rect_px(r.grow_individual(0, -r.size.y * 0.3, 0, 0)))
		"interruptor_potencia":
			# Símbolo de interruptor: cuadro con diagonal, sobre su base
			_box(img, Rect2i(f + Vector2i(-2, -4), Vector2i(5, 5)), C_PAPER_L, C_BLUE_INK)
			for k in 3:
				_dot(img, f + Vector2i(-1 + k, -1 - k), C_BLUE_INK)
		"poste_on", "poste_off":
			_dot(img, f, C_INK)
			_dot(img, f + Vector2i(1, 0), C_INK)
			_dot(img, f + Vector2i(0, -1), C_INK_L)
		"porton_cerrado", "porton_abierto":
			var g := _rect_px(Rect2(r.position.x, foot.y - 6, r.size.x, 6))
			_box(img, g, Color8(176, 74, 50), Color8(120, 44, 30))


## Nave industrial vista desde arriba: lámina acanalada, cumbrera al centro y fachada con portones.
func _paint_nave(img: Image, r: Rect2i) -> void:
	_box(img, r, Color8(184, 172, 144), C_INK)
	var mid := r.position.y + r.size.y / 2
	for y in range(r.position.y + 1, r.end.y - 1):
		for x in range(r.position.x + 1, r.end.x - 1):
			if (x - r.position.x) % 3 == 0:
				_dot(img, Vector2i(x, y), Color8(160, 148, 120))
	for x in range(r.position.x + 1, r.end.x - 1):
		_dot(img, Vector2i(x, mid), C_INK_L)
	# Fachada sur más oscura y portones abiertos
	for x in range(r.position.x + 1, r.end.x - 1):
		_dot(img, Vector2i(x, r.end.y - 2), Color8(120, 108, 88))
	var doors := maxi(2, r.size.x / 30)
	for i in doors:
		var dx := r.position.x + int((i + 0.5) * r.size.x / doors) - 3
		for k in 6:
			_dot(img, Vector2i(dx + k, r.end.y - 1), C_PAPER_L)
			_dot(img, Vector2i(dx + k, r.end.y - 2), C_PAPER_L)


## Edificio con planta interior: cuartos, muros, puertas y ventanas.
func _paint_rooms(img: Image, r: Rect2i, rooms: int) -> void:
	_box(img, r, Color8(218, 208, 180), C_INK)
	var hall := r.position.y + int(r.size.y * 0.62)
	for x in range(r.position.x, r.end.x):
		_dot(img, Vector2i(x, hall), C_INK)
	for i in range(1, rooms):
		var x := r.position.x + i * r.size.x / rooms
		for y in range(r.position.y, hall):
			_dot(img, Vector2i(x, y), C_INK)
		# puerta de cada cuarto al pasillo
		_dot(img, Vector2i(x - 3, hall), C_PAPER_L)
		_dot(img, Vector2i(x - 4, hall), C_PAPER_L)
	_dot(img, Vector2i(r.end.x - 4, hall), C_PAPER_L)
	_dot(img, Vector2i(r.end.x - 5, hall), C_PAPER_L)
	# Ventanas en el muro norte
	for x in range(r.position.x + 3, r.end.x - 3, 5):
		_dot(img, Vector2i(x, r.position.y), Color8(120, 150, 170))
		_dot(img, Vector2i(x + 1, r.position.y), Color8(120, 150, 170))
	# Puerta principal al centro de la fachada, con su abatimiento
	var cx := r.position.x + r.size.x / 2
	for k in range(-2, 3):
		_dot(img, Vector2i(cx + k, r.end.y - 1), C_PAPER_L)
	for k in 4:
		_dot(img, Vector2i(cx - 2 + k, r.end.y - 2 - k), C_INK_L)


## Transformador: tanque con aletas de radiador a los lados y tres boquillas arriba.
func _paint_trafo(img: Image, r: Rect2i) -> void:
	_box(img, r, Color8(150, 138, 112), C_INK)
	for y in range(r.position.y + 1, r.end.y - 1, 2):
		for k in 2:
			_dot(img, Vector2i(r.position.x - 1 - k, y), C_INK)
			_dot(img, Vector2i(r.end.x + k, y), C_INK)
	for i in 3:
		var bx := r.position.x + (i + 1) * r.size.x / 4
		_dot(img, Vector2i(bx, r.position.y - 1), C_INK)
		_dot(img, Vector2i(bx, r.position.y - 2), C_BLUE_INK)
	# Símbolo de devanados (dos círculos encimados)
	var c := Vector2(r.get_center())
	for off in [-2.0, 2.0]:
		for a in 16:
			var p := c + Vector2(off, 0) + Vector2.from_angle(a * TAU / 16) * 2.6
			_dot(img, Vector2i(p.round()), C_INK)


func _paint_tank(img: Image, rr: Rect2i) -> void:
	var c := Vector2(rr.get_center())
	var rad: float = mini(rr.size.x, rr.size.y) / 2.0
	for y in range(rr.position.y, rr.end.y):
		for x in range(rr.position.x, rr.end.x):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d <= rad:
				var col := Color8(184, 172, 144)
				if d > rad - 1.0:
					col = C_INK
				elif absf(d - rad * 0.55) < 0.5:
					col = C_INK_L
				_dot(img, Vector2i(x, y), col)
	_dot(img, Vector2i(c.floor()), C_INK)
	for k in 3:  # válvula de salida
		_dot(img, Vector2i(int(c.x + rad + k), int(c.y)), C_INK)


func _dot(img: Image, p: Vector2i, c: Color) -> void:
	if Rect2i(Vector2i.ZERO, img.get_size()).has_point(p):
		img.set_pixel(p.x, p.y, c)


## Hoja de papel: fibra, bordes gastados, manchas de lluvia y dobleces (3 x 2 paneles).
func _paper_image() -> Image:
	var w := int(PAPER.size.x)
	var h := int(PAPER.size.y)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var drops: Array = []
	for i in 7:
		drops.append([Vector2(rng.randf_range(20, w - 20), rng.randf_range(20, h - 20)), rng.randf_range(3, 8)])
	for y in h:
		for x in w:
			var c := C_PAPER
			var n := _hash(x, y)
			if n % 9 == 0:
				c = c.darkened(0.04)
			elif n % 13 == 0:
				c = c.lightened(0.05)
			var edge: int = min(min(x, w - 1 - x), min(y, h - 1 - y))
			if edge < 3:
				c = c.darkened(0.06 * (3 - edge))
			for d: Array in drops:
				var dd: float = Vector2(x, y).distance_to(d[0])
				if dd < d[1]:
					c = c.darkened(0.07 if dd > d[1] - 1.5 else 0.03)
			img.set_pixel(x, y, c)
	# Esquinas mordidas
	for p: Vector2i in [Vector2i(0, 0), Vector2i(w - 1, 0), Vector2i(0, h - 1), Vector2i(w - 1, h - 1)]:
		img.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
	return img


# ------------------------------------------------------------------ dibujo
func _draw() -> void:
	var k := _ease(_open)
	draw_rect(Rect2(0, 0, 426, 240), Color(GameState.C_BG, 0.62 * k))
	var bob := Vector2(0, roundf(sin(_t * 1.7)) if _open >= 1.0 else 0.0)
	var r := _paper_rect(_open)
	r.position += bob
	if _open < 1.0:
		_draw_folding(r)
	else:
		_draw_open(r.position - PAPER.position)
	_draw_hands(r)


func _ease(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


## Rectángulo del papel según el avance: sube doblado (1/3 x 1/2), se abre a lo ancho y luego a lo alto.
func _paper_rect(t: float) -> Rect2:
	var a := clampf(t / 0.3, 0.0, 1.0)
	var b := clampf((t - 0.3) / 0.35, 0.0, 1.0)
	var c := clampf((t - 0.65) / 0.35, 0.0, 1.0)
	var w := lerpf(PAPER.size.x / 3.0, PAPER.size.x, _ease(b))
	var h := lerpf(PAPER.size.y / 2.0, PAPER.size.y, _ease(c))
	var center := PAPER.get_center()
	var cy := lerpf(240.0 + h / 2.0, center.y + PAPER.size.y / 4.0 * (1.0 - _ease(c)), _ease(a))
	return Rect2(Vector2(center.x - w / 2.0, cy - h / 2.0).round(), Vector2(w, h).round())


func _draw_folding(r: Rect2) -> void:
	draw_rect(r.grow(1), C_OUT)
	draw_texture_rect(_paper_tex, r, false)
	# Paneles en acordeón: cada pliegue con su sombra según qué tan abierto va.
	var cols := 3
	var rows := 2 if r.size.y > PAPER.size.y * 0.55 else 1
	for i in cols:
		for j in rows:
			var cell := Rect2(r.position + Vector2(r.size.x * i / cols, r.size.y * j / rows),
				Vector2(r.size.x / cols, r.size.y / rows))
			var shade := 0.22 * (1.0 - r.size.x / PAPER.size.x) if i % 2 == 1 else 0.0
			if rows == 2 and j == 1:
				shade += 0.18 * (1.0 - r.size.y / PAPER.size.y)
			if shade > 0.0:
				draw_rect(cell, Color(0, 0, 0, shade))
	for i in range(1, cols):
		var x := roundf(r.position.x + r.size.x * i / cols)
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), C_PAPER_D, 1.0)
	if rows == 2:
		var y := roundf(r.position.y + r.size.y / 2.0)
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), C_PAPER_D, 1.0)


func _draw_open(off: Vector2) -> void:
	var font := get_theme_default_font()
	var r := Rect2(PAPER.position + off, PAPER.size)
	draw_rect(r.grow(1), C_OUT)
	draw_texture(_paper_tex, r.position)
	draw_rect(Rect2(r.position + Vector2(3, 3), r.size - Vector2(6, 6)), C_INK_L, false, 1.0)
	if not _has_plan:
		draw_string(font, r.position + Vector2(12, 30), "Sin plano de esta área.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK_L)
	else:
		var pp := _plan_pos + off
		var size := Vector2(_plan_tex.get_size())
		draw_rect(Rect2(pp, size).grow(1), C_INK, false, 1.0)
		draw_texture(_plan_tex, pp)
		_draw_grid(pp, size, font)
		_draw_lines(pp)
		_draw_interior(pp)
		for e: Array in _info.get("etiquetas", []):
			var p: Vector2 = pp + (e[0] as Vector2) * _scale
			var txt: String = e[1]
			var col := C_PEN if e.size() > 2 and e[2] == "peligro" else C_INK
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var lx := clampf(p.x - tw / 2.0, pp.x + 2, pp.x + size.x - tw - 2)
			var ly := clampf(p.y + 4, pp.y + 9, pp.y + size.y - 2)
			draw_string(font, Vector2(lx, ly).round(), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		_draw_crew(pp)
		_draw_marks(pp)
		_draw_compass(pp + Vector2(size.x - 12, 16), font)
		_draw_scale_bar(Vector2(pp.x + 14, r.end.y - 5), font)
	draw_string(font, Vector2(_plan_pos.x + off.x + 124, r.end.y - 4), "[M] Doblar mapa", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK_L)
	_draw_side(r, font)
	# Dobleces del papel encima de todo (el plano estuvo doblado en 3 x 2)
	for i in [1, 2]:
		var x := roundf(r.position.x + r.size.x * i / 3.0)
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.10), 1.0)
		draw_line(Vector2(x + 1, r.position.y), Vector2(x + 1, r.end.y), Color(1, 1, 1, 0.10), 1.0)
	var y := roundf(r.position.y + r.size.y / 2.0)
	draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0, 0, 0, 0.10), 1.0)
	draw_line(Vector2(r.position.x, y + 1), Vector2(r.end.x, y + 1), Color(1, 1, 1, 0.10), 1.0)


## Cuadrícula de referencia (A, B, C… / 1, 2, 3…) cada 10 m, como en los planos de obra.
func _draw_grid(pp: Vector2, size: Vector2, font: Font) -> void:
	var cell := 10.0 * 16.0 * _scale  # 10 tiles de 16 px = 10 m
	var cols := int(ceil(size.x / cell))
	var rows := int(ceil(size.y / cell))
	for i in cols:
		var x := pp.x + i * cell
		if i > 0:
			draw_line(Vector2(x, pp.y - 3), Vector2(x, pp.y - 1), C_INK_L, 1.0)
		var cx := minf(x + cell / 2.0, pp.x + size.x - 3) - 3
		draw_string(font, Vector2(cx, pp.y - 2).round(), char(65 + i), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK_L)
	for j in rows:
		var yy := pp.y + j * cell
		if j > 0:
			draw_line(Vector2(pp.x - 3, yy), Vector2(pp.x - 1, yy), C_INK_L, 1.0)
		var cy := minf(yy + cell / 2.0, pp.y + size.y - 3) + 4
		draw_string(font, Vector2(pp.x - 8, cy).round(), str(j + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK_L)


## Trazos del plano que no son objetos: barras, cable subterráneo y ruta de evacuación.
func _draw_lines(pp: Vector2) -> void:
	for l: Dictionary in _info.get("lineas", []):
		var pts := PackedVector2Array()
		for p: Vector2 in l["puntos"]:
			pts.append((pp + p * _scale).round() + Vector2(0.5, 0.5))
		match l["tipo"]:
			"barra":
				draw_polyline(pts, C_BLUE_INK, 2.0)
			"cable":
				_dashed(pts, C_BLUE_INK, 2.0, 2.0)
			"evacuacion":
				_dashed(pts, Color8(46, 128, 70), 4.0, 2.0)
				var a := pts[pts.size() - 1]
				var d := (a - pts[pts.size() - 2]).normalized()
				var n := Vector2(-d.y, d.x)
				draw_colored_polygon(PackedVector2Array([a + d * 2, a - d * 4 + n * 3, a - d * 4 - n * 3]), Color8(46, 128, 70))


## Interiores: cuartos con luz (rayado amarillo), puertas abiertas/cerradas y cámaras.
func _draw_interior(pp: Vector2) -> void:
	for r: Rect2 in _info.get("luz", []):
		var rr := Rect2((pp + r.position * _scale).round(), (r.size * _scale).round())
		draw_rect(rr, Color(1.0, 0.85, 0.25, 0.22))
		var k := 0.0
		while k < rr.size.x + rr.size.y:
			var a := rr.position + Vector2(minf(k, rr.size.x), maxf(0.0, k - rr.size.x))
			var b := rr.position + Vector2(maxf(0.0, k - rr.size.y), minf(k, rr.size.y))
			draw_line(a, b, Color(0.85, 0.62, 0.1, 0.35), 1.0)
			k += 6.0
	for d: Array in _info.get("puertas", []):
		var p: Vector2 = (pp + (d[0] as Vector2) * _scale).round()
		if d[1]:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color8(46, 128, 70), false, 1.0)
		else:
			draw_rect(Rect2(p - Vector2(3, 2), Vector2(6, 4)), C_PEN)
	for c: Vector2 in _info.get("camaras", []):
		_cam_icon((pp + c * _scale).round())


func _cam_icon(p: Vector2) -> void:
	draw_rect(Rect2(p + Vector2(-3, -2), Vector2(5, 4)), C_BLUE_INK)
	draw_colored_polygon(PackedVector2Array([p + Vector2(2, -1), p + Vector2(4, -3), p + Vector2(4, 3), p + Vector2(2, 1)]), C_BLUE_INK)


func _dashed(pts: PackedVector2Array, col: Color, on: float, gap: float) -> void:
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var len := a.distance_to(b)
		var d := (b - a) / maxf(len, 0.001)
		var s := 0.0
		while s < len:
			draw_line(a + d * s, a + d * minf(s + on, len), col, 1.0)
			s += on + gap


## Compañeros de la cuadrilla en vivo: punto azul; si ya se convirtieron, una X roja.
func _draw_crew(pp: Vector2) -> void:
	var crew: Variant = _level().get("workers")
	if not crew is Array:
		crew = _level().get("zombies")  # edificio
	if not crew is Array:
		return
	for w: Node2D in crew:
		if not is_instance_valid(w) or not w.visible:
			continue
		var p: Vector2 = (pp + w.global_position * _scale).round()
		if w.get("zombie"):
			draw_line(p + Vector2(-2, -2), p + Vector2(3, 3), C_PEN, 1.0)
			draw_line(p + Vector2(-2, 2), p + Vector2(3, -3), C_PEN, 1.0)
		else:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), C_OUT)
			draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), GameState.C_BLUE)


func _draw_compass(n: Vector2, font: Font) -> void:
	draw_circle(n + Vector2(0, -2), 7.0, Color(C_PAPER, 0.85))
	draw_colored_polygon(PackedVector2Array([n + Vector2(0, -8), n + Vector2(3, 3), n + Vector2(0, 1)]), C_INK)
	draw_polyline(PackedVector2Array([n + Vector2(0, -8), n + Vector2(-3, 3), n + Vector2(0, 1)]), C_INK, 1.0)
	draw_string(font, n + Vector2(-2, -10), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)


## Escala gráfica en tramos de 5 m (los que quepan en unos 60 px).
func _draw_scale_bar(o: Vector2, font: Font) -> void:
	var seg := 5.0 * 16.0 * _scale
	var n := maxi(1, int(60.0 / seg))
	for i in n:
		var rr := Rect2((o + Vector2(i * seg, -3)).round(), Vector2(roundf(seg), 3))
		draw_rect(rr, C_INK if i % 2 == 0 else C_PAPER_L)
		draw_rect(rr, C_INK, false, 1.0)
	draw_string(font, o + Vector2(seg * n + 4, 1), "%d m" % (n * 5), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)


## Objetivo encerrado con pluma roja y Leo marcado donde está parado.
func _draw_marks(pp: Vector2) -> void:
	var target: Variant = _info.get("objetivo")
	if target is Vector2:
		var c: Vector2 = (pp + target * _scale).round()
		for i in 2:
			var rad := 7.0 + i * 0.8
			draw_arc(c + Vector2(i * 0.5, -i * 0.5), rad, -2.6 + i * 0.3, 3.4 + i * 0.2, 18, C_PEN, 1.0)
		draw_line(c + Vector2(8, -7), c + Vector2(13, -12), C_PEN, 1.0)
		draw_line(c + Vector2(13, -12), c + Vector2(16, -12), C_PEN, 1.0)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		var p: Vector2 = (pp + player.global_position * _scale).round()
		if int(_t * 3.0) % 2 == 0:
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), C_OUT)
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), GameState.C_YELLOW)
		else:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), C_OUT)
			draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), GameState.C_YELLOW)


func _draw_side(r: Rect2, font: Font) -> void:
	var x := r.position.x + SIDE_X
	var w := r.size.x - SIDE_X - 8
	var y := r.position.y + 15
	draw_string(font, Vector2(x, y), _info.get("titulo", "PLANO"), HORIZONTAL_ALIGNMENT_LEFT, w, 12, C_INK)
	draw_multiline_string(font, Vector2(x, y + 11), _info.get("subtitulo", ""), HORIZONTAL_ALIGNMENT_LEFT, w, 12, 2, C_INK_L)
	y += 36
	draw_line(Vector2(x, y - 8), Vector2(x + w, y - 8), C_INK_L, 1.0)
	var items: Array = _info.get("basicos", ["leo", "objetivo", "edificio", "malla", "interruptor"]) + _info.get("simbologia", [])
	for it: String in items:
		_legend_icon(it, Vector2(x, y))
		draw_string(font, Vector2(x + 10, y + 1), LEGEND[it], HORIZONTAL_ALIGNMENT_LEFT, w - 10, 12, C_INK)
		y += 9
	y += 8
	draw_string(font, Vector2(x, y), "PENDIENTE:", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PEN)
	draw_multiline_string(font, Vector2(x, y + 11), Quest.current_text(), HORIZONTAL_ALIGNMENT_LEFT, w, 12, 4, C_BLUE_INK)
	# Cuadro de datos del plano
	var tb := Rect2(x - 2, r.end.y - 32, w + 4, 24)
	draw_rect(tb, C_INK_L, false, 1.0)
	draw_string(font, tb.position + Vector2(3, 10), "S.E. ATEMAJAC", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	draw_string(font, tb.position + Vector2(3, 21), "Energía %d/%d" % [PowerGrid.level(), PowerGrid.TOTAL],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK_L)


func _legend_icon(it: String, p: Vector2) -> void:
	match it:
		"leo":
			draw_rect(Rect2(p + Vector2(0, -5), Vector2(6, 6)), C_OUT)
			draw_rect(Rect2(p + Vector2(1, -4), Vector2(4, 4)), GameState.C_YELLOW)
		"objetivo":
			draw_arc(p + Vector2(3, -2), 3.5, 0, TAU, 12, C_PEN, 1.0)
		"edificio":
			draw_rect(Rect2(p + Vector2(0, -5), Vector2(7, 6)), Color8(184, 172, 144))
			draw_rect(Rect2(p + Vector2(0, -5), Vector2(7, 6)), C_INK, false, 1.0)
		"malla":
			for k in 4:
				draw_rect(Rect2(p + Vector2(k * 2, -3 + (k % 2)), Vector2(1, 1)), C_INK)
		"interruptor":
			draw_rect(Rect2(p + Vector2(1, -5), Vector2(5, 5)), C_BLUE_INK, false, 1.0)
			draw_line(p + Vector2(1, 0), p + Vector2(6, -5), C_BLUE_INK, 1.0)
		"barra":
			draw_line(p + Vector2(0, -2), p + Vector2(7, -2), C_BLUE_INK, 2.0)
		"cable":
			_dashed(PackedVector2Array([p + Vector2(0, -2), p + Vector2(8, -2)]), C_BLUE_INK, 2.0, 2.0)
		"evacuacion":
			_dashed(PackedVector2Array([p + Vector2(0, -2), p + Vector2(8, -2)]), Color8(46, 128, 70), 3.0, 1.0)
		"cuadrilla":
			draw_rect(Rect2(p + Vector2(1, -4), Vector2(4, 4)), C_OUT)
			draw_rect(Rect2(p + Vector2(2, -3), Vector2(2, 2)), GameState.C_BLUE)
		"luz":
			draw_rect(Rect2(p + Vector2(0, -5), Vector2(7, 6)), Color(1.0, 0.85, 0.25, 0.4))
			draw_line(p + Vector2(0, 0), p + Vector2(6, -5), Color(0.85, 0.62, 0.1, 0.8), 1.0)
		"puerta":
			draw_rect(Rect2(p + Vector2(1, -4), Vector2(4, 4)), Color8(46, 128, 70), false, 1.0)
		"cerrada":
			draw_rect(Rect2(p + Vector2(0, -4), Vector2(6, 4)), C_PEN)
		"camara":
			_cam_icon(p + Vector2(3, -2))
		"peligro":
			draw_string(get_theme_default_font(), p + Vector2(1, 1), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PEN)


## Manos de Leo (guantes amarillos) sujetando las esquinas inferiores del papel.
func _draw_hands(r: Rect2) -> void:
	for side in [-1, 1]:
		var corner := Vector2(r.position.x if side < 0 else r.end.x, r.end.y)
		var g := (corner + Vector2(-9 if side < 0 else -17, -12)).round()  # esquina sup. izq. del guante
		# Antebrazo (camisa de manga larga) hasta el borde inferior de la pantalla
		var sleeve := PackedVector2Array([g + Vector2(3, 14), g + Vector2(23, 14),
			g + Vector2(25 + side * 10, 260 - g.y), g + Vector2(1 + side * 10, 260 - g.y)])
		draw_colored_polygon(sleeve, C_SLEEVE)
		draw_polyline(PackedVector2Array([sleeve[0], sleeve[3]]), C_OUT, 1.0)
		draw_polyline(PackedVector2Array([sleeve[1], sleeve[2]]), C_OUT, 1.0)
		draw_rect(Rect2(g + Vector2(3, 16), Vector2(20, 3)), Color8(140, 124, 85))  # puño
		# Guante: palma bajo el papel, cuatro dedos sobre el borde y el pulgar encima
		draw_rect(Rect2(g + Vector2(0, 2), Vector2(26, 15)), C_OUT)
		draw_rect(Rect2(g + Vector2(1, 3), Vector2(24, 13)), C_GLOVE)
		draw_rect(Rect2(g + Vector2(1, 12), Vector2(24, 4)), C_GLOVE_D)
		for k in 3:
			var fx := g.x + 6 + k * 6
			draw_line(Vector2(fx, g.y + 3), Vector2(fx, g.y + 8), C_GLOVE_D, 1.0)
		var thumb := g + Vector2(6 if side < 0 else 9, -3)
		draw_rect(Rect2(thumb, Vector2(11, 7)), C_OUT)
		draw_rect(Rect2(thumb + Vector2(1, 1), Vector2(9, 5)), C_GLOVE)
		draw_rect(Rect2(thumb + Vector2(1, 4), Vector2(9, 2)), C_GLOVE_D)
