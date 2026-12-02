extends Node2D

# ─── Constantes de movimiento base (igual que zombie normal) ───────────────────
const SPEED = 60

@export var track_radius_x: float = 200.0
@export var track_radius_y: float = 45.0

# ─── Salto parabólico ──────────────────────────────────────────────────────────
# Distancia horizontal al jugador para activar el salto
@export var jump_min_dist: float = 60.0   # Si está MÁS CERCA que esto, NO salta
@export var jump_max_dist: float = 180.0  # Si está MÁS LEJOS que esto, tampoco salta (fuera de rango)

# Tiempo de carga antes de saltar (reproduce anim "jump")
@export var jump_charge_time: float = 0.6

# Velocidad horizontal del salto
@export var jump_speed_x: float = 180.0

# Velocidad vertical inicial (negativa = hacia arriba)
@export var jump_speed_y: float = -300.0

# Gravedad que se aplica durante el vuelo
@export var jump_gravity: float = 600.0

# Cooldown entre saltos
@export var jump_cooldown: float = 3.5

# ─── Estado interno ────────────────────────────────────────────────────────────
var direction: int = 1
var _dying: bool = false
var _attack_timer: float = 0.0

var is_emerging: bool = false
var _emerge_tween: Tween = null

var _is_tracking_player: bool = false
var _turn_timer: float = 0.0
const TURN_DELAY: float = 2.0

# Estados de salto
enum JumpState { NONE, CHARGING, AIRBORNE }
var _jump_state: JumpState = JumpState.NONE
var _jump_charge_timer: float = 0.0
var _jump_cooldown_timer: float = 0.0
var _jump_vel: Vector2 = Vector2.ZERO  # Velocidad actual durante el vuelo

# ─── Nodos ─────────────────────────────────────────────────────────────────────
@onready var ray_cast_right = $RayCastRight
@onready var ray_cast_left  = $RayCastLeft
@onready var ray_floor_right = $RayCastFloorRight
@onready var ray_floor_left  = $RayCastFloorLeft
@onready var animated_sprite = $AnimatedSprite2D
@onready var killzone        = $Killzone

func _ready() -> void:
	z_index = 1
	add_to_group("enemies")
	add_to_group("zombie_cientifico")

	if animated_sprite and animated_sprite.sprite_frames:
		animated_sprite.sprite_frames.set_animation_loop(&"death", false)

	if killzone and not killzone.body_entered.is_connected(_on_killzone_body_entered):
		killzone.body_entered.connect(_on_killzone_body_entered)

	# Sincronizar HitboxArea con la colisión hitbox personalizada
	var custom_hitbox = get_node_or_null("hitbox")
	var hitbox_area   = get_node_or_null("HitboxArea")
	if custom_hitbox and hitbox_area:
		var area_cs = hitbox_area.get_node_or_null("CollisionShape2D")
		if area_cs:
			area_cs.shape    = custom_hitbox.shape
			area_cs.position = custom_hitbox.position

	if not is_emerging:
		_play_anim(&"idle")

# ──────────────────────────────────────────────────────────────────────────────
func _process(delta: float) -> void:
	if _dying or is_emerging:
		return

	# Cooldown de salto baja siempre
	if _jump_cooldown_timer > 0.0:
		_jump_cooldown_timer -= delta

	# ── Estado: animación de ataque activa ────────────────────────────────────
	if _attack_timer > 0.0:
		_attack_timer -= delta
		_play_anim(&"attack")
		return

	# ── Estado: en el aire (salto parabólico) ─────────────────────────────────
	if _jump_state == JumpState.AIRBORNE:
		_process_airborne(delta)
		return

	# ── Estado: cargando salto ────────────────────────────────────────────────
	if _jump_state == JumpState.CHARGING:
		_process_charging(delta)
		return

	# ── Buscar jugador ────────────────────────────────────────────────────────
	var player = _get_player()

	var in_range: bool = player != null and _is_player_in_tracking_area(player)
	if not in_range:
		_is_tracking_player = false
		_turn_timer = 0.0
		_play_anim(&"idle")
		return

	# ── Movimiento normal (igual que zombie.gd) ───────────────────────────────
	_play_anim(&"default")

	var diff_x_to_player: float = player.global_position.x - global_position.x
	var dir_to_player: int = int(sign(diff_x_to_player))
	if dir_to_player == 0:
		dir_to_player = direction

	if not _is_tracking_player:
		_is_tracking_player = true
		_turn_timer = 0.0
		direction = dir_to_player
	else:
		if dir_to_player != direction:
			_turn_timer += delta
			if _turn_timer >= TURN_DELAY:
				direction = dir_to_player
				_turn_timer = 0.0
		else:
			_turn_timer = 0.0
			direction = dir_to_player

	# Paredes y bordes de piso
	if direction == 1:
		if ray_cast_right.is_colliding() or not ray_floor_right.is_colliding():
			direction = -1
			_turn_timer = 0.0
	else:
		if ray_cast_left.is_colliding() or not ray_floor_left.is_colliding():
			direction = 1
			_turn_timer = 0.0

	# Separación entre zombis
	var can_advance: bool = true
	var tree = get_tree()
	if tree:
		for other in tree.get_nodes_in_group("enemies"):
			if other == self or not is_instance_valid(other):
				continue
			if abs(other.global_position.y - global_position.y) < 25.0:
				var diff_x: float = global_position.x - other.global_position.x
				var dist_x: float = abs(diff_x)
				if dist_x < 22.0:
					if (other.global_position.x - global_position.x) * direction > 0:
						can_advance = false
					var push_dir: float = sign(diff_x)
					if push_dir == 0.0:
						push_dir = -float(direction)
					position.x += push_dir * 25.0 * delta

	animated_sprite.flip_h = (direction == -1)
	if can_advance:
		position.x += direction * SPEED * delta

	# ── Evaluar si iniciar salto ───────────────────────────────────────────────
	_try_start_jump(player)

