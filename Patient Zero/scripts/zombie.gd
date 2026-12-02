extends Node2D

const SPEED = 60

# Área de trackeo ovalada (más anchura que altura para no trackear desde pisos arriba/abajo)
@export var track_radius_x: float = 200.0 # Radio horizontal: visible en pantalla en idle antes de activarse
@export var track_radius_y: float = 45.0  # Radio vertical: altura reducida para que sólo trackee en el mismo piso

var direction = 1
var _dying := false
var _attack_timer: float = 0.0

var is_emerging: bool = false
var _emerge_tween: Tween = null

# Seguimiento del jugador y giro con retardo
var _is_tracking_player: bool = false
var _turn_timer: float = 0.0
const TURN_DELAY: float = 2.0 # 2 segundos para girar cuando el jugador se pone en su espalda

@onready var ray_cast_right = $RayCastRight
@onready var ray_cast_left = $RayCastLeft
@onready var ray_floor_right = $RayCastFloorRight
@onready var ray_floor_left = $RayCastFloorLeft
@onready var animated_sprite = $AnimatedSprite2D
@onready var killzone = $Killzone

func _ready() -> void:
	z_index = 1
	add_to_group("enemies")
	
	if animated_sprite and animated_sprite.sprite_frames:
		animated_sprite.sprite_frames.set_animation_loop(&"death", false)
	
	if killzone and not killzone.body_entered.is_connected(_on_killzone_body_entered):
		killzone.body_entered.connect(_on_killzone_body_entered)

	# Sincronizar HitboxArea (colisión que detecta balas) con el nodo hitbox creado por el usuario
	var custom_hitbox = get_node_or_null("hitbox")
	var hitbox_area = get_node_or_null("HitboxArea")
	if custom_hitbox and hitbox_area:
		var area_cs = hitbox_area.get_node_or_null("CollisionShape2D")
		if area_cs:
			area_cs.shape = custom_hitbox.shape
			area_cs.position = custom_hitbox.position
	
	if not is_emerging:
		_play_anim("idle")

func _process(delta):
	if _dying or is_emerging:
		return

	# Si está atacando tras hacer contacto con el jugador, reproducir attack durante 0.5s y quedarse quieto
	if _attack_timer > 0.0:
		_attack_timer -= delta
		_play_anim("attack")
		return

	# Buscar al jugador
	var player = get_tree().get_first_node_in_group("player")
	if not player and get_tree().current_scene:
		player = get_tree().current_scene.get_node_or_null("Scott")
		if not player:
			player = get_tree().current_scene.get_node_or_null("Player")

	# Quedarse quieto con idle si el jugador no está en el área ovalada de trackeo (o si no existe / está muerto)
	var in_range: bool = player != null and _is_player_in_tracking_area(player)
	if not in_range:
		_is_tracking_player = false
		_turn_timer = 0.0
		_play_anim("idle")
		return

	# Al estar dentro del área de trackeo (mismo piso), se mueve con la animación default
	_play_anim("default")

	var diff_x_to_player = player.global_position.x - global_position.x
	var dir_to_player = int(sign(diff_x_to_player))
	if dir_to_player == 0:
		dir_to_player = direction

	# Si recién entra al radio de detección: ir directo al jugador inmediatamente
	if not _is_tracking_player:
		_is_tracking_player = true
		_turn_timer = 0.0
		direction = dir_to_player
	else:
		# Ya estaba detectado.
		# Si el jugador está a su espalda (lo brincó o se puso detrás):
		if dir_to_player != direction:
			_turn_timer += delta
			if _turn_timer >= TURN_DELAY:
				# Pasaron los 2 segundos: girarse hacia el jugador
				direction = dir_to_player
				_turn_timer = 0.0
		else:
			# El jugador está de frente: va directo a él y resetea temporizador de giro
			_turn_timer = 0.0
			direction = dir_to_player

	# 1. Revisar paredes y bordes de piso enfrente (no caer ni bajar por huecos/escaleras)
	if direction == 1:
		if ray_cast_right.is_colliding() or not ray_floor_right.is_colliding():
			direction = -1
			_turn_timer = 0.0
	else:
		if ray_cast_left.is_colliding() or not ray_floor_left.is_colliding():
			direction = 1
			_turn_timer = 0.0

	# 2. Separación y colisión entre zombis (evitar sobreponerse uno con otro)
	var can_advance: bool = true
	var tree = get_tree()
	if tree:
		for other in tree.get_nodes_in_group("enemies"):
			if other == self or not is_instance_valid(other):
				continue
			# Verificar si es otro zombi en el mismo piso
			if abs(other.global_position.y - global_position.y) < 25.0:
				var diff_x = global_position.x - other.global_position.x
				var dist_x = abs(diff_x)
				if dist_x < 22.0:
					# Si el otro zombi está adelante en la dirección a la que marchamos, frenar para no encimarse
					if (other.global_position.x - global_position.x) * direction > 0:
						can_advance = false
					# Empuje suave de separación mutua para no sobreponerse
					var push_dir = sign(diff_x)
					if push_dir == 0.0:
						push_dir = -float(direction)
					position.x += push_dir * 25.0 * delta

	animated_sprite.flip_h = (direction == -1)
	if can_advance:
		position.x += direction * SPEED * delta

