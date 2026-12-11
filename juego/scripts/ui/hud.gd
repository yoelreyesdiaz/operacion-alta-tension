extends CanvasLayer
## HUD + gestor de paneles (UIManager): objetivo, energía, herramienta, salud,
## aviso de interacción y apertura de inventario / mapa / pausa.

const INVENTORY := preload("res://scripts/ui/inventory_panel.gd")
const MAP := preload("res://scripts/ui/map_panel.gd")
const PAUSE := preload("res://scripts/ui/pause_menu.gd")
const VEST := Color("5a2c0e")
const EMPTY := Color("b39a84")
const POCKET := Color("2b303b")
const NAME_W := 94

var _view: Control
var _prompt := ""
var _toast := ""
var _toast_t := 0.0
var _overlay: Control
var _icons: Texture2D
var _energy_pulse := 0.0
var _taking_map := false  # Leo está sacando el plano del bolsillo


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("hud")
	_icons = load("res://assets/sprites/iconos.png")
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_hud)
	add_child(_view)
	GameState.toast.connect(func(t: String) -> void:
		_toast = t
		_toast_t = 3.0)
	PowerGrid.circuit_changed.connect(func(_id: String, _on: bool) -> void: _energy_pulse = 2.5)
	await get_tree().process_frame
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		player.focus_changed.connect(func(t: Interactable) -> void: _prompt = t.prompt if t else "")


func _process(delta: float) -> void:
	_toast_t = max(0.0, _toast_t - delta)
	_energy_pulse = max(0.0, _energy_pulse - delta)
	_view.visible = _overlay == null
	_view.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _overlay:
		if event.is_action_pressed("pause") or (event.is_action_pressed("inventory") and _overlay is INVENTORY) \
				or (event.is_action_pressed("map") and _overlay is MAP):
			get_viewport().set_input_as_handled()
			if _overlay is MAP:
				_overlay.fold(_after_map)
			elif _overlay.has_meta("from_pause"):
				open(PAUSE.new())
			else:
				close_overlay()
		return
	if GameState.is_busy() or _taking_map:
		return
	if event.is_action_pressed("pause"):
		open(PAUSE.new())
	elif event.is_action_pressed("inventory"):
		open(INVENTORY.new())
	elif event.is_action_pressed("map"):
		_take_out_map()
	else:
		return
	get_viewport().set_input_as_handled()


## Leo saca el plano del bolsillo (animación en el mundo) y después se despliega en pantalla.
func _take_out_map() -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null:
		open(MAP.new())
		return
	_taking_map = true
	player.take_out_map()
	await get_tree().create_timer(Player.MAP_TIME * 0.8).timeout
	_taking_map = false
	if _overlay == null and not GameState.is_busy():
		open(MAP.new())


func _after_map() -> void:
	if _overlay and _overlay.has_meta("from_pause"):
		open(PAUSE.new())
		return
	close_overlay()
	var player := get_tree().get_first_node_in_group("player") as Player
	if player:
		player.put_away_map()


## Abre un panel a pantalla completa, pausando el juego. Solo uno a la vez.
func open(panel: Control, from_pause := false) -> void:
	if _overlay:
		_overlay.queue_free()
	else:
		GameState.modal += 1
	_overlay = panel
	if from_pause:
		panel.set_meta("from_pause", true)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	get_tree().paused = true
	if not panel is MAP:
		AudioManager.play("click", -4.0)


func close_overlay() -> void:
	if not _overlay:
		return
	_overlay.queue_free()
	_overlay = null
	GameState.modal = max(0, GameState.modal - 1)
	get_tree().paused = false


func show_document(id: String) -> void:
	var inv := INVENTORY.new()
	inv.select_id = id
	open(inv)


func _draw_hud() -> void:
	var v := _view
	var font := v.get_theme_default_font()
	var bg := Color(GameState.C_BG, 0.72)
	_draw_objective(v, font, bg)
	# Energía
	var lvl := PowerGrid.level()
	v.draw_rect(Rect2(310, 4, 112, 15), bg)
	v.draw_string(font, Vector2(314, 15), "ENERGÍA", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GameState.C_DIM)
	for i in PowerGrid.TOTAL:
		var on := i < lvl
		var c := GameState.C_GREEN if on else Color("2b303b")
		if on and _energy_pulse > 0.0 and int(_energy_pulse * 6) % 2 == 0:
			c = Color.WHITE
		v.draw_rect(Rect2(360 + i * 6, 7, 5, 9), c)
	_draw_vest(v, font)
	# Salud
	v.draw_rect(Rect2(350, 220, 72, 16), bg)
	for i in GameState.MAX_HEALTH:
		var col := 6 if i < GameState.health else 7
		v.draw_texture_rect_region(_icons, Rect2(353 + i * 13, 222, 12, 12), Rect2(col * 12, 0, 12, 12))
	if Radio.active:
		return
	# Aviso de interacción y mensajes
	if _prompt != "" and not GameState.is_busy():
		var text := "[E] " + _prompt
		var w := text.length() * 6 + 10
		v.draw_rect(Rect2(213 - w / 2.0, 192, w, 15), bg)
		v.draw_rect(Rect2(213 - w / 2.0, 192, w, 15), GameState.C_YELLOW, false, 1.0)
		v.draw_string(font, Vector2(218 - w / 2.0, 203), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GameState.C_YELLOW)
	if _toast_t > 0.0:
		var w2 := _toast.length() * 6 + 10
		var a: float = min(1.0, _toast_t)
		v.draw_rect(Rect2(213 - w2 / 2.0, 36, w2, 15), Color(GameState.C_BG, 0.8 * a))
		v.draw_string(font, Vector2(218 - w2 / 2.0, 47), _toast, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(GameState.C_TEXT, a))