# ──────────────────────────────────────────────────────────────────────────────
# Fase de carga: el zombi se detiene y reproduce anim "jump"
func _process_charging(delta: float) -> void:
	_play_anim(&"jump")
	animated_sprite.flip_h = (direction == -1)
	_jump_charge_timer -= delta
	if _jump_charge_timer <= 0.0:
		_launch_jump()

# ──────────────────────────────────────────────────────────────────────────────
# Fase aérea: movimiento parabólico con física manual
func _process_airborne(delta: float) -> void:
	_play_anim(&"fall")
	animated_sprite.flip_h = (direction == -1)

	# Aplicar gravedad
	_jump_vel.y += jump_gravity * delta

	# Mover posición
	position += _jump_vel * delta

	# Detectar aterrizaje: raycast hacia abajo desde los pies
	# Se considera aterrizaje cuando la velocidad vertical es positiva (cayendo)
	# y hay suelo muy cerca (20 px abajo)
	if _jump_vel.y > 0.0:
		var space_state = get_world_2d().direct_space_state if get_world_2d() else null
		if space_state:
			var feet_pos: Vector2 = global_position + Vector2(0, 0)
			var query = PhysicsRayQueryParameters2D.create(feet_pos, feet_pos + Vector2(0, 20.0))
			query.collision_mask = 1
			query.collide_with_areas = false
			query.collide_with_bodies = true
			var hit = space_state.intersect_ray(query)
			if hit and not hit.is_empty() and hit.normal.y < -0.5:
				# Aterrizar: ajustar posición a la superficie
				global_position = hit.position + Vector2(0, -12.0)
				_land_jump()

# ──────────────────────────────────────────────────────────────────────────────
func _try_start_jump(player: Node2D) -> void:
	if player == null or not is_instance_valid(player):
		return
	if _jump_cooldown_timer > 0.0:
		return
	# No saltar si está atacando o emergiendo
	if _attack_timer > 0.0 or is_emerging:
		return

	# Contar cuántos científicos hay en pantalla
	var tree = get_tree()
	if tree:
		var cientificos = tree.get_nodes_in_group("zombie_cientifico")
		# Filtrar solo los que están vivos y en vuelo o en escena activa
		var count_active: int = 0
		for c in cientificos:
			if is_instance_valid(c) and not c._dying:
				count_active += 1
		if count_active > 2:
			return  # Máximo 2 científicos en pantalla

	var dist_x: float = absf(player.global_position.x - global_position.x)
	var dist_y: float = absf(player.global_position.y - global_position.y)

	# El salto solo aplica en el mismo piso aproximado (diferencia vertical pequeña)
	if dist_y > 50.0:
		return

	# Si está en el rango de salto
	if dist_x >= jump_min_dist and dist_x <= jump_max_dist:
		# Orientar hacia el jugador antes de saltar
		var dir_to: int = int(sign(player.global_position.x - global_position.x))
		if dir_to != 0:
			direction = dir_to

		_jump_state = JumpState.CHARGING
		_jump_charge_timer = jump_charge_time

# ──────────────────────────────────────────────────────────────────────────────
func _launch_jump() -> void:
	_jump_state = JumpState.AIRBORNE
	# Velocidad horizontal hacia el jugador, vertical hacia arriba
	_jump_vel = Vector2(direction * jump_speed_x, jump_speed_y)

# ──────────────────────────────────────────────────────────────────────────────
func _land_jump() -> void:
	_jump_state = JumpState.NONE
	_jump_vel = Vector2.ZERO
	_jump_cooldown_timer = jump_cooldown
	_play_anim(&"default")

# ──────────────────────────────────────────────────────────────────────────────
func _is_player_in_tracking_area(player: Node2D) -> bool:
	if not is_instance_valid(player):
		return false
	if "is_dead" in player and player.is_dead:
		return false
	var dx: float = (player.global_position.x - global_position.x) / track_radius_x
	var dy: float = (player.global_position.y - global_position.y) / track_radius_y
	return (dx * dx + dy * dy) <= 1.0

