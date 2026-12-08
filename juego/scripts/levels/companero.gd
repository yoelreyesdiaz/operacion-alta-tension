class_name Companero
extends CharacterBody2D
## Compañero de la cuadrilla (Capítulo 2). Trabaja en el transformador, cae con la
## descarga y se levanta electrizado (chispas, ojos azules) para perseguir al jugador.
## Sprites: assets/sprites/trabajador.png (fila 0 normal, 1 electrizado de frente, 2 de perfil,
## 3 cuerpo cargado durante la transformación).

const SHEET := preload("res://assets/sprites/trabajador.png")
const FW := 20
const FH := 24
## IA de zombi (v4: vista con paredes, vida, memoria, oído, grupo e interiores).
## Ve a Leo hasta VIEW_RADIUS si nada sólido lo tapa; a menos de NEAR_RADIUS lo nota siempre.
const VIEW_RADIUS := 150.0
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
## Vista: de frente (cono de ±60°) ven hasta VIEW_RADIUS; de lado o de espaldas sólo SIDE_VIEW.
## Ya alertados miran a todos lados.
const VIEW_CONE := 0.5
const SIDE_VIEW := 80.0
## Ya persiguiéndolo lo siguen con la vista un poco más lejos de lo que lo detectan.
const TRACK_K := 1.3
## Memoria: si una esquina o un poste lo tapa un instante, siguen hacia donde iba.
const MEMORY_TIME := 0.6
## Al perderlo calculan a dónde iba (rumbo de Leo) y lo buscan ahí.
const PREDICT_TIME := 0.8
const PREDICT_MAX := 80.0
## Oído: Leo corriendo hace ruido; a través de una pared se oye menos. Caminando no se oye.
const HEAR_RUN := 110.0
const HEAR_WALL_K := 0.6
## Grupo: el que lo ve avisa a los que estén cerca, y no se amontonan.
const CALL_RADIUS := 140.0
const SEPARATION := 14.0
## Interiores (áreas cerradas con equipo, poca luz y estorbos): si el zombi o Leo están
## adentro, todo el alcance de la vista se reduce. De cerca (NEAR_RADIUS) lo nota igual.
const INTERIOR_K := 0.55

enum Estado { DEAMBULAR, INVESTIGAR, ALERTA, PERSEGUIR, BUSCAR }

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
## Hacia dónde mira (para el cono de visión), cuánto lleva sin verlo y el rumbo de Leo.
var look_dir := Vector2.DOWN
var heard := false
var _level: Node
## Edificio (sight): cuándo lo vio por última vez, fin de la alerta y fin de la búsqueda.
var _seen_at := -INF
var _alert_until := 0.0
var _search_end := 0.0
var _unseen_t := 0.0
var _target_vel := Vector2.ZERO
## Edificio: puntos que sigue (`follow`) o el siguiente punto de su ronda (`roam`).
var route := PackedVector2Array()
## Edificio: cuarto al que se dirige (lo decide el nivel).
var goal := ""
## Edificio: golpea la puerta blindada cerrada.
var pounding := false
var _roam := Rect2()
var _roam_wait := 0.0
## Final: se descargó a tierra y está tendido, aturdido (sin carga).
var stunned := false
## Final: Leo lo ayudó a levantarse; vuelve a ser él.
var healthy := false
## Arcos de la descarga a tierra (tiempo restante).
var _ground_t := 0.0
## Globo de texto sobre la cabeza.
var _say := ""
var _say_t := 0.0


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
	_ground_t = maxf(0.0, _ground_t - delta)
	_say_t = maxf(0.0, _say_t - delta)
	var row := 0 if not zombie else (2 if _side else 1)
	var f := int(_t * 8.0) % 4 if _walking else 0
	if _charge_t > 0.0:
		_charging(delta)
		return
	if pounding:  # empuja la puerta con los brazos, de frente
		row = 1
		f = 1 + int(_t * 6.0) % 2
		_sprite.flip_h = false
		_sprite.position.y = -FH / 2.0 + 2 + (1.0 if f == 2 else 0.0)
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
	if _say_t > 0.0:
		_draw_say()
	if _ground_t > 0.0:  # la carga se va al piso
		for k in 6:
			var a := Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-20, -6))
			draw_line(a, Vector2(a.x + _rng.randf_range(-5, 5), 1.0), Color(0.8, 0.95, 1.0), 1.0)
		draw_circle(Vector2(0, -10), 11.0, Color(0.5, 0.8, 1.0, 0.25 * _ground_t))
	if stunned:  # aturdido: estrellitas girando sobre la cabeza
		for k in 3:
			var a := _t * 4.0 + k * TAU / 3.0
			draw_rect(Rect2(Vector2(cos(a) * 6.0, -14.0 + sin(a) * 2.0).floor(), Vector2.ONE * 2.0), Color(1.0, 0.86, 0.35))
		return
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
	if pounding and int(_t * 6.0) % 2 == 1:  # chispas contra la puerta
		for k in 4:
			var q := Vector2(_rng.randf_range(-6, 6), _rng.randf_range(0, 5))
			draw_line(q, q + Vector2(_rng.randf_range(-3, 3), _rng.randf_range(-3, 3)), Color(0.8, 0.95, 1.0), 1.0)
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
	if to.length() > 0.5:
		look_dir = to.normalized()
	velocity = to.normalized() * speed + _separation() * speed * 0.6
	move_and_slide()


