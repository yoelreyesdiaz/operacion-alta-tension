extends Control
## Plano de papel de la zona actual. Se dibuja a partir del nivel real (tiles y objetos),
## así que siempre coincide con lo que el jugador recorre. Al abrir, Leo lo despliega
## en sus manos: sube doblado, se abre en tres paneles y luego a lo alto.

const PAPER := Rect2(17, 4, 392, 212)
const PLAN_BOX := Rect2(25, 22, 250, 188)  # área del dibujo dentro del papel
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
	_plan_pos = (PLAN_BOX.position + (PLAN_BOX.size - Vector2(img.get_size())) / 2.0).floor()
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
		"nave_grande", "nave_larga", "oficina", "caseta_blanca":
			_box(img, _rect_px(r), Color8(176, 164, 136), C_INK, true)
		"trafo", "tsa_off", "tsa_on", "gabinete", "escritorio", "camioneta":
			_box(img, _rect_px(r.grow_individual(0, -r.size.y * 0.35, 0, 0)), Color8(150, 138, 112), C_INK)
		"tanque":
			var rr := _rect_px(r.grow_individual(0, -r.size.y * 0.3, 0, 0))
			var c := Vector2(rr.get_center())
			var rad: float = mini(rr.size.x, rr.size.y) / 2.0
			for y in range(rr.position.y, rr.end.y):
				for x in range(rr.position.x, rr.end.x):
					var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
					if d <= rad and Rect2i(Vector2i.ZERO, img.get_size()).has_point(Vector2i(x, y)):
						img.set_pixel(x, y, C_INK if d > rad - 1.0 else Color8(176, 164, 136))
		"interruptor_potencia":
			for k in range(-2, 3):
				_dot(img, f + Vector2i(k, -1), C_BLUE_INK)
				_dot(img, f + Vector2i(0, k - 1), C_BLUE_INK)
		"poste_on", "poste_off":
			_dot(img, f, C_INK)
			_dot(img, f + Vector2i(1, 0), C_INK)
		"porton_cerrado", "porton_abierto":
			var g := _rect_px(Rect2(r.position.x, foot.y - 6, r.size.x, 6))
			_box(img, g, Color8(176, 74, 50), Color8(120, 44, 30))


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
	# Marco del plano y encabezado
	draw_rect(Rect2(r.position + Vector2(5, 5), r.size - Vector2(10, 10)), C_INK_L, false, 1.0)
	var titulo: String = _info.get("titulo", "PLANO DE EMERGENCIA")
	draw_string(font, r.position + Vector2(10, 16), titulo, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	if not _has_plan:
		draw_string(font, r.position + Vector2(10, 40), "Sin plano de esta área.", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK_L)
	else:
		var pp := _plan_pos + off
		draw_rect(Rect2(pp, _plan_tex.get_size()).grow(1), C_INK, false, 1.0)
		draw_texture(_plan_tex, pp)
		for e: Array in _info.get("etiquetas", []):
			var p: Vector2 = pp + (e[0] as Vector2) * _scale
			var txt: String = e[1]
			var col := C_PEN if e.size() > 2 and e[2] == "peligro" else C_INK
			var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			var lx := clampf(p.x - tw / 2.0, pp.x + 2, pp.x + _plan_tex.get_width() - tw - 2)
			var ly := clampf(p.y + 4, pp.y + 9, pp.y + _plan_tex.get_height() - 2)
			draw_string(font, Vector2(lx, ly).round(), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		_draw_marks(pp)
	_draw_side(r, font)
	# Dobleces del papel encima de todo (el plano estuvo doblado en 3 x 2)
	for i in [1, 2]:
		var x := roundf(r.position.x + r.size.x * i / 3.0)
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.10), 1.0)
		draw_line(Vector2(x + 1, r.position.y), Vector2(x + 1, r.end.y), Color(1, 1, 1, 0.10), 1.0)
	var y := roundf(r.position.y + r.size.y / 2.0)
	draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0, 0, 0, 0.10), 1.0)
	draw_line(Vector2(r.position.x, y + 1), Vector2(r.end.x, y + 1), Color(1, 1, 1, 0.10), 1.0)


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
	var x := r.position.x + 266
	var y := r.position.y + 22
	# Rosa de los vientos
	var n := Vector2(x + 106, y + 14)
	draw_colored_polygon(PackedVector2Array([n + Vector2(0, -10), n + Vector2(4, 4), n + Vector2(0, 1)]), C_INK)
	draw_polyline(PackedVector2Array([n + Vector2(0, -10), n + Vector2(-4, 4), n + Vector2(0, 1)]), C_INK, 1.0)
	draw_string(font, n + Vector2(-3, -12), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	draw_string(font, Vector2(x, y + 4), "SIMBOLOGÍA", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	y += 14
	# Leo
	draw_rect(Rect2(x, y - 5, 6, 6), C_OUT)
	draw_rect(Rect2(x + 1, y - 4, 4, 4), GameState.C_YELLOW)
	draw_string(font, Vector2(x + 10, y + 1), "Leo (tú)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	y += 12
	draw_arc(Vector2(x + 3, y - 2), 4.0, 0, TAU, 12, C_PEN, 1.0)
	draw_string(font, Vector2(x + 10, y + 1), "Objetivo", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	y += 12
	draw_rect(Rect2(x, y - 5, 7, 6), Color8(176, 164, 136))
	draw_rect(Rect2(x, y - 5, 7, 6), C_INK, false, 1.0)
	draw_string(font, Vector2(x + 10, y + 1), "Edificio", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	y += 12
	for k in 4:
		draw_rect(Rect2(x + k * 2, y - 3 + (k % 2), 1, 1), C_INK)
	draw_string(font, Vector2(x + 10, y + 1), "Malla ciclónica", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	y += 12
	draw_rect(Rect2(x, y - 5, 7, 6), Color8(170, 160, 138))
	draw_string(font, Vector2(x + 10, y + 1), "Camino", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	y += 12
	draw_line(Vector2(x, y - 2), Vector2(x + 6, y - 2), C_BLUE_INK, 1.0)
	draw_line(Vector2(x + 3, y - 5), Vector2(x + 3, y + 1), C_BLUE_INK, 1.0)
	draw_string(font, Vector2(x + 10, y + 1), "Interruptor", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	# Objetivo actual, escrito a mano
	y += 20
	draw_string(font, Vector2(x, y), "PENDIENTE:", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_PEN)
	draw_multiline_string(font, Vector2(x, y + 12), Quest.current_text(), HORIZONTAL_ALIGNMENT_LEFT,
		116, 12, 4, C_BLUE_INK)
	# Cuadro de datos del plano
	var tb := Rect2(x - 2, r.end.y - 44, 120, 36)
	draw_rect(tb, C_INK_L, false, 1.0)
	draw_line(Vector2(tb.position.x, tb.position.y + 12), Vector2(tb.end.x, tb.position.y + 12), C_INK_L, 1.0)
	draw_string(font, tb.position + Vector2(3, 10), "CFE · S.E. ATEMAJAC", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK)
	draw_string(font, tb.position + Vector2(3, 22), "Energía: %d/%d" % [PowerGrid.level(), PowerGrid.TOTAL],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK_L)
	draw_string(font, tb.position + Vector2(3, 33), "[M] Doblar mapa", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_INK_L)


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