func _is_player_in_tracking_area(player: Node2D) -> bool:
	if not is_instance_valid(player):
		return false
	if "is_dead" in player and player.is_dead:
		return false
	var dx = (player.global_position.x - global_position.x) / track_radius_x
	var dy = (player.global_position.y - global_position.y) / track_radius_y
	return (dx * dx + dy * dy) <= 1.0

func _play_anim(anim_name: StringName) -> void:
	if animated_sprite:
		if animated_sprite.animation != anim_name or not animated_sprite.is_playing():
			animated_sprite.play(anim_name)

func _on_killzone_body_entered(body: Node) -> void:
	if _dying or is_emerging:
		return
	# Al hacer contacto con el jugador (hacer daño), reproducir animación attack durante medio segundo (0.5s)
	if body.is_in_group("player") or body.name == "Scott" or body.name == "Player":
		_attack_timer = 0.5
		_play_anim("attack")
		if body.has_method("take_damage"):
			body.take_damage(2, global_position)

func start_emerging(duration: float = 1.3) -> void:
	is_emerging = true
	_turn_timer = 0.0
	_is_tracking_player = false
	
	if not animated_sprite:
		animated_sprite = get_node_or_null("AnimatedSprite2D")
	if not killzone:
		killzone = get_node_or_null("Killzone")
	
	if killzone:
		killzone.monitoring = false
	
	if animated_sprite:
		_play_anim("default")
		var emerge_shader = preload("res://shaders/emerge.gdshader")
		var mat = ShaderMaterial.new()
		mat.shader = emerge_shader
		mat.set_shader_parameter("cutoff_y", -27.0)
		animated_sprite.material = mat
		animated_sprite.position.y = 12.6 - (-27.0 * 0.8) # 34.2 (empujado en la tierra)
		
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

func die():
	if _dying:
		return
	_dying = true
	is_emerging = false
	if _emerge_tween and _emerge_tween.is_valid():
		_emerge_tween.kill()
	if animated_sprite:
		animated_sprite.material = null
		animated_sprite.position.y = -9.0
	_attack_timer = 0.0

	# Si está de espaldas al jugador, girar hacia él para que la animación de muerte se reproduzca correctamente
	var player = get_tree().get_first_node_in_group("player")
	if not player and get_tree().current_scene:
		player = get_tree().current_scene.get_node_or_null("Scott")
		if not player:
			player = get_tree().current_scene.get_node_or_null("Player")
	if player and is_instance_valid(player):
		var dir_to_player = int(sign(player.global_position.x - global_position.x))
		if dir_to_player != 0:
			direction = dir_to_player
			if animated_sprite:
				animated_sprite.flip_h = (direction == -1)

	# Desactivar inmediatamente hitbox dañina y colisiones para que no dañe al jugador al morir
	remove_from_group("enemies")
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

	_play_anim("death")

	# Esperar a reproducir la animación de muerte completa y luego desvanecerse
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

func _on_hitbox_body_entered(body):
	if body and body.has_method("_destroy"):
		body._destroy()
	die()