## Empuje para no encimarse con los demás zombis.
func _separation() -> Vector2:
	var push := Vector2.ZERO
	if not zombie or get_parent() == null:
		return push
	for c in get_parent().get_children():
		if c != self and c is Companero and c.zombie:
			var away: Vector2 = global_position - c.global_position
			var d := away.length()
			if d > 0.01 and d < SEPARATION:
				push += away / d * (1.0 - d / SEPARATION)
	return push


## Reinicia la IA: vuelve a deambular alrededor de `origin`.
func reset_ai(origin: Vector2) -> void:
	estado = Estado.DEAMBULAR
	home = origin
	_wander_to = origin
	_wander_wait = _rng.randf_range(0.2, 1.0)


## Un paso de IA.
## - Si lo ve: se alerta (se frena, lo mira, chisporrotea y avisa a los cercanos) y lo persigue.
## - Si una pared lo tapa: lo sigue de memoria MEMORY_TIME hacia donde iba; después calcula a
##   dónde se dirigía, va a buscarlo ahí, mira alrededor y, si no aparece, se rinde.
## - Si no lo ve pero lo oye correr: va a investigar el ruido.
func think(target: Vector2, chase_speed: float, delta: float, target_vel := Vector2.ZERO) -> void:
	sees = can_see(target)
	heard = false
	if sees:
		last_seen = target
		_target_vel = target_vel
		_unseen_t = 0.0
		if estado == Estado.DEAMBULAR or estado == Estado.BUSCAR or estado == Estado.INVESTIGAR:
			_alert(target)
	else:
		_unseen_t += delta
		heard = _hears(target, target_vel)
		if heard and (estado == Estado.DEAMBULAR or estado == Estado.BUSCAR):
			investigate(target)
		if estado == Estado.PERSEGUIR and _unseen_t > MEMORY_TIME:
			estado = Estado.BUSCAR
			_search_t = SEARCH_TIME
			last_seen += (_target_vel * PREDICT_TIME).limit_length(PREDICT_MAX)
	match estado:
		Estado.ALERTA:
			stop()
			_face(last_seen)
			_alert_t -= delta
			if _alert_t <= 0.0:
				estado = Estado.PERSEGUIR if sees else Estado.BUSCAR
				_search_t = SEARCH_TIME
		Estado.PERSEGUIR:
			var aim := target if sees else last_seen + _target_vel * _unseen_t
			speed = chase_speed * _speed_k * (1.0 + LURCH * sin(_t * 7.0 + _phase))
			var to := (aim - global_position).normalized()
			var zig := Vector2(-to.y, to.x) * sin(_t * 2.3 + _phase) * WOBBLE
			chase(aim + zig if global_position.distance_to(aim) > 30.0 else aim)
		Estado.BUSCAR, Estado.INVESTIGAR:
			if global_position.distance_to(last_seen) > 4.0 and get_slide_collision_count() == 0:
				speed = chase_speed * 0.7 if estado == Estado.BUSCAR else WANDER_SPEED * 2.2
				chase(last_seen)
			else:
				stop()
				_look_around(delta)
				_search_t -= delta
				if _search_t <= 0.0:
					reset_ai(global_position)
		_:
			_wander(delta)


## Se levanta sabiendo dónde está Leo: lo mira y va por él (si no lo ve, lo busca de memoria).
func hunt(target: Vector2) -> void:
	estado = Estado.PERSEGUIR
	last_seen = target
	_unseen_t = 0.0
	_target_vel = Vector2.ZERO
	_face(target)