## Objetivo: tarjeta con el objetivo y, debajo, una pista corta de qué hacer o dónde está.
func _draw_objective(v: Control, font: Font, bg: Color) -> void:
	var obj := Quest.current_text()
	var hint := Quest.current_hint()
	var w := font.get_string_size(obj, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	if hint != "":
		w = maxf(w, font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	w = minf(w + 14, 292)
	var h := 26.0 if hint != "" else 15.0
	v.draw_rect(Rect2(4, 4, w, h), bg)
	v.draw_rect(Rect2(4, 4, w, h), Color(GameState.C_YELLOW, 0.35), false, 1.0)
	v.draw_rect(Rect2(4, 4, 3, h), GameState.C_YELLOW)
	v.draw_string(font, Vector2(11, 14), obj, HORIZONTAL_ALIGNMENT_LEFT, w - 10, 12, Color.WHITE)
	if hint != "":
		v.draw_string(font, Vector2(11, 26), hint, HORIZONTAL_ALIGNMENT_LEFT, w - 10, 12, GameState.C_YELLOW)


## Chaleco: bolsillos de herramienta (con su tecla), la que está en la mano y, aparte,
## componentes y documentos.
func _draw_vest(v: Control, font: Font) -> void:
	var slots := Inventory.tool_slots()
	var extras: Array[String] = Inventory.by_category("componentes")
	extras.append_array(Inventory.by_category("mision"))
	extras.append_array(Inventory.by_category("documentos"))
	var held_name := Inventory.item_name(Inventory.equipped) if Inventory.equipped != "" else "Manos libres"
	var name_w := maxf(font.get_string_size(held_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 56.0)
	var x0 := 4.0
	var y0 := 210.0
	var pockets_w := 6.0 + slots.size() * 22.0
	var width := pockets_w + name_w + 12.0
	var extra_w := 0.0
	for id: String in extras:
		extra_w += 30.0 if _shows_count(id) else 16.0
	if extra_w > 0.0:
		width += extra_w + 6.0
	# Fondo del chaleco con costura
	v.draw_rect(Rect2(x0, y0, width, 26), Color(VEST, 0.92))
	v.draw_rect(Rect2(x0, y0, width, 26), GameState.C_BG, false, 1.0)
	for sx in range(int(x0) + 2, int(x0 + width) - 2, 4):
		v.draw_rect(Rect2(sx, y0 + 2, 2, 1), Color(GameState.C_YELLOW, 0.35))
	# Bolsillos
	for i in slots.size():
		var id: String = slots[i]
		var r := Rect2(x0 + 4 + i * 22, y0 + 5, 19, 19)
		var held: bool = id == Inventory.equipped
		var has := Inventory.has(id)
		v.draw_rect(r, POCKET if has else Color(POCKET, 0.45))
		if has:
			_draw_icon(v, id, r.position + Vector2(3.5, 3.5).floor())
		v.draw_rect(r, GameState.C_YELLOW if held else Color(EMPTY, 0.6 if has else 0.3), false, 2.0 if held else 1.0)
		# Tecla del bolsillo, en la esquina
		v.draw_rect(Rect2(r.position + Vector2(-1, -3), Vector2(7, 8)), GameState.C_YELLOW if held else Color("2b303b"))
		v.draw_string(font, r.position + Vector2(0, 4), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color("0b0d12") if held else GameState.C_TEXT)
	# Lo que trae en la mano
	var nx := x0 + pockets_w + 4
	v.draw_string(font, Vector2(nx, y0 + 12), "EN LA MANO", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(EMPTY, 0.9))
	v.draw_string(font, Vector2(nx, y0 + 23), held_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
		GameState.C_YELLOW if Inventory.equipped != "" else EMPTY)
	# Componentes y documentos
	if extra_w > 0.0:
		var x := nx + name_w + 8
		v.draw_rect(Rect2(x - 4, y0 + 5, 1, 18), Color(EMPTY, 0.5))
		for id: String in extras:
			v.draw_rect(Rect2(x - 1, y0 + 7, 14, 14), Color(POCKET, 0.7))
			_draw_icon(v, id, Vector2(x, y0 + 8))
			x += 16
			if _shows_count(id):
				v.draw_string(font, Vector2(x, y0 + 19), "x%d" % Inventory.count(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
				x += 14


func _shows_count(id: String) -> bool:
	return Inventory.defs[id]["categoria"] == "componentes"


func _draw_icon(v: Control, id: String, pos: Vector2) -> void:
	var ic: int = Inventory.defs[id]["icono"]
	v.draw_texture_rect_region(_icons, Rect2(pos, Vector2(12, 12)), Rect2(ic * 12, 0, 12, 12))
