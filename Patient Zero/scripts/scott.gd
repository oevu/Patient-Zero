extends CharacterBody2D

@export_group("Movimiento")
@export var speed: float = 80.0
@export var jump_velocity: float = -171.5
@export var max_jump_height: float = 40.0
@export var climb_speed: float = 90.0
@export var step_height: float = 5.0

@export_group("Camara")
@export var cam_offset_max: float = 18.0
@export var cam_smooth: float = 5.0

@export_group("Interfaz")
@export var auto_spawn_hud: bool = true

var gravity = ProjectSettings.get_setting("physics/2d/default_gravity")

var _ladder_layers: Array[TileMapLayer] = []
var _ladder_layer: TileMapLayer = null

var _pinchos_layers: Array[TileMapLayer] = []
var _last_safe_ground_pos: Vector2 = Vector2.ZERO

@onready var animated_sprite = $AnimatedSprite2D
@onready var camara = get_node_or_null("camara")

var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_intensity: float = 0.0

func shake_camera(duration: float = 1.0, intensity: float = 5.0) -> void:
	_shake_duration = duration
	_shake_timer = duration
	_shake_intensity = intensity

# ─── Armas ───────────────────────────────────────────────────────────────────
var knife_scene = preload("res://scenes/knife.tscn")
var pistol_scene = preload("res://scenes/pistol.tscn")

var _knife_node: Node2D = null
var _pistol_node: Node2D = null
var _has_pistol := false
var _current_weapon := "knife"  # Inicia con cuchillo por defecto
var _pending_ammo := 0          # Balas recogidas antes de tener la pistola

var input_enabled := true:
	set(val):
		input_enabled = val
		_update_weapon_input_state()

var modal_open := false:
	set(val):
		modal_open = val
		_update_weapon_input_state()

@export_group("Vida")
@export var max_health: int = 10
var current_health: int = 10
var is_dead := false
var is_invulnerable: bool = false
var _invuln_timer: float = 0.0
const INVULN_DURATION: float = 1.0
var _knockback_timer: float = 0.0
const KNOCKBACK_DURATION: float = 0.2
const KNOCKBACK_SPEED: float = 200.0
var _hit_timer: float = 0.0
const HIT_DURATION: float = 0.5
var _jump_sfx_timer: float = 0.0

func _get_player_hud() -> CanvasLayer:
	if not is_inside_tree() or not get_tree():
		return null
	var h = get_tree().get_first_node_in_group("player_hud")
	if h:
		return h as CanvasLayer
	if get_tree().current_scene:
		h = get_tree().current_scene.find_child("PlayerHUD", true, false)
		if h:
			return h as CanvasLayer
	return null

func take_damage(amount: int, from_position: Vector2) -> void:
	if is_dead or is_invulnerable:
		return
	current_health -= amount
	current_health = max(current_health, 0)
	print("Scott recibió daño! Vida actual: ", current_health, "/", max_health)

	if current_health <= 0:
		die()
		return

	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_player_hit"):
		gm.play_sfx_player_hit()

	# Animación de hit durante 0.5 segundos
	_hit_timer = HIT_DURATION
	if animated_sprite:
		animated_sprite.play("hit")
		animated_sprite.visible = true

	# Knockback en dirección opuesta al atacante
	var knock_dir = sign(global_position.x - from_position.x)
	if knock_dir == 0.0:
		knock_dir = -1.0 if scale.x > 0 else 1.0
	velocity.x = knock_dir * KNOCKBACK_SPEED
	velocity.y = -80.0
	_knockback_timer = KNOCKBACK_DURATION

	# Invulnerabilidad temporal para evitar doble golpe instantáneo
	is_invulnerable = true
	_invuln_timer = INVULN_DURATION

func heal(amount: int = -1) -> void:
	if is_dead:
		return
	if amount <= 0:
		current_health = max_health
	else:
		current_health = min(current_health + amount, max_health)
	print("Scott recibió curación! Vida actual: ", current_health, "/", max_health)
	var hud = _get_player_hud()
	if hud and hud.has_method("_update_health"):
		hud._update_health()