## Va a ver qué fue el ruido en `pos` (pasos de Leo o el aviso de otro zombi).
func investigate(pos: Vector2) -> void:
	estado = Estado.INVESTIGAR
	last_seen = pos
	_search_t = SEARCH_TIME
	_face(pos)


## Oye a Leo sólo si corre; una pared en medio apaga el ruido.
func _hears(target: Vector2, target_vel: Vector2) -> bool:
	if target_vel.length() <= Player.WALK + 5.0:
		return false
	var r := HEAR_RUN if _line_clear(target) else HEAR_RUN * HEAR_WALL_K
	return global_position.distance_to(target) < r


func _alert(target: Vector2) -> void:
	estado = Estado.ALERTA
	_alert_t = ALERT_TIME
	_spasm_t = ALERT_TIME
	_face(target)
	AudioManager.play("chispa", -16.0, 0.3)
	# Avisa a los de la cuadrilla que estén cerca: van a ver.
	for c in get_parent().get_children():
		if c != self and c is Companero and c.zombie and c.visible and global_position.distance_to(c.global_position) < CALL_RADIUS:
			if c.estado == Estado.DEAMBULAR or c.estado == Estado.BUSCAR:
				c.investigate(target)


func _face(target: Vector2) -> void:
	var to := target - global_position
	_side = absf(to.x) > absf(to.y)
	_sprite.flip_h = to.x < 0.0
	if to.length() > 0.5:
		look_dir = to.normalized()


## Voltea a un lado y al otro, como buscando.
func _look_around(delta: float) -> void:
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = _rng.randf_range(0.35, 0.7)
		_side = true
		_sprite.flip_h = not _sprite.flip_h
		look_dir = Vector2.LEFT if _sprite.flip_h else Vector2.RIGHT


## ¿Ve a `target`? Cerca siempre. Lejos: dentro de su alcance (de frente o, ya alertado,
## a todos lados; de espaldas sólo SIDE_VIEW) y con línea de vista.
func can_see(target: Vector2) -> bool:
	var d := global_position.distance_to(target)
	if d < NEAR_RADIUS:
		return true
	if d > view_range(target):
		return false
	return _line_clear(target)


func view_range(target: Vector2) -> float:
	var k := interior_k(target)
	if estado == Estado.PERSEGUIR or estado == Estado.ALERTA:
		return VIEW_RADIUS * _view_k * TRACK_K * k
	var alert := estado != Estado.DEAMBULAR
	var front := look_dir.dot((target - global_position).normalized()) > VIEW_CONE
	return (VIEW_RADIUS * _view_k if alert or front else SIDE_VIEW) * k


## INTERIOR_K si el zombi o Leo están adentro de un área cerrada del nivel; 1 afuera.
func interior_k(target: Vector2) -> float:
	if _level == null:
		_level = get_parent()
		while _level != null and not _level.has_method("is_interior"):
			_level = _level.get_parent()
		if _level == null:
			return 1.0
	if _level.is_interior(global_position) or _level.is_interior(target):
		return INTERIOR_K
	return 1.0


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
	route = PackedVector2Array()
	_roam = Rect2()
	_unpound()


## Edificio: la misma vista que en el patio (muros, puertas cerradas y alcance de interior),
## pero el nivel lo mueve por las rutas de los cuartos. Devuelve a dónde debe ir por lo que vio:
## su propia posición si se queda quieto (alertándose o mirando alrededor), o Vector2.INF si no
## ha visto nada (el nivel decide: carnadas o cuarto de seguridad).
func sight(target: Vector2, dt: float) -> Vector2:
	sees = can_see(target)
	if sees:
		last_seen = target
		_seen_at = _t
		if estado == Estado.DEAMBULAR or estado == Estado.BUSCAR or estado == Estado.INVESTIGAR:
			_alert(target)
			_alert_until = _t + ALERT_TIME
	match estado:
		Estado.ALERTA:
			_face(last_seen)
			if _t < _alert_until:
				return global_position
			estado = Estado.PERSEGUIR if sees else Estado.BUSCAR
			_search_end = 0.0
			return last_seen
		Estado.PERSEGUIR:
			if sees or _t - _seen_at < MEMORY_TIME:
				return last_seen
			estado = Estado.BUSCAR  # lo perdió: va a donde lo vio por última vez
			_search_end = 0.0
			return last_seen
		Estado.BUSCAR, Estado.INVESTIGAR:
			if global_position.distance_to(last_seen) > 6.0 and _search_end == 0.0:
				return last_seen
			if _search_end == 0.0:
				_search_end = _t + SEARCH_TIME
			if _t < _search_end:
				_look_around(dt)
				return global_position
			reset_ai(global_position)  # se rinde: vuelve a lo que estaba haciendo
	return Vector2.INF


