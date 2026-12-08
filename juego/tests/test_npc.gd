extends Node
## Escenario de los zombis de la Zona 2 para revisar su IA y sacar capturas.
## Leo se acerca desde el este, lo detectan, huye corriendo y lo pierden.
## Uso:  godot --headless res://tests/test_npc.tscn
##       godot res://tests/test_npc.tscn -- --shots=/ruta --v=1   (capturas con capa de depuración)

var fails := 0
var shots := ""
var version := "1"
var lv: Node
var leo: Player
var _cam: Camera2D
var _overlay: Control
var _trails: Array = []  # una PackedVector2Array por zombi
var _trail_t := 0.0
var _n := 0
## Si no está vacío, la cámara encuadra sólo a estos zombis (y a Leo).
var _focus: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
		elif a.begins_with("--v="):
			version = a.trim_prefix("--v=")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_detach.call_deferred()


func _detach() -> void:
	var root := get_tree().root
	root.remove_child(self)
	root.add_child(self)
	_run()


func check(cond: bool, msg: String) -> void:
	print("  · " + msg)
	if not cond:
		fails += 1
		printerr("FALLA: " + msg)


func wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func shot(label: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	_n += 1
	get_viewport().get_texture().get_image().save_png("%s/npc_v%s_%d_%s.png" % [shots, version, _n, label])


func _nearest_worker() -> Node2D:
	var best: Node2D = null
	for w: Node2D in lv.workers:
		if best == null or w.global_position.distance_to(leo.global_position) < best.global_position.distance_to(leo.global_position):
			best = w
	return best


func nearest() -> float:
	var best := INF
	for w: Node2D in lv.workers:
		best = minf(best, w.global_position.distance_to(leo.global_position))
	return best


func release_all() -> void:
	for a: String in ["move_left", "move_right", "move_up", "move_down", "run"]:
		Input.action_release(a)


## Lleva a Leo con teclas reales hasta `to`. Se detiene antes si `until` se cumple.
func go_to(to: Vector2, running: bool, until := Callable(), timeout := 8.0) -> void:
	var t := 0.0
	while t < timeout and lv.state == "huida":
		var d := to - leo.global_position
		if d.length() < 4.0 or (until.is_valid() and until.call()):
			break
		release_all()
		if running:
			Input.action_press("run")
		if absf(d.x) > 3.0:
			Input.action_press("move_right" if d.x > 0 else "move_left")
		if absf(d.y) > 3.0:
			Input.action_press("move_down" if d.y > 0 else "move_up")
		await wait(0.05)
		t += 0.05
	release_all()


func _process(delta: float) -> void:
	if lv == null or not is_instance_valid(lv) or _cam == null:
		return
	# Cámara de revisión: encuadra a Leo y al grupo de zombis
	var box := Rect2(leo.global_position, Vector2.ZERO)
	for w: Node2D in (_focus if not _focus.is_empty() else lv.workers):
		box = box.expand(w.global_position)
	box = box.grow(40 if _focus.is_empty() else 70)
	var z := clampf(minf(426.0 / box.size.x, 240.0 / box.size.y), 0.5, 1.0)
	_cam.zoom = _cam.zoom.lerp(Vector2(z, z), minf(1.0, delta * 2.0))
	_cam.global_position = _cam.global_position.lerp(box.get_center(), minf(1.0, delta * 3.0))
	_trail_t -= delta
	if _trail_t <= 0.0:
		_trail_t = 0.12
		for i in lv.workers.size():
			_trails[i].append(lv.workers[i].global_position)
			if _trails[i].size() > 40:
				_trails[i].remove_at(0)
	_overlay.queue_redraw()


## Capa de depuración: radios, estado y rastro de cada zombi (no forma parte del juego).
func _draw_overlay() -> void:
	var font: Font = load("res://assets/fonts/pixel.fnt")
	var ct := get_viewport().get_canvas_transform()
	var names: Array = lv.workers[0].Estado.keys()
	for r: Rect2 in lv.get("INTERIORES") if lv.get("INTERIORES") != null else []:
		var rr := Rect2(ct * r.position, r.size * ct.get_scale().x)
		_overlay.draw_rect(rr, Color(0.6, 0.4, 1.0, 0.12))
		_overlay.draw_rect(rr, Color(0.7, 0.5, 1.0, 0.7), false, 1.0)
		_overlay.draw_string(font, Vector2(maxf(rr.position.x, 0.0) + 4, maxf(rr.position.y, 18.0) + 10), "INTERIOR: ven menos", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.8, 0.65, 1.0))
	for i in lv.workers.size():
		var w: Companero = lv.workers[i]
		var p: Vector2 = ct * w.global_position
		var est: String = names[w.estado]
		var hot := est == "PERSEGUIR" or est == "ALERTA"
		var col := Color(1.0, 0.35, 0.3) if hot else Color(0.45, 0.85, 1.0)
		if est == "BUSCAR" or est == "INVESTIGAR":
			col = Color(1.0, 0.75, 0.25)
		var sc := ct.get_scale().x
		var vr: float = w.VIEW_RADIUS * (w.interior_k(leo.global_position) if w.has_method("interior_k") else 1.0)
		var sv: float = w.SIDE_VIEW * (w.interior_k(leo.global_position) if w.has_method("interior_k") else 1.0)
		if w == _nearest_worker():
			if w.get("look_dir") != null and w.estado == Companero.Estado.DEAMBULAR:
				var ang: float = w.look_dir.angle()
				var half := acos(w.VIEW_CONE)
				_overlay.draw_arc(p, vr * sc, ang - half, ang + half, 32, Color(col, 0.6), 1.0)
				_overlay.draw_line(p, p + Vector2.from_angle(ang - half) * vr * sc, Color(col, 0.6), 1.0)
				_overlay.draw_line(p, p + Vector2.from_angle(ang + half) * vr * sc, Color(col, 0.6), 1.0)
				_overlay.draw_arc(p, sv * sc, 0, TAU, 40, Color(col, 0.35), 1.0)
			else:
				_overlay.draw_arc(p, vr * sc, 0, TAU, 64, Color(col, 0.45), 1.0)
		_overlay.draw_arc(p, w.NEAR_RADIUS * sc, 0, TAU, 24, Color(col, 0.6), 1.0)
		var lp0: Vector2 = ct * leo.global_position
		if w.global_position.distance_to(leo.global_position) < w.VIEW_RADIUS:
			if w.sees:
				_overlay.draw_line(p, lp0, Color(0.4, 1.0, 0.5, 0.9), 1.0)
			elif w.global_position.distance_to(leo.global_position) > vr and w._line_clear(leo.global_position):
				_overlay.draw_dashed_line(p, lp0, Color(0.8, 0.65, 1.0, 0.8), 1.0, 3.0)
			else:
				_overlay.draw_dashed_line(p, lp0, Color(1.0, 0.3, 0.3, 0.7), 1.0, 3.0)
		if w.estado == Companero.Estado.BUSCAR or est == "INVESTIGAR":
			var ls: Vector2 = ct * w.last_seen
			_overlay.draw_line(ls + Vector2(-3, -3), ls + Vector2(3, 3), Color(1, 0.8, 0.2), 1.0)
			_overlay.draw_line(ls + Vector2(-3, 3), ls + Vector2(3, -3), Color(1, 0.8, 0.2), 1.0)
		var pts := PackedVector2Array()
		for q: Vector2 in _trails[i]:
			pts.append(ct * q)
		if pts.size() > 1:
			_overlay.draw_polyline(pts, Color(col, 0.8), 1.0)
		var tw := font.get_string_size(est, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		_overlay.draw_rect(Rect2(p + Vector2(-tw / 2.0 - 2, -40), Vector2(tw + 4, 10)), Color(0, 0, 0, 0.6))
		_overlay.draw_string(font, p + Vector2(-tw / 2.0, -32), est, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	var lp: Vector2 = ct * leo.global_position
	_overlay.draw_string(font, lp + Vector2(-6, 12), "LEO", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.85, 0.2))
	_overlay.draw_rect(Rect2(4, 4, 150, 12), Color(0, 0, 0, 0.6))
	_overlay.draw_string(font, Vector2(7, 13), "IA zombis · versión %s" % version, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


func _run() -> void:
	print("test_npc v" + version)
	GameState.reset()
	Inventory.reset()
	PowerGrid.reset()
	Quest.reset()
	get_tree().change_scene_to_file(GameState.CAP2)
	await wait(1.0)
	lv = get_tree().current_scene
	leo = get_tree().get_first_node_in_group("player") as Player
	# Salta las cinemáticas: los 5 ya se levantaron junto al transformador
	lv._queue.clear()
	Narrator.clear()
	for i in lv.workers.size():
		var w: Companero = lv.workers[i]
		w.global_position = lv.FALL_POS[i]
		w._rng.seed = 40 + i  # recorrido reproducible
		w.rise()
		lv.zombie_start.append(w.global_position)
		_trails.append(PackedVector2Array())
	leo.global_position = Vector2(496, 620)
	lv._begin_huida()
	for w: Companero in lv.workers:  # el escenario empieza con la cuadrilla tranquila
		w.reset_ai(w.global_position)
	GameState.modal = 0
	_cam = Camera2D.new()
	_cam.global_position = Vector2(496, 500)
	lv.add_child(_cam)
	_cam.make_current()
	if shots != "":
		var hud := get_tree().get_first_node_in_group("hud") as CanvasLayer
		if hud:
			hud.visible = false
		var layer := CanvasLayer.new()
		layer.layer = 50
		_overlay = Control.new()
		_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.draw.connect(_draw_overlay)
		layer.add_child(_overlay)
		add_child(layer)
	else:
		_overlay = Control.new()
		add_child(_overlay)

	# 1. Lejos: deambulan cerca de donde se levantaron
	await wait(3.0)
	check(nearest() > Companero.VIEW_RADIUS, "Leo empieza fuera de la vista")
	var moved := 0
	for i in lv.workers.size():
		if lv.workers[i].global_position.distance_to(lv.zombie_start[i]) > 3.0:
			moved += 1
	check(moved >= 3, "lejos de Leo deambulan (%d de 5 se movieron)" % moved)
	check(_chasing() == 0, "sin verlo no lo persiguen")
	await shot("deambulan")

	# 2. Detrás del transformador T-2: cerca, pero el transformador tapa a los que están detrás
	var leo_back := leo.global_position
	leo.global_position = Vector2(480, 280)
	await wait(0.3)
	var blocked := 0
	var blocked_chasing := 0
	for w: Companero in lv.workers:
		var d := w.global_position.distance_to(leo.global_position)
		if d < w.VIEW_RADIUS and d > w.NEAR_RADIUS and not w._line_clear(leo.global_position):
			blocked += 1
			if w.estado == Companero.Estado.PERSEGUIR or w.estado == Companero.Estado.ALERTA:
				blocked_chasing += 1
	check(blocked > 0, "hay zombis en rango con el transformador en medio (%d)" % blocked)
	check(blocked_chasing == 0, "a los que el transformador tapa no lo ven")
	await shot("pared_tapa")
	leo.global_position = leo_back
	await wait(0.1)
	await wait_calm()

	# 3. Leo sube caminando por el camino del portón: en campo abierto lo ven de lejos
	await go_to(Vector2(496, 420), false, func() -> bool: return _chasing() > 0, 15.0)
	var t := 0.0
	while _chasing() == 0 and t < 3.0:  # de espaldas no lo ven: esperar a que volteen
		await wait(0.1)
		t += 0.1
	check(_chasing() > 0, "en campo abierto lo ven (a %d px)" % nearest())
	await shot("lo_ven")

	# 4. Huye corriendo y se esconde detrás de la oficina: lo buscan donde lo vieron y lo pierden
	_shot_later("persiguen", 0.9)
	await go_to(Vector2(496, 592), true)
	await go_to(Vector2(896, 592), true)
	await go_to(Vector2(896, 480), true)
	await shot("se_esconde")
	t = 0.0
	while _chasing() > 0 and t < 6.0 and lv.restarts == 0:
		await wait(0.1)
		t += 0.1
	check(_chasing() == 0, "sin verlo, lo pierden")
	check(lv.restarts == 0, "no lo alcanzaron")
	await shot("lo_pierden")

	# 5. Adentro del patio de interruptores ven menos: a la misma distancia que afuera
	#    sí lo verían, adentro no; acercándose, de cerca sí lo ve.
	if lv.has_method("is_interior"):
		await wait_calm()
		for i in lv.workers.size():  # los demás, lejos (al este)
			lv.workers[i].global_position = Vector2(900, 200 + i * 20)
			lv.workers[i].reset_ai(lv.workers[i].global_position)
		var z: Companero = lv.workers[0]
		var far := 110.0
		_focus = [z]
		# Afuera, en el camino del portón: a 110 px de frente lo ve
		z.global_position = Vector2(496, 400)
		z.reset_ai(z.global_position)
		leo.global_position = z.global_position + Vector2(0, far)
		z._face(leo.global_position)
		check(z.can_see(leo.global_position), "afuera lo ve a %d px" % far)
		# Adentro: mismo zombi, misma distancia, sin pared en medio (la malla y los pórticos no tapan)
		z.global_position = Vector2(330, 566)
		z.reset_ai(z.global_position)
		z._rng.seed = 7
		leo.global_position = z.global_position + Vector2(-far, 0)
		z._face(leo.global_position)
		check(z._line_clear(leo.global_position), "adentro no hay nada sólido en medio")
		for tr in _trails:
			tr.clear()
		_cam.global_position = z.global_position
		check(not z.can_see(leo.global_position), "adentro no lo ve a %d px (alcance %d)" % [far, z.view_range(leo.global_position)])
		for k in 8:
			z._face(leo.global_position)
			await wait(0.05)
		check(z.estado == Companero.Estado.DEAMBULAR, "adentro sigue deambulando sin verlo")
		await shot("adentro_no_lo_ve")
		# Leo se acerca caminando: ya de cerca sí lo ve
		var seen_at := 0.0
		var t2 := 0.0
		while t2 < 4.0 and z.estado == Companero.Estado.DEAMBULAR:
			leo.global_position = leo.global_position.move_toward(z.global_position, Player.WALK * 0.05)
			z._face(leo.global_position)
			await wait(0.05)
			t2 += 0.05
		seen_at = z.global_position.distance_to(leo.global_position)
		check(z.estado != Companero.Estado.DEAMBULAR, "adentro, de cerca, lo ve (a %d px)" % seen_at)
		check(seen_at < far * 0.85, "adentro lo ve mucho más cerca que afuera")
		await wait(0.2)
		await shot("adentro_de_cerca")
	print("test_npc: " + ("OK" if fails == 0 else "%d FALLAS" % fails))
	get_tree().quit(1 if fails else 0)


## Espera a que todos vuelvan a deambular (máx. 12 s).
func wait_calm() -> void:
	var t := 0.0
	while t < 12.0:
		var busy := false
		for w: Companero in lv.workers:
			busy = busy or w.estado != Companero.Estado.DEAMBULAR
		if not busy:
			return
		await wait(0.2)
		t += 0.2


func _shot_later(label: String, t: float) -> void:
	await wait(t)
	await shot(label)


func _chasing() -> int:
	var n := 0
	for w: Companero in lv.workers:
		if w.estado == Companero.Estado.PERSEGUIR or w.estado == Companero.Estado.ALERTA:
			n += 1
	return n
