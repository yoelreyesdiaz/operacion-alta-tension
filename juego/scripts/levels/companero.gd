class_name Companero
extends CharacterBody2D
## Compañero de la cuadrilla (Capítulo 2). Trabaja en el transformador, cae con la
## descarga y se levanta electrizado (chispas, ojos azules) para perseguir al jugador.
## Sprites: assets/sprites/trabajador.png (fila 0 normal, 1 electrizado de frente, 2 de perfil,
## 3 cuerpo cargado durante la transformación).

const SHEET := preload("res://assets/sprites/trabajador.png")
const FW := 20
const FH := 24
## IA de zombi (v2: vista con paredes + vida).
## Ve a Leo hasta VIEW_RADIUS si nada sólido lo tapa; a menos de NEAR_RADIUS lo nota siempre.
const VIEW_RADIUS := 210.0
const NEAR_RADIUS := 40.0
## Al perderlo de vista va al último punto donde lo vio y lo busca este tiempo.
const SEARCH_TIME := 2.0
## Deambular: velocidad lenta y qué tan lejos se aleja de donde se levantó.
const WANDER_SPEED := 26.0
const WANDER_RANGE := 48.0
## Lo que no tapa la vista: la malla ciclónica (tile) y objetos delgados (postes, señales).
const MALLA_ATLAS := Vector2i(7, 0)
const THIN_PROP := 24.0
## Vida: reacción al verlo, tambaleo al correr y zigzag.
const ALERT_TIME := 0.45
const LURCH := 0.3
const WOBBLE := 10.0

enum Estado { DEAMBULAR, ALERTA, PERSEGUIR, BUSCAR }

var fallen := false
var zombie := false
## Velocidad actual de persecución (la fija el nivel).
var speed := 0.0
var _sprite: Sprite2D
var _glow: PointLight2D
var _t := 0.0
var _walking := false
var _side := false
var _rng := RandomNumberGenerator.new()
## Transformación en curso: tiempo restante y duración total.
var _charge_t := 0.0
var _charge_len := 0.0
## Humo de la ropa quemada tras la transformación.
var _smoke_t := 0.0
## Estado de la IA, punto de origen y destino actual al deambular.
var estado := Estado.DEAMBULAR
var home := Vector2.ZERO
var _wander_to := Vector2.ZERO
var _wander_wait := 0.0
## Si en este cuadro ve a Leo, y dónde lo vio por última vez.
var sees := false
var last_seen := Vector2.ZERO
var _search_t := 0.0
## Cada zombi es distinto: su paso, su vista y el desfase de su tambaleo.
var _speed_k := 1.0
var _view_k := 1.0
var _phase := 0.0
var _alert_t := 0.0
var _spasm_t := 0.0  # sacudida con chispas (al alertarse o en un tic)
var _look_t := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	var col := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(8, 4)
	col.shape = r
	col.position = Vector2(0, -2)
	add_child(col)
	_sprite = Sprite2D.new()
	_sprite.texture = SHEET
	_sprite.region_enabled = true
	_sprite.region_rect = Rect2(0, 0, FW, FH)
	_sprite.position = Vector2(0, -FH / 2.0 + 2)
	add_child(_sprite)
	# Lámpara de casco; al electrizarse es el brillo azul de los ojos.
	_glow = PointLight2D.new()
	_glow.texture = Player.light_texture()
	_glow.texture_scale = 0.6
	_glow.energy = 0.7
	_glow.color = Color(1.0, 0.92, 0.7)
	_glow.position = Vector2(0, -18)
	add_child(_glow)
	_t = _rng.randf() * 3.0


func _process(delta: float) -> void:
	_t += delta
	_smoke_t = maxf(0.0, _smoke_t - delta)
	var row := 0 if not zombie else (2 if _side else 1)
	var f := int(_t * 8.0) % 4 if _walking else 0
	if _charge_t > 0.0:
		_charging(delta)
		return
	_sprite.region_rect = Rect2(f * FW, row * FH, FW, FH)
	if zombie:
		_glow.energy = 0.55 + 0.35 * sin(_t * 7.0)
		_spasm_t = maxf(0.0, _spasm_t - delta)
		if _spasm_t > 0.0:
			_sprite.offset = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 0)).round()
			_glow.energy = _rng.randf_range(1.2, 2.4)
		else:
			_sprite.offset = Vector2.ZERO
	elif not fallen:
		_sprite.position.y = -FH / 2.0 + 2 - (1.0 if int(_t * 2.0) % 2 == 0 else 0.0)  # trabajando
	queue_redraw()