func get_health_info() -> Dictionary:
	return {
		"current": current_health,
		"max": max_health
	}

func die() -> void:
	if is_dead:
		return
	is_dead = true
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_player_death"):
		gm.play_sfx_player_death()

	var music = get_node_or_null("/root/Music")
	if music and music.has_method("stop_horde"):
		music.stop_horde()

	current_health = 0
	input_enabled = false
	velocity = Vector2.ZERO
	set_deferred("collision_layer", 0)
	_hit_timer = 0.0

	# Ocultar armas para mostrar claramente el sprite de muerte
	if _knife_node and is_instance_valid(_knife_node):
		_knife_node.visible = false
	if _pistol_node and is_instance_valid(_pistol_node):
		_pistol_node.visible = false

	if animated_sprite:
		animated_sprite.play("death")
		animated_sprite.visible = true

	# Filtro rojo ligero en pantalla durante la muerte
	var hud = _get_player_hud()
	if hud and hud.has_method("show_death_filter"):
		hud.show_death_filter(2.0)

	Engine.time_scale = 1.0
	if gm:
		gm.open_pause_on_reload = false

	var tree = get_tree()
	if tree:
		var timer = tree.create_timer(2.0, true, false, true)
		timer.timeout.connect(func():
			var h = _get_player_hud()
			if h and h.has_method("show_death_menu"):
				h.show_death_menu()
			else:
				get_tree().paused = true
		)

func _ready() -> void:
	Engine.time_scale = 1.0
	is_dead = false
	current_health = max_health
	is_invulnerable = false
	_invuln_timer = 0.0
	_hit_timer = 0.0
	_knockback_timer = 0.0
	_last_safe_ground_pos = global_position

	# Posicionar en checkpoint activo si existe para esta escena
	var gm = get_node_or_null("/root/GameManager")
	var cur_scene_path: String = get_tree().current_scene.scene_file_path if (get_tree() and get_tree().current_scene) else ""
	if gm and gm.has_method("ensure_scene_checkpoint_state") and not cur_scene_path.is_empty():
		gm.ensure_scene_checkpoint_state(cur_scene_path)
	if gm and gm.has_method("get_checkpoint_for_scene") and not cur_scene_path.is_empty():
		var cp_pos: Vector2 = gm.get_checkpoint_for_scene(cur_scene_path)
		if cp_pos != Vector2.ZERO:
			global_position = cp_pos
			_last_safe_ground_pos = cp_pos

	if animated_sprite:
		animated_sprite.visible = true
	call_deferred("_find_pinchos_layers")
	# Ajustar velocidad de salto para alcanzar como máximo 15 píxeles de altura
	if max_jump_height > 0.0 and gravity > 0.0:
		jump_velocity = -sqrt(2.0 * gravity * max_jump_height)

	# 1. Configurar cuchillo
	# Si ya existe un nodo cuchillo instanciado en el editor, usarlo; si no, instanciarlo
	_knife_node = get_node_or_null("cuchillo")
	if not _knife_node:
		_knife_node = get_node_or_null("Knife")
	if not _knife_node:
		_knife_node = knife_scene.instantiate()
		_knife_node.name = "cuchillo"
		add_child(_knife_node)

	_knife_node.visible = true
	_knife_node.position = Vector2(11, -4)

	# 2. Si existía una pistola en el editor bajo Scott, removerla para que deba recogerse
	var editor_pistol = get_node_or_null("pistola")
	if editor_pistol:
		editor_pistol.queue_free()

	_current_weapon = "knife"
	_update_weapon_input_state()
	add_to_group("player")

	# Restaurar inventario persistido desde GameManager si existe
	if gm and gm.has_method("get_player_inventory"):
		var inv: Dictionary = gm.get_player_inventory()
		if inv.get("has_pistol", false) or inv.get("pending_ammo", 0) > 0:
			restore_inventory_data(inv)

	# Lógica por nivel:
	# - Lab: inicia sin pistola y sin balas (conservando monedas)
	# - Morgue o Núcleo: inicia con pistola (como si hubiera recogido el pickup)
	if cur_scene_path.is_empty() and is_inside_tree() and get_tree() and get_tree().current_scene:
		cur_scene_path = get_tree().current_scene.scene_file_path
	var is_lab_scene: bool = cur_scene_path.ends_with("5_tutorial.tscn") or cur_scene_path.ends_with("tutorial.tscn")
	var is_morgue_or_nucleo_scene: bool = cur_scene_path.ends_with("3_morgue.tscn") or cur_scene_path.ends_with("2_nucleo.tscn")

	if is_lab_scene:
		_has_pistol = false
		_pending_ammo = 0
		if _pistol_node and is_instance_valid(_pistol_node):
			_pistol_node.queue_free()
			_pistol_node = null
		_current_weapon = "knife"
		_equip_knife()
		if gm and gm.has_method("reset_lab_inventory"):
			gm.reset_lab_inventory()
	elif is_morgue_or_nucleo_scene:
		if not _has_pistol:
			pickup_weapon("pistol")
			var gun_body = _pistol_node.get_node_or_null("CharacterBody2D") if _pistol_node else null
			if gun_body:
				if gun_body.ammo_in_mag <= 0 and gun_body.ammo_reserve <= 0:
					gun_body.ammo_in_mag = 6
					gun_body.ammo_reserve = 12
			if gm and gm.has_method("save_player_inventory"):
				gm.save_player_inventory(get_inventory_data())

	# 3. Asegurar que exista un HUD en cualquier escena donde se use a Scott
	if auto_spawn_hud:
		call_deferred("_ensure_player_hud")

	call_deferred("_find_ladder_layers")