func _play_anim(anim_name: StringName) -> void:
	if animated_sprite:
		if animated_sprite.animation != anim_name or not animated_sprite.is_playing():
			animated_sprite.play(anim_name)

func _get_player() -> Node2D:
	if not is_inside_tree() or not get_tree():
		return null
	var p = get_tree().get_first_node_in_group("player")
	if p and is_instance_valid(p):
		return p
	if get_tree().current_scene:
		p = get_tree().current_scene.get_node_or_null("Scott")
		if not p:
			p = get_tree().current_scene.get_node_or_null("Player")
	return p

# ──────────────────────────────────────────────────────────────────────────────
func _on_killzone_body_entered(body: Node) -> void:
	if _dying or is_emerging:
		return
	if body.is_in_group("player") or body.name == "Scott" or body.name == "Player":
		if _jump_state == JumpState.AIRBORNE:
			_land_jump()
		if body.has_method("take_damage"):
			body.take_damage(4, global_position)
		die()

# ──────────────────────────────────────────────────────────────────────────────
func start_emerging(duration: float = 1.3) -> void:
	is_emerging = true
	_turn_timer = 0.0
	_is_tracking_player = false
	_jump_state = JumpState.NONE

	if not animated_sprite:
		animated_sprite = get_node_or_null("AnimatedSprite2D")
	if not killzone:
		killzone = get_node_or_null("Killzone")

	if killzone:
		killzone.monitoring = false

	if animated_sprite:
		_play_anim(&"default")
		var emerge_shader = preload("res://shaders/emerge.gdshader")
		var mat = ShaderMaterial.new()
		mat.shader = emerge_shader
		mat.set_shader_parameter("cutoff_y", -27.0)
		animated_sprite.material = mat
		animated_sprite.position.y = 12.6 - (-27.0 * 0.8)

		if _emerge_tween and _emerge_tween.is_valid():
			_emerge_tween.kill()
		_emerge_tween = create_tween()
		_emerge_tween.tween_method(func(val: float):
			if is_instance_valid(animated_sprite) and animated_sprite.material:
				animated_sprite.material.set_shader_parameter("cutoff_y", val)
				animated_sprite.position.y = 12.6 - val * 0.8
		, -27.0, 27.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

		_emerge_tween.tween_callback(func():
			is_emerging = false
			if is_instance_valid(animated_sprite):
				animated_sprite.material = null
				animated_sprite.position.y = -9.0
			if is_instance_valid(killzone):
				killzone.monitoring = true
		)

# ──────────────────────────────────────────────────────────────────────────────
func die() -> void:
	if _dying:
		return
	_dying = true
	is_emerging = false
	_jump_state = JumpState.NONE
	_jump_vel = Vector2.ZERO

	if _emerge_tween and _emerge_tween.is_valid():
		_emerge_tween.kill()
	if animated_sprite:
		animated_sprite.material = null
		animated_sprite.position.y = -9.0
	_attack_timer = 0.0

	# Girar hacia el jugador al morir para la animación de muerte
	var player = _get_player()
	if player and is_instance_valid(player):
		var dir_to_player: int = int(sign(player.global_position.x - global_position.x))
		if dir_to_player != 0:
			direction = dir_to_player
			if animated_sprite:
				animated_sprite.flip_h = (direction == -1)

	# Desactivar hitbox dañina
	remove_from_group("enemies")
	remove_from_group("zombie_cientifico")
	var hb = get_node_or_null("hitbox")
	if hb:
		hb.set_deferred("disabled", true)
	var kz = get_node_or_null("Killzone")
	if kz:
		kz.monitoring = false
		kz.monitorable = false
		var cs = kz.get_node_or_null("CollisionShape2D")
		if cs:
			cs.set_deferred("disabled", true)
	var ha = get_node_or_null("HitboxArea")
	if ha:
		ha.monitoring = false
		ha.monitorable = false
		var cs_ha = ha.get_node_or_null("CollisionShape2D")
		if cs_ha:
			cs_ha.set_deferred("disabled", true)

	_play_anim(&"death")

	var death_duration: float = 1.0
	if animated_sprite and animated_sprite.sprite_frames:
		var frame_count = animated_sprite.sprite_frames.get_frame_count(&"death")
		var fps = animated_sprite.sprite_frames.get_animation_speed(&"death")
		if fps > 0.0 and frame_count > 0:
			death_duration = float(frame_count) / fps

	var tw = create_tween()
	tw.tween_interval(max(death_duration, 0.6))
	tw.tween_property(animated_sprite, "modulate:a", 0.0, 0.4)
	tw.tween_callback(queue_free)

func _on_hitbox_body_entered(body: Node) -> void:
	if body and body.has_method("_destroy"):
		body._destroy()
	die()