func _draw() -> void:
	if _smoke_t > 0.0:  # la ropa humea
		for k in 4:
			var life := fmod(_t * 0.7 + k * 0.25, 1.0)
			var p := Vector2(sin(_t * 2.0 + k * 1.7) * 3.0 + (k - 1.5) * 3.0, -10.0 - life * 16.0)
			draw_circle(p, 1.5 + life * 2.5, Color(0.55, 0.55, 0.58, 0.45 * (1.0 - life) * minf(_smoke_t, 1.0)))
	if _charge_t > 0.0:
		for k in 8:  # descarga recorriendo el cuerpo tendido
			var a := Vector2(_rng.randf_range(-11, 11), _rng.randf_range(-9, 0))
			draw_line(a, a + Vector2(_rng.randf_range(-4, 4), _rng.randf_range(-4, 4)), Color(0.8, 0.95, 1.0), 1.0)
		draw_circle(Vector2(0, -5), 13.0, Color(0.5, 0.8, 1.0, 0.18))
		return
	if not zombie or fallen or (int(_t * 10.0) % 3 != 0 and _spasm_t <= 0.0):
		return
	if _spasm_t > 0.0:  # arco que le recorre el cuerpo
		var a := Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-20, -4))
		draw_line(a, a + Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-6, 6)), Color(0.8, 0.95, 1.0), 1.0)
	for k in 5:  # chispas que suelta el cuerpo
		var p := Vector2(_rng.randf_range(-7, 7), _rng.randf_range(-20, -2))
		draw_rect(Rect2(p.floor(), Vector2.ONE), Color(0.75, 0.93, 1.0))
	draw_circle(Vector2(0, -10), 9.0, Color(0.4, 0.7, 1.0, 0.1))


## Cae fulminado por la descarga hacia `to` (side: -1 izquierda, 1 derecha).
func fall(to: Vector2, side: int) -> void:
	fallen = true
	_walking = false
	_glow.energy = 0.0
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "global_position", to, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_sprite, "rotation", PI / 2.0 * side, 0.35)
	tw.tween_property(_sprite, "position", Vector2(0, -5), 0.35)


## La descarga del rayo lo recorre: parpadea entre su aspecto normal, el cuerpo cargado
## y el electrizado (cada vez más) mientras convulsiona en el piso.
func charge(time: float) -> void:
	_charge_t = time
	_charge_len = time
	_glow.color = Color(0.6, 0.85, 1.0)


func _charging(delta: float) -> void:
	_charge_t = maxf(0.0, _charge_t - delta)
	var k := 1.0 - _charge_t / _charge_len  # 0 → 1
	var r := _rng.randf()
	var row := 3 if r < 0.35 else (1 if r < 0.35 + 0.6 * k else 0)
	_sprite.region_rect = Rect2(0, row * FH, FW, FH)
	_sprite.offset = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).round()  # convulsiones
	_glow.energy = _rng.randf_range(0.8, 2.2) if row == 3 else 0.4
	_glow.texture_scale = 1.4 if row == 3 else 0.8
	if _charge_t == 0.0:
		_sprite.offset = Vector2.ZERO
		_glow.texture_scale = 0.6
		zombie = true
		_smoke_t = 6.0
	queue_redraw()


## Se levanta convertido en trabajador electrizado.
func rise() -> void:
	_charge_t = 0.0
	_sprite.offset = Vector2.ZERO
	_glow.texture_scale = 0.6
	zombie = true
	_smoke_t = maxf(_smoke_t, 6.0)
	fallen = false
	_glow.color = Color(0.4, 0.75, 1.0)
	_glow.position = Vector2(0, -16)
	_speed_k = _rng.randf_range(0.92, 1.06)
	_view_k = _rng.randf_range(0.9, 1.1)
	_phase = _rng.randf() * TAU
	reset_ai(global_position)
	var tw := create_tween().set_parallel()
	tw.tween_property(_sprite, "rotation", 0.0, 0.6).set_trans(Tween.TRANS_BACK)
	tw.tween_property(_sprite, "position", Vector2(0, -FH / 2.0 + 2), 0.6)


## Camina hacia `target` a la velocidad actual, chocando con muros y objetos.
func chase(target: Vector2) -> void:
	var to := target - global_position
	_walking = to.length() > 2.0 and speed > 0.0
	_side = absf(to.x) > absf(to.y)
	_sprite.flip_h = _side and to.x < 0.0
	velocity = to.normalized() * speed
	move_and_slide()


## Reinicia la IA: vuelve a deambular alrededor de `origin`.
func reset_ai(origin: Vector2) -> void:
	estado = Estado.DEAMBULAR
	home = origin
	_wander_to = origin
	_wander_wait = _rng.randf_range(0.2, 1.0)