func _find_pinchos_layers() -> void:
	_pinchos_layers.clear()
	if not is_inside_tree() or not get_tree():
		return
	var root_node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	if not root_node:
		return

	# 1. Buscar en grupos de peligro ("pinchos", "acido", "hazards")
	for gname in ["pinchos", "acido", "ácido", "hazards"]:
		for node in get_tree().get_nodes_in_group(gname):
			if node is TileMapLayer and not _pinchos_layers.has(node):
				_pinchos_layers.append(node)

	# 2. Buscar por nombre ("pinchos", "spikes", "acido", "ácido", "acid")
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var curr = stack.pop_back()
		if curr is TileMapLayer:
			var cname = curr.name.to_lower()
			if cname == "pinchos" or cname.begins_with("pinchos") or cname.begins_with("spikes") or cname == "acido" or cname.begins_with("acido") or cname == "ácido" or cname.begins_with("ácido") or cname.begins_with("acid"):
				if not _pinchos_layers.has(curr):
					_pinchos_layers.append(curr)
		for child in curr.get_children():
			stack.append(child)

func _is_touching_pinchos() -> bool:
	if _pinchos_layers.is_empty():
		_find_pinchos_layers()
	if _pinchos_layers.is_empty():
		return false

	var test_points: Array[Vector2] = [
		global_position + Vector2(0, 8),
		global_position + Vector2(-6, 8),
		global_position + Vector2(6, 8),
		global_position + Vector2(0, -6),
		global_position + Vector2(-6, -6),
		global_position + Vector2(6, -6)
	]

	for layer in _pinchos_layers:
		if not is_instance_valid(layer) or not layer.is_visible_in_tree():
			continue
		for pt in test_points:
			var local_pos = layer.to_local(pt)
			var map_pos = layer.local_to_map(local_pos)
			if layer.get_cell_source_id(map_pos) != -1:
				return true
	return false

func _handle_pinchos_hit() -> void:
	if is_dead or is_invulnerable:
		return
	current_health -= 2
	current_health = max(current_health, 0)
	print("Scott tocó pinchos! Vida actual: ", current_health, "/", max_health)

	if current_health <= 0:
		die()
		return

	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_player_hit"):
		gm.play_sfx_player_hit()

	# Invulnerabilidad y parpadeo visual sin animación de hit
	is_invulnerable = true
	_invuln_timer = INVULN_DURATION

	# Teletransportar a la última plataforma segura
	velocity = Vector2.ZERO
	if _last_safe_ground_pos != Vector2.ZERO:
		global_position = _last_safe_ground_pos
	velocity.y = -60.0

