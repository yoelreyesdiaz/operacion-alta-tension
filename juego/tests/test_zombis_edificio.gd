extends Node
## Zombis dentro del edificio: misma vista que en el patio (muros, puertas y cono), pero con el
## alcance de interior (Companero.INTERIOR_K). Escenario con un solo compañero en el taller.
## Uso:  godot --headless res://tests/test_zombis_edificio.tscn
##       godot res://tests/test_zombis_edificio.tscn -- --shots=/ruta --v=5   (capturas)

var fails := 0
var shots := ""
var version := "5"
var lv: Node
var leo: Player
var z: Companero
var _cam: Camera2D
var _overlay: Control
var _trail := PackedVector2Array()
var _trail_t := 0.0
var _n := 0
var _followed := false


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


func press(action: String) -> void:
	for down: bool in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame


func release_all() -> void:
	for a: String in ["move_left", "move_right", "move_up", "move_down", "run"]:
		Input.action_release(a)


## Lleva a Leo con teclas reales hasta `to`. Se detiene antes si `until` se cumple.
func go_to(to: Vector2, running: bool, until := Callable(), timeout := 6.0) -> void:
	var t := 0.0
	while t < timeout:
		var d := to - leo.global_position
		if d.length() < 3.0 or (until.is_valid() and until.call()):
			break
		release_all()
		if running:
			Input.action_press("run")
		if absf(d.x) > 2.0:
			Input.action_press("move_right" if d.x > 0 else "move_left")
		if absf(d.y) > 2.0:
			Input.action_press("move_down" if d.y > 0 else "move_up")
		await wait(0.03)
		t += 0.03
	release_all()


func room(p: Vector2) -> String:
	return lv.mapa.room_at(p)


func chasing() -> bool:
	return z.estado == Companero.Estado.PERSEGUIR or z.estado == Companero.Estado.ALERTA


func _process(delta: float) -> void:
	if lv == null or not is_instance_valid(lv) or _cam == null:
		return
	var box := Rect2(leo.global_position, Vector2.ZERO).expand(z.global_position).grow(70)
	var k := clampf(minf(426.0 / box.size.x, 240.0 / box.size.y), 0.6, 1.0)
	_cam.zoom = _cam.zoom.lerp(Vector2(k, k), minf(1.0, delta * 3.0))
	_cam.global_position = _cam.global_position.lerp(box.get_center(), minf(1.0, delta * 4.0))
	_trail_t -= delta
	if _trail_t <= 0.0:
		_trail_t = 0.1
		_trail.append(z.global_position)
		if _trail.size() > 50:
			_trail.remove_at(0)
	_overlay.queue_redraw()


