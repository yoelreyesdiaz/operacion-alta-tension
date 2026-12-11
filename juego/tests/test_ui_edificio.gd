extends Node
## Interfaz del edificio: tarjeta de objetivo con pista, chaleco de herramientas, guía del cuarto
## de seguridad, tablero de zonas en pantalla, consola de cámaras y alertas de los monitores.
## Uso:  godot --headless res://tests/test_ui_edificio.tscn
##       godot res://tests/test_ui_edificio.tscn -- --shots=/ruta   (capturas)

var fails := 0
var shots := ""
var _n := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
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
	get_viewport().get_texture().get_image().save_png("%s/ui_%d_%s.png" % [shots, _n, label])


func press(action: String) -> void:
	for down: bool in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame


func hud() -> Node:
	return get_tree().get_first_node_in_group("hud")


func _run() -> void:
	print("test_ui_edificio")
	GameState.reset()
	Inventory.reset()
	PowerGrid.reset()
	Quest.reset()
	for tool: String in ["multimetro", "destornillador"]:
		Inventory.add(tool)
	Inventory.add("fusible", 2)
	get_tree().change_scene_to_file(GameState.EDIFICIO)
	await wait(1.5)
	var lv := get_tree().current_scene
	var leo := get_tree().get_first_node_in_group("player") as Player
	var t := 0.0
	while Radio.active and t < 8.0:
		await press("interact")
		await wait(0.05)
		t += 0.05
	Narrator.clear()

	# 1. Pasillo: tarjeta de objetivo con pista y el chaleco con dos herramientas
	check(Quest.current_hint() != "", "el objetivo trae pista (%s)" % Quest.current_hint())
	await wait(0.3)
	await shot("objetivo_y_chaleco")

	# 2. Cuarto de seguridad listo (sin cinemática): guía de instrucciones
	for id: String in ["puerta", "tablero_puerta", "energia_puerta", "abrir_puerta", "seguridad"]:
		Quest.complete(id)
	lv.fog.visible = false
	lv._door.collision_layer = 0
	for i in lv.zombies.size():
		lv.zombies[i].global_position = lv.ACCESO_SPOTS[i]
		lv.zombies[i].visible = true
	lv._build_security_points()
	lv._set_state("arranque")
	leo.global_position = lv.TABLERO_FOOT + Vector2(-40, 30)
	leo.camera.reset_smoothing()
	await wait(0.3)
	lv.show_guide()
	await wait(0.6)
	check(hud()._overlay is GuiaPanel, "se abre la guía del cuarto de seguridad")
	await shot("guia")
	await press("interact")
	await wait(0.3)
	check(hud()._overlay == null and not get_tree().paused, "E cierra la guía")

	# 3. Frente al tablero: lista de zonas con su tipo, carga, arranque y la tarjeta de ayuda
	lv.zonas.set_on("pasillo_norte", true)
	lv.zonas.set_on("sala_control", true)
	lv._after_power_change("ok")
	leo.global_position = lv.switch_spot("servicios")
	leo.facing = "up"
	await wait(0.6)
	var zh: ZonasHud = null
	for c in lv.get_children():
		if c is CanvasLayer and c.get_child_count() > 0 and c.get_child(0) is ZonasHud:
			zh = c.get_child(0)
	check(zh != null and zh.visible, "panel del tablero de zonas en pantalla")
	check(zh != null and zh.near_board(), "junto al tablero se ve la ayuda de cada tipo")
	await shot("tablero_zonas")

	# 4. Carnada del taller: los compañeros van para allá y la consola dice dónde están
	lv.zonas.set_on("servicios", true)
	lv.zonas.set_on("taller", true)
	lv._after_power_change("ok")
	await wait(4.0)
	lv._use_console()
	await wait(1.2)
	check(lv.consola != null, "se abre la consola de cámaras")
	if lv.consola:
		var total := 0
		for n: int in lv.consola.counts:
			total += n
		check(total > 0, "la consola cuenta compañeros en las cámaras (%d)" % total)
		check(lv.consola.lit[2] and not lv.consola.lit[1], "LUZ sólo en la carnada (taller), no en el vestíbulo")
	await shot("consola_camaras")
	if lv.consola:
		lv.consola.close()
	await wait(0.5)

	# 5. Monitores de pared con alerta
	leo.performing = false
	leo.global_position = Vector2(474, 280)
	leo.camera.reset_smoothing()
	await wait(0.8)
	var alerted := 0
	for m: CamaraMonitor in lv.monitors:
		if m.alert > 0:
			alerted += 1
	check(alerted > 0, "los monitores de pared marcan dónde hay compañeros (%d)" % alerted)
	await shot("monitores")
	print("test_ui_edificio: " + ("OK" if fails == 0 else "%d FALLAS" % fails))
	get_tree().quit(1 if fails else 0)