func _ensure_player_hud() -> void:
	if not is_inside_tree() or not get_tree():
		return
	var existing = get_tree().get_first_node_in_group("player_hud")
	if not existing and get_tree().current_scene:
		existing = get_tree().current_scene.find_child("PlayerHUD", true, false)
	if not existing and get_tree().current_scene:
		var hud_scene = load("res://scenes/player_hud.tscn") as PackedScene
		if hud_scene:
			var hud_inst = hud_scene.instantiate()
			get_tree().current_scene.add_child(hud_inst)

func _find_ladder_layers() -> Array[TileMapLayer]:
	if not _ladder_layers.is_empty():
		var all_valid := true
		for l in _ladder_layers:
			if not is_instance_valid(l):
				all_valid = false
				break
		if all_valid:
			return _ladder_layers

	_ladder_layers.clear()
	if not is_inside_tree() or not get_tree():
		return _ladder_layers

	var root_node = get_tree().current_scene if get_tree().current_scene else get_tree().root
	if not root_node:
		return _ladder_layers

	# 1. Buscar nodos en grupo "escaleras"
	for node in get_tree().get_nodes_in_group("escaleras"):
		if node is TileMapLayer and not _ladder_layers.has(node):
			_ladder_layers.append(node)

	# 2. Buscar recursivamente por nombre ("escaleras", "escaleras 1", "escaleras 2", etc.)
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var curr = stack.pop_back()
		if curr is TileMapLayer:
			var cname = curr.name.to_lower()
			if cname == "escaleras" or cname.begins_with("escaleras") or cname.begins_with("ladder"):
				if not _ladder_layers.has(curr):
					_ladder_layers.append(curr)
		for child in curr.get_children():
			stack.append(child)

	if not _ladder_layers.is_empty():
		_ladder_layer = _ladder_layers[0]
	else:
		_ladder_layer = null

	return _ladder_layers

func _find_ladder_layer() -> void:
	_find_ladder_layers()

func refresh_ladders() -> void:
	_ladder_layers.clear()
	_find_ladder_layers()

func _is_on_ladder() -> bool:
	if _ladder_layers.is_empty():
		_find_ladder_layers()
	if _ladder_layers.is_empty():
		return false

	var test_points: Array[Vector2] = [
		global_position + Vector2(0, -7.5),
		global_position + Vector2(0, 5.0),
		global_position + Vector2(0, -20.0)
	]
	for layer in _ladder_layers:
		if not is_instance_valid(layer) or not layer.is_visible_in_tree():
			continue
		for pt in test_points:
			var local_pt: Vector2 = layer.to_local(pt)
			var cell: Vector2i = layer.local_to_map(local_pt)
			if layer.get_cell_source_id(cell) != -1:
				return true
	return false