## Capa de depuración (no forma parte del juego): alcance, cono, línea de vista y estado.
func _draw_overlay() -> void:
	var font: Font = load("res://assets/fonts/pixel.fnt")
	var ct := get_viewport().get_canvas_transform()
	var sc := ct.get_scale().x
	var est: String = Companero.Estado.keys()[z.estado]
	var col := Color(0.45, 0.85, 1.0)
	if chasing():
		col = Color(1.0, 0.35, 0.3)
	elif est == "BUSCAR" or est == "INVESTIGAR":
		col = Color(1.0, 0.75, 0.25)
	var p: Vector2 = ct * z.global_position
	var lp: Vector2 = ct * leo.global_position
	var k := z.interior_k(leo.global_position)
	var vr := Companero.VIEW_RADIUS * z._view_k * k
	if chasing():
		_overlay.draw_arc(p, vr * Companero.TRACK_K * sc, 0, TAU, 64, Color(col, 0.5), 1.0)
	elif est == "DEAMBULAR":
		var ang := z.look_dir.angle()
		var half := acos(Companero.VIEW_CONE)
		_overlay.draw_arc(p, vr * sc, ang - half, ang + half, 32, Color(col, 0.7), 1.0)
		_overlay.draw_line(p, p + Vector2.from_angle(ang - half) * vr * sc, Color(col, 0.7), 1.0)
		_overlay.draw_line(p, p + Vector2.from_angle(ang + half) * vr * sc, Color(col, 0.7), 1.0)
		_overlay.draw_arc(p, Companero.SIDE_VIEW * k * sc, 0, TAU, 40, Color(col, 0.35), 1.0)
	else:
		_overlay.draw_arc(p, vr * sc, 0, TAU, 64, Color(col, 0.5), 1.0)
	_overlay.draw_arc(p, Companero.NEAR_RADIUS * sc, 0, TAU, 24, Color(col, 0.6), 1.0)
	# Afuera vería hasta aquí (para comparar)
	_overlay.draw_arc(p, Companero.VIEW_RADIUS * z._view_k * sc, 0, TAU, 72, Color(1, 1, 1, 0.18), 1.0)
	if z.global_position.distance_to(leo.global_position) < 200.0:
		if z.sees:
			_overlay.draw_line(p, lp, Color(0.4, 1.0, 0.5, 0.9), 1.0)
		elif z._line_clear(leo.global_position):
			_overlay.draw_dashed_line(p, lp, Color(0.8, 0.65, 1.0, 0.8), 1.0, 3.0)
		else:
			_overlay.draw_dashed_line(p, lp, Color(1.0, 0.3, 0.3, 0.7), 1.0, 3.0)
	if est == "BUSCAR" or est == "INVESTIGAR":
		var ls: Vector2 = ct * z.last_seen
		_overlay.draw_line(ls + Vector2(-3, -3), ls + Vector2(3, 3), Color(1, 0.8, 0.2), 1.0)
		_overlay.draw_line(ls + Vector2(-3, 3), ls + Vector2(3, -3), Color(1, 0.8, 0.2), 1.0)
	var pts := PackedVector2Array()
	for q: Vector2 in _trail:
		pts.append(ct * q)
	if pts.size() > 1:
		_overlay.draw_polyline(pts, Color(col, 0.8), 1.0)
	var tw := font.get_string_size(est, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	_overlay.draw_rect(Rect2(p + Vector2(-tw / 2.0 - 2, -40), Vector2(tw + 4, 10)), Color(0, 0, 0, 0.6))
	_overlay.draw_string(font, p + Vector2(-tw / 2.0, -32), est, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	_overlay.draw_string(font, lp + Vector2(-6, 12), "LEO", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.85, 0.2))
	var title := "IA zombis · versión %s · EDIFICIO: %s" % [version, room(leo.global_position).to_upper()]
	_overlay.draw_rect(Rect2(4, 4, font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8, 12), Color(0, 0, 0, 0.6))
	_overlay.draw_string(font, Vector2(7, 13), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


func _run() -> void:
	print("test_zombis_edificio v" + version)
	GameState.reset()
	Inventory.reset()
	PowerGrid.reset()
	Quest.reset()
	GameState.flags["sin_guias"] = true  # sin la tarjeta de instrucciones
	GameState.flags["arranque_completo"] = true  # empieza con el edificio encendido
	get_tree().change_scene_to_file(GameState.EDIFICIO)
	await wait(1.0)
	lv = get_tree().current_scene
	leo = get_tree().get_first_node_in_group("player") as Player
	Narrator.clear()
	var tr := 0.0
	while Radio.active and tr < 10.0:
		await press("interact")
		await wait(0.03)
		tr += 0.05
	check(lv.state == "control", "edificio encendido (%s)" % lv.state)
	# Un solo compañero, en el taller; los demás quietos fuera de escena
	z = lv.zombies[0]
	for i in range(1, lv.zombies.size()):
		lv.zombies[i].visible = false
		lv.zombies[i].process_mode = Node.PROCESS_MODE_DISABLED
	lv.zonas.set_on("taller", true)  # carnada: ronda en el taller
	lv._apply_power()
	z.global_position = Vector2(192, 76)
	z.reset_ai(z.global_position)
	z.look_dir = Vector2.LEFT
	z.stop()
	lv._dirty = true
	leo.global_position = Vector2(84, 76)
	_cam = Camera2D.new()
	_cam.global_position = Vector2(140, 80)
	lv.add_child(_cam)
	_cam.make_current()
	var hud := get_tree().get_first_node_in_group("hud") as CanvasLayer
	if hud and shots != "":
		hud.visible = false
	_overlay = Control.new()
	if shots != "":
		var layer := CanvasLayer.new()
		layer.layer = 50
		_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.draw.connect(_draw_overlay)
		layer.add_child(_overlay)
		add_child(layer)
	else:
		add_child(_overlay)

	# 1. Adentro ven menos: a 108 px y sin nada en medio, afuera lo vería; aquí no
	var d := z.global_position.distance_to(leo.global_position)
	check(z.interior_k(leo.global_position) < 1.0, "en el edificio el alcance es de interior (×%.2f)" % z.interior_k(leo.global_position))
	check(z._line_clear(leo.global_position), "nada sólido entre los dos")
	check(d < Companero.VIEW_RADIUS * 0.9, "afuera lo vería (a %d px)" % d)
	check(not z.can_see(leo.global_position), "adentro no lo ve (alcance %d px)" % z.view_range(leo.global_position))
	await wait(0.5)
	check(not chasing(), "sigue en lo suyo (ronda la carnada del taller)")
	z.look_dir = (leo.global_position - z.global_position).normalized()
	await shot("edificio_no_lo_ve")

	# 2. El muro tapa: Leo en la bodega, junto al muro, más cerca que su alcance
	var keep := leo.global_position
	z.global_position = Vector2(214, 86)
	z.look_dir = Vector2.RIGHT
	leo.global_position = Vector2(262, 92)
	await wait(0.05)
	check(room(leo.global_position) == "bodega", "Leo en la bodega")
	check(not z._line_clear(leo.global_position) and not z.can_see(leo.global_position),
		"a %d px, el muro entre taller y bodega lo tapa" % z.global_position.distance_to(leo.global_position))
	z.look_dir = Vector2.RIGHT
	await shot("edificio_muro_tapa")
	leo.global_position = keep
	z.global_position = Vector2(192, 76)
	z.reset_ai(z.global_position)
	z.look_dir = Vector2.LEFT
	await wait(0.3)

	# 3. Leo se acerca caminando: de cerca sí lo ve, se alerta y lo persigue
	await go_to(z.global_position, false, func() -> bool: return z.sees, 4.0)
	var seen_at := z.global_position.distance_to(leo.global_position)
	check(z.sees, "de cerca lo ve (a %d px)" % seen_at)
	check(seen_at < 100.0, "adentro lo ve mucho más cerca que afuera")
	await wait(0.6)
	check(z.estado == Companero.Estado.PERSEGUIR, "lo persigue (%s)" % Companero.Estado.keys()[z.estado])
	await shot("edificio_lo_ve")

	# 4. Leo huye corriendo por la puerta al comedor y sigue al vestíbulo; el compañero lo sigue
	#    por las puertas, lo pierde de vista, lo busca y vuelve a lo suyo
	var seen_room := func() -> bool:
		_followed = _followed or room(z.global_position) == "comedor"
		return false
	await go_to(Vector2(128, 92), true, seen_room)
	await go_to(Vector2(128, 176), true, seen_room)
	await shot("edificio_lo_sigue")
	await go_to(Vector2(150, 192), true, seen_room)
	await go_to(Vector2(300, 192), true, seen_room)
	await go_to(Vector2(520, 196), true, seen_room)
	var t := 0.0
	var searched := false
	while t < 10.0 and lv.restarts == 0:
		_followed = _followed or room(z.global_position) == "comedor"
		if z.estado == Companero.Estado.BUSCAR and not searched:
			searched = true
			await wait(0.3)
			await shot("edificio_lo_busca")
		if searched and z.estado == Companero.Estado.DEAMBULAR:
			break
		await wait(0.1)
		t += 0.1
	check(_followed, "lo sigue por la puerta al comedor")
	check(searched, "al perderlo lo busca donde lo vio")
	check(z.estado == Companero.Estado.DEAMBULAR, "se rinde y vuelve a lo suyo")
	check(lv.restarts == 0, "no lo alcanzó")
	await wait(1.0)
	await shot("edificio_se_rinde")
	print("test_zombis_edificio: " + ("OK" if fails == 0 else "%d FALLAS" % fails))
	get_tree().quit(1 if fails else 0)