## Un paso de IA. Al verlo se alerta (se frena, lo mira y chisporrotea) y luego lo
## persigue tambaleándose; si lo pierde de vista va a donde lo vio, mira alrededor y se rinde.
func think(target: Vector2, chase_speed: float, delta: float) -> void:
	sees = can_see(target)
	if sees:
		last_seen = target
		if estado == Estado.DEAMBULAR or estado == Estado.BUSCAR:
			_alert(target)
	elif estado == Estado.PERSEGUIR:
		estado = Estado.BUSCAR
		_search_t = SEARCH_TIME
	match estado:
		Estado.ALERTA:
			stop()
			_face(last_seen)
			_alert_t -= delta
			if _alert_t <= 0.0:
				estado = Estado.PERSEGUIR if sees else Estado.BUSCAR
				_search_t = SEARCH_TIME
		Estado.PERSEGUIR:
			speed = chase_speed * _speed_k * (1.0 + LURCH * sin(_t * 7.0 + _phase))
			var to := (target - global_position).normalized()
			var zig := Vector2(-to.y, to.x) * sin(_t * 2.3 + _phase) * WOBBLE
			chase(target + zig if global_position.distance_to(target) > 30.0 else target)
		Estado.BUSCAR:
			if global_position.distance_to(last_seen) > 4.0 and get_slide_collision_count() == 0:
				speed = chase_speed * 0.7
				chase(last_seen)
			else:
				stop()
				_look_around(delta)
				_search_t -= delta
				if _search_t <= 0.0:
					reset_ai(global_position)
		_:
			_wander(delta)


func _alert(target: Vector2) -> void:
	estado = Estado.ALERTA
	_alert_t = ALERT_TIME
	_spasm_t = ALERT_TIME
	_face(target)
	AudioManager.play("chispa", -16.0, 0.3)


func _face(target: Vector2) -> void:
	var to := target - global_position
	_side = absf(to.x) > absf(to.y)
	_sprite.flip_h = to.x < 0.0


## Voltea a un lado y al otro, como buscando.
func _look_around(delta: float) -> void:
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = _rng.randf_range(0.35, 0.7)
		_side = true
		_sprite.flip_h = not _sprite.flip_h


## ¿Ve a `target`? Cerca siempre; lejos sólo dentro de VIEW_RADIUS y con línea de vista.
func can_see(target: Vector2) -> bool:
	var d := global_position.distance_to(target)
	if d < NEAR_RADIUS:
		return true
	if d > VIEW_RADIUS * _view_k:
		return false
	return _line_clear(target)


## Rayo de la vista contra lo sólido (capa 1). Atraviesa la malla y los objetos delgados.
func _line_clear(target: Vector2) -> bool:
	var space := get_world_2d().direct_space_state
	var from := global_position
	var dir := (target - from).normalized()
	var ex: Array[RID] = [get_rid()]
	for i in 12:
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, target, 1, ex))
		if hit.is_empty() or hit["collider"] is Player:
			return true
		var c: Object = hit["collider"]
		var pos: Vector2 = hit["position"]
		if c is TileMapLayer:
			var tm := c as TileMapLayer
			var cell := tm.local_to_map(tm.to_local(pos + dir * 1.0))
			if tm.get_cell_atlas_coords(cell) != MALLA_ATLAS:
				return false
			from = pos + dir * 2.0  # sigue del otro lado del alambre
		elif _is_thin(c):
			ex.append(hit["rid"])
		else:
			return false
	return false


func _is_thin(c: Object) -> bool:
	if not c is CollisionObject2D:
		return false
	for k in (c as Node).get_children():
		if k is CollisionShape2D and k.shape is RectangleShape2D:
			return (k.shape as RectangleShape2D).size.x < THIN_PROP
	return false


func _wander(delta: float) -> void:
	if _wander_wait > 0.0:  # parado: mira a los lados y a veces le da un tic
		_wander_wait -= delta
		stop()
		_look_around(delta * 0.5)
		if _rng.randf() < delta * 0.25:
			_spasm_t = 0.2
		return
	if global_position.distance_to(_wander_to) < 3.0:
		_wander_to = home + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(10.0, WANDER_RANGE)
		_wander_wait = _rng.randf_range(0.6, 1.8)
		return
	speed = WANDER_SPEED
	chase(_wander_to)
	if get_slide_collision_count() > 0:  # chocó: escoge otro punto
		_wander_to = global_position


func stop() -> void:
	velocity = Vector2.ZERO
	_walking = false


## Camina sin física (para las cinemáticas).
func walk_to(target: Vector2, time: float) -> void:
	var to := target - global_position
	_walking = true
	_side = absf(to.x) > absf(to.y)
	_sprite.flip_h = _side and to.x < 0.0
	var tw := create_tween()
	tw.tween_property(self, "global_position", target, time)
	tw.tween_callback(func() -> void: _walking = false)