func _physics_process(delta: float) -> void:
	if _jump_sfx_timer > 0.0:
		_jump_sfx_timer -= delta

	if is_dead:
		velocity = Vector2.ZERO
		if animated_sprite and animated_sprite.animation != "death":
			animated_sprite.play("death")
		return

	var on_ladder: bool = _is_on_ladder()

	if on_ladder:
		# En la escalera: altura congelada por defecto, sin gravedad
		velocity.y = 0.0

		if input_enabled and not modal_open and not is_dead:
			var climb_up: bool = Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_SPACE) or Input.is_action_pressed("jump")
			var climb_down: bool = Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)

			if climb_up:
				velocity.y = -climb_speed
			elif climb_down:
				velocity.y = climb_speed
	else:
		# Gravedad normal
		if not is_on_floor():
			velocity.y += gravity * delta

		# Salto (hasta 15 píxeles)
		if input_enabled and not modal_open and not is_dead:
			var jump_input: bool = Input.is_action_just_pressed("jump") or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
			if jump_input and is_on_floor() and _jump_sfx_timer <= 0.0:
				velocity.y = jump_velocity
				_jump_sfx_timer = 0.2
				var gm = get_node_or_null("/root/GameManager")
				if gm and gm.has_method("play_sfx_player_jump"):
					gm.play_sfx_player_jump()

	var direction: float = 0.0
	if input_enabled and not modal_open:
		direction = Input.get_axis("move_left", "move_right")
	
	# ─── Orientación basada en el mouse ──────────────────────────────────
	var mouse_global: Vector2 = get_global_mouse_position()
	var looking_left: bool = mouse_global.x < global_position.x
	
	animated_sprite.flip_h = looking_left
	
	# ─── Posicionar arma actual ──────────────────────────────────────────
	_update_weapon_position(mouse_global, looking_left)
	
	# ─── Cámara con offset suave hacia el mouse y screenshake ────────────
	if camara:
		var base_offset: Vector2 = Vector2.ZERO
		if modal_open:
			base_offset = camara.offset.lerp(Vector2.ZERO, cam_smooth * delta)
		else:
			var diff: Vector2 = mouse_global - global_position
			var target_offset: Vector2 = diff.normalized() * minf(diff.length(), cam_offset_max)
			base_offset = camara.offset.lerp(target_offset, cam_smooth * delta)

		if _shake_timer > 0.0:
			_shake_timer -= delta
			var progress = _shake_timer / maxf(_shake_duration, 0.001)
			var cur_intensity = _shake_intensity * progress
			var shake_offset = Vector2(
				randf_range(-cur_intensity, cur_intensity),
				randf_range(-cur_intensity, cur_intensity)
			)
			camara.offset = base_offset + shake_offset
		else:
			camara.offset = base_offset
	
	# Velocidad de movimiento: 1.5x más rápido al moverse hacia el mouse (animación run)
	var is_moving_backward: bool = (looking_left and direction > 0.0) or (not looking_left and direction < 0.0)
	var current_move_speed: float = speed * 1.5 if (direction != 0.0 and not is_moving_backward) else speed

	# Animaciones
	if _hit_timer > 0.0:
		_hit_timer -= delta
		if animated_sprite:
			if animated_sprite.animation != "hit":
				animated_sprite.play("hit")
			animated_sprite.visible = true
	else:
		if on_ladder:
			var climbing: bool = Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
			if climbing and absf(velocity.y) > 0.1:
				animated_sprite.play("climb")
			else:
				animated_sprite.play("idle")
		elif is_on_floor():
			if direction == 0.0:
				animated_sprite.play("idle")
			else:
				if is_moving_backward:
					animated_sprite.play("backwards")
				else:
					animated_sprite.play("run")
		else:
			animated_sprite.play("jump")
	
	# Parpadeo visual durante invulnerabilidad (solo cuando termina la animación hit)
	if _invuln_timer > 0.0:
		_invuln_timer -= delta
		if animated_sprite and _hit_timer <= 0.0:
			animated_sprite.visible = (int(_invuln_timer * 14.0) % 2 == 0)
		if _invuln_timer <= 0.0:
			is_invulnerable = false
			if animated_sprite:
				animated_sprite.visible = true

	# Movimiento (con knockback)
	if _knockback_timer > 0.0:
		_knockback_timer -= delta
		velocity.x = move_toward(velocity.x, 0, 450.0 * delta)
	elif direction:
		velocity.x = direction * current_move_speed
	else:
		velocity.x = move_toward(velocity.x, 0, current_move_speed)

	move_and_slide()
	
	# ─── Step-up automático ──────────────────────────────────────────────
	if is_on_floor() and direction != 0 and get_slide_collision_count() > 0:
		for i in get_slide_collision_count():
			var col = get_slide_collision(i)
			var normal = col.get_normal()
			if abs(normal.x) > 0.7:
				var saved_pos = global_position
				global_position.y -= step_height
				move_and_slide()
				if get_slide_collision_count() > 0:
					var still_blocked = false
					for j in get_slide_collision_count():
						var c2 = get_slide_collision(j)
						if abs(c2.get_normal().x) > 0.7:
							still_blocked = true
							break
					if still_blocked:
						global_position = saved_pos
				break

	# ─── Mecánica de Pinchos y Plataforma Segura ─────────────────────────
	if not is_dead:
		if _is_touching_pinchos():
			_handle_pinchos_hit()
		elif is_on_floor() and not on_ladder and _knockback_timer <= 0.0:
			_last_safe_ground_pos = global_position

