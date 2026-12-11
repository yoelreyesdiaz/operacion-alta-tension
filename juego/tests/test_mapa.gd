extends Node
## Mapa de papel: Leo lo saca, se despliega con el plano real de la zona y se vuelve a doblar.
## Uso:  godot --headless res://tests/test_mapa.tscn
##       godot res://tests/test_mapa.tscn -- --shots=/ruta   (guarda capturas)

const MAP := preload("res://scripts/ui/map_panel.gd")

var fails := 0
var shots := ""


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
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, label])


func press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await wait(0.03)
	var up := InputEventAction.new()
	up.action = action
	Input.parse_input_event(up)


func hud() -> Node:
	return get_tree().get_first_node_in_group("hud")


func open_and_fold(zone: String) -> void:
	var leo := get_tree().get_first_node_in_group("player") as Player
	await press("map")
	await wait(0.15)
	check(leo._sprite.animation == "map", zone + ": Leo saca el mapa")
	await shot(zone + "_1_saca")
	await wait(Player.MAP_TIME)
	var panel: Control = hud()._overlay
	check(panel is MAP, zone + ": se abre el mapa")
	check(get_tree().paused, zone + ": el juego se pausa")
	await wait(0.12)
	await shot(zone + "_2_doblado")
	await wait(0.13)
	await shot(zone + "_3_desplegando")
	await wait(0.6)
	check(panel._open >= 1.0, zone + ": el mapa termina de abrirse")
	check(panel._has_plan, zone + ": plano dibujado desde el nivel real")
	await shot(zone + "_4_abierto")
	await press("map")
	await wait(0.6)
	check(hud()._overlay == null and not get_tree().paused, zone + ": se dobla y se cierra")


func _run() -> void:
	print("test_mapa")
	GameState.reset()
	Inventory.reset()
	PowerGrid.reset()
	Quest.reset()
	GameState.flags["sin_guias"] = true  # sin la tarjeta de instrucciones
	GameState.flags["intro"] = true  # sin el diálogo de radio de llegada
	get_tree().change_scene_to_file(GameState.ZONA_01)
	await wait(3.0)
	while GameState.is_busy() or Radio.active:
		await wait(0.2)
	await open_and_fold("zona1")
	get_tree().change_scene_to_file(GameState.CAP2)
	await wait(4.0)
	while GameState.is_busy():
		await wait(0.2)
	await open_and_fold("zona2")
	# Edificio (Sofía): ya con el arranque hecho, la carnada del taller encendida
	GameState.flags["arranque_completo"] = true
	get_tree().change_scene_to_file(GameState.EDIFICIO)
	await wait(1.5)
	var t := 0.0
	while (GameState.is_busy() or Radio.active) and t < 10.0:
		await press("interact")
		await wait(0.1)
		t += 0.1
	var lv := get_tree().current_scene
	lv.zonas.set_on("taller", true)
	lv._apply_power()
	await wait(1.0)
	var info: Dictionary = lv.map_info()
	check(info["etiquetas"].size() == 11, "edificio: los 11 cuartos con nombre")
	check(info["camaras"].size() == 6, "edificio: las 6 cámaras")
	check((info["luz"] as Array).size() >= 4, "edificio: cuartos con luz (%d)" % (info["luz"] as Array).size())
	check(info["objetivo"] == lv.CONTROL_DOOR, "edificio: objetivo, la sala de control")
	await open_and_fold("edificio")
	print("test_mapa: " + ("OK" if fails == 0 else "%d FALLAS" % fails))
	get_tree().quit(1 if fails else 0)