## Edificio: camina por los puntos de `r` (p. ej. una ruta de MapaCuartos), sin física.
func follow(r: PackedVector2Array) -> void:
	route = r
	_roam = Rect2()
	_unpound()


## Edificio: ronda dentro de `rect`, caminando a puntos al azar con pausas.
func roam(rect: Rect2) -> void:
	_roam = rect
	route = PackedVector2Array()
	_unpound()
	_roam_wait = 0.0


## Edificio: se queda golpeando la puerta blindada.
func pound() -> void:
	stop()
	pounding = true


func _unpound() -> void:
	if pounding:
		pounding = false
		_sprite.position.y = -FH / 2.0 + 2


func roaming() -> bool:
	return _roam.has_area()


func _physics_process(delta: float) -> void:
	if fallen or speed <= 0.0 or (route.is_empty() and not _roam.has_area()):
		return
	if route.is_empty():
		_roam_wait -= delta
		if _roam_wait > 0.0:
			return
		route = PackedVector2Array([Vector2(_rng.randf_range(_roam.position.x, _roam.end.x),
			_rng.randf_range(_roam.position.y, _roam.end.y))])
	var to := route[0] - global_position
	var step := speed * delta
	if to.length() <= step:
		global_position = route[0]
		route.remove_at(0)
		if route.is_empty():
			_walking = false
			velocity = Vector2.ZERO
			_roam_wait = _rng.randf_range(0.4, 1.4)
		return
	_walking = true
	look_dir = to.normalized()
	_side = absf(to.x) > absf(to.y)
	_sprite.flip_h = _side and to.x < 0.0
	velocity = to / to.length() * speed
	move_and_slide()


## Final: las tierras descargan la carga. Arcos al piso, cae donde está y queda aturdido.
func discharge(side := 1) -> void:
	stop()
	speed = 0.0
	zombie = false
	_smoke_t = 0.0
	_ground_t = 0.7
	_glow.energy = 1.6
	var tw := create_tween()
	tw.tween_interval(0.6)
	tw.tween_callback(func() -> void:
		fall(global_position + Vector2(4 * side, 2), side)
		stunned = true)


## Final: Leo lo ayuda; se levanta normal (sin chispas ni humo).
func recover() -> void:
	stunned = false
	healthy = true
	zombie = false
	fallen = false
	_smoke_t = 0.0
	_ground_t = 0.0
	_glow.color = Color(1.0, 0.92, 0.7)
	_glow.position = Vector2(0, -18)
	_glow.energy = 0.7
	var tw := create_tween().set_parallel()
	tw.tween_property(_sprite, "rotation", 0.0, 0.5).set_trans(Tween.TRANS_BACK)
	tw.tween_property(_sprite, "position", Vector2(0, -FH / 2.0 + 2), 0.5)


## Muestra `text` en un globo sobre la cabeza durante `time` segundos.
func say(text: String, time := 3.0) -> void:
	_say = text
	_say_t = time


func _draw_say() -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(_say, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var box := Rect2(Vector2(-w / 2.0 - 3.0, -46.0), Vector2(w + 6.0, 13.0))
	box.position = box.position.round()
	var a := minf(1.0, _say_t * 2.0)
	draw_rect(box, Color(0.05, 0.06, 0.09, 0.85 * a))
	draw_rect(box, Color(1.0, 0.86, 0.35, a), false, 1.0)
	draw_rect(Rect2(Vector2(-1, box.end.y), Vector2(2, 2)), Color(1.0, 0.86, 0.35, a))
	draw_string(font, Vector2(box.position.x + 3.0, box.position.y + 10.0), _say, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, a))


## Camina sin física (para las cinemáticas).
func walk_to(target: Vector2, time: float) -> void:
	var to := target - global_position
	_walking = true
	_side = absf(to.x) > absf(to.y)
	_sprite.flip_h = _side and to.x < 0.0
	var tw := create_tween()
	tw.tween_property(self, "global_position", target, time)
	tw.tween_callback(func() -> void: _walking = false)