# ─── Input para cambio de arma con la rueda del mouse ─────────────────────────
func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or modal_open:
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _has_pistol:
				_switch_weapon()

func _switch_weapon() -> void:
	if _current_weapon == "knife":
		_equip_pistol()
	else:
		_equip_knife()

func _equip_knife() -> void:
	_current_weapon = "knife"
	if _knife_node and is_instance_valid(_knife_node):
		_knife_node.visible = true
	if _pistol_node and is_instance_valid(_pistol_node):
		_pistol_node.visible = false
		var gb = _pistol_node.get_node_or_null("CharacterBody2D")
		if gb:
			gb.visible = false
	_update_weapon_input_state()

func _equip_pistol() -> void:
	_current_weapon = "pistol"
	if _knife_node and is_instance_valid(_knife_node):
		_knife_node.visible = false
	if _pistol_node and is_instance_valid(_pistol_node):
		_pistol_node.visible = true
		var gb = _pistol_node.get_node_or_null("CharacterBody2D")
		if gb:
			gb.visible = true
	_update_weapon_input_state()

func _update_weapon_input_state() -> void:
	var can_act = input_enabled and not modal_open and not is_dead
	if _knife_node and is_instance_valid(_knife_node):
		var knife_active = can_act and (_current_weapon == "knife")
		_knife_node.set_process_unhandled_input(knife_active)
		_knife_node.set_process_input(knife_active)
		_knife_node.visible = (_current_weapon == "knife")
	if _pistol_node and is_instance_valid(_pistol_node):
		var pistol_active = can_act and (_current_weapon == "pistol")
		_pistol_node.set_process_unhandled_input(pistol_active)
		_pistol_node.set_process_input(pistol_active)
		_pistol_node.visible = (_current_weapon == "pistol")
		var gb = _pistol_node.get_node_or_null("CharacterBody2D")
		if gb:
			gb.set_process_unhandled_input(pistol_active)
			gb.set_process_input(pistol_active)
			gb.visible = (_current_weapon == "pistol")

# ─── Posicionar y orientar armas ─────────────────────────────────────────────
func _update_weapon_position(mouse_global: Vector2, looking_left: bool) -> void:
	# Cuchillo: pegado al brazo de Scott, se voltea según hacia dónde mira, NO sigue el ángulo del mouse
	if _knife_node and is_instance_valid(_knife_node):
		if looking_left:
			_knife_node.position = Vector2(-11, -4)
			_knife_node.scale = Vector2(-1, 1)
		else:
			_knife_node.position = Vector2(11, -4)
			_knife_node.scale = Vector2(1, 1)
		_knife_node.rotation = 0.0

	# Pistola: apunta hacia enfrente en 7 posiciones discretas (arco de 180° hacia enfrente sin autoapuntarse)
	if _pistol_node and is_instance_valid(_pistol_node):
		if looking_left:
			_pistol_node.position = Vector2(-12, -4)
		else:
			_pistol_node.position = Vector2(12, -4)

		var gun_body = _pistol_node.get_node_or_null("CharacterBody2D")
		if gun_body:
			var facing_sign: float = -1.0 if looking_left else 1.0
			var diff: Vector2 = mouse_global - gun_body.global_position
			var rel_angle: float = atan2(diff.y, diff.x * facing_sign)

			# Limitar a los 180° hacia enfrente (-90° a +90° respecto al frente)
			var clamped_rel: float = clampf(rel_angle, -PI / 2.0, PI / 2.0)

			# Discretizar en exactamente 7 puntos angulares (pasos de 30° / PI/6)
			var step_angle: float = PI / 6.0
			var k: int = clampi(roundi((clamped_rel - (-PI / 2.0)) / step_angle), 0, 6)
			var snapped_rel: float = -PI / 2.0 + k * step_angle

			if looking_left:
				gun_body.rotation = atan2(sin(snapped_rel), -cos(snapped_rel))
			else:
				gun_body.rotation = snapped_rel

			var gun_sprite = gun_body.get_node_or_null("Sprite2D")
			if gun_sprite:
				gun_sprite.flip_v = looking_left
				var shadow = gun_sprite.get_node_or_null("Shadow")
				if shadow and shadow is Sprite2D:
					shadow.flip_v = looking_left
					shadow.position.y = -1.0 if looking_left else 1.0

			var fire_sprite = gun_body.get_node_or_null("fire")
			if fire_sprite:
				fire_sprite.position.y = 3.0 if looking_left else -3.0
				fire_sprite.flip_v = looking_left

			var spawn_node = gun_body.get_node_or_null("Node2D")
			if spawn_node:
				spawn_node.position = Vector2(9.0, 3.0 if looking_left else -3.0)

# ─── Manejadores de inventario y recogibles ──────────────────────────────────
func get_inventory_data() -> Dictionary:
	var in_mag: int = 6
	var reserve: int = 12
	if _pistol_node and is_instance_valid(_pistol_node):
		var gb = _pistol_node.get_node_or_null("CharacterBody2D")
		if gb:
			in_mag = gb.ammo_in_mag
			reserve = gb.ammo_reserve
	return {
		"has_pistol": _has_pistol,
		"current_weapon": _current_weapon,
		"pistol_ammo_in_mag": in_mag,
		"pistol_ammo_reserve": reserve,
		"pending_ammo": _pending_ammo
	}

func restore_inventory_data(data: Dictionary) -> void:
	if data.is_empty():
		return
	_has_pistol = data.get("has_pistol", false)
	_pending_ammo = data.get("pending_ammo", 0)
	var saved_weapon: String = data.get("current_weapon", "knife")

	if _has_pistol:
		if not _pistol_node or not is_instance_valid(_pistol_node):
			_pistol_node = pistol_scene.instantiate()
			_pistol_node.name = "pistola"
			add_child(_pistol_node)
		
		var gb = _pistol_node.get_node_or_null("CharacterBody2D")
		if gb:
			gb.ammo_in_mag = data.get("pistol_ammo_in_mag", 6)
			gb.ammo_reserve = data.get("pistol_ammo_reserve", 12)
		
		if saved_weapon == "pistol":
			_equip_pistol()
		else:
			_equip_knife()
	else:
		_equip_knife()

func pickup_weapon(weapon_name: String) -> void:
	if weapon_name == "pistol":
		if not _has_pistol:
			_has_pistol = true
			if not _pistol_node or not is_instance_valid(_pistol_node):
				_pistol_node = pistol_scene.instantiate()
				_pistol_node.name = "pistola"
				add_child(_pistol_node)

			# Transferir balas acumuladas si las hubiera
			var gun_body = _pistol_node.get_node_or_null("CharacterBody2D")
			if gun_body and _pending_ammo > 0:
				gun_body.add_ammo(_pending_ammo)
				_pending_ammo = 0

			# Equipar automáticamente la pistola al recogerla
			_equip_pistol()
		else:
			# Si ya se tenía la pistola, sumar munición a la reserva
			pickup_ammo(6)

func pickup_ammo(amount: int) -> void:
	if _pistol_node and is_instance_valid(_pistol_node):
		var gun_body = _pistol_node.get_node_or_null("CharacterBody2D")
		if gun_body and gun_body.has_method("add_ammo"):
			gun_body.add_ammo(amount)
	else:
		_pending_ammo += amount

func pickup_coin(amount: int = 1) -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm:
		if gm.has_method("play_sfx_coin_collect"):
			gm.play_sfx_coin_collect()
		gm.add_common_coins(amount)

func get_current_weapon() -> String:
	return _current_weapon

func get_ammo_info() -> Dictionary:
	if _current_weapon == "knife":
		return {
			"weapon": "knife",
			"is_melee": true,
			"in_mag": -1,
			"reserve": -1
		}
	else:
		var in_mag: int = 0
		var reserve: int = _pending_ammo
		if _pistol_node and is_instance_valid(_pistol_node):
			var gun_body = _pistol_node.get_node_or_null("CharacterBody2D")
			if gun_body:
				in_mag = gun_body.ammo_in_mag
				reserve = gun_body.ammo_reserve
		return {
			"weapon": "pistol",
			"is_melee": false,
			"in_mag": in_mag,
			"reserve": reserve
		}
