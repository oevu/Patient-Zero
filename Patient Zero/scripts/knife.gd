extends Node2D

const COOLDOWN := 0.35
const ATTACK_RANGE := 22.0 # Alcance acorde al sprite de 16px y a la estocada visual
const ATTACK_HEIGHT := 26.0

var cooldown_timer := 0.0
var _is_attacking := false
var _attack_tween: Tween = null

@onready var sprite: Sprite2D = $Sprite2D

func _physics_process(delta: float) -> void:
	if cooldown_timer > 0.0:
		cooldown_timer -= delta
	else:
		_is_attacking = false

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var player = get_parent()
	if player:
		if "is_dead" in player and player.is_dead:
			return
		if "input_enabled" in player and not player.input_enabled:
			return
		if "modal_open" in player and player.modal_open:
			return
		if player.has_method("get_current_weapon") and player.get_current_weapon() != "knife":
			return

	# Ataque cuerpo a cuerpo con click izquierdo
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var mouse_pos: Vector2 = get_global_mouse_position()
		var alt_pos: Vector2 = event.global_position if (event is InputEventMouse and event.global_position != Vector2.ZERO) else mouse_pos
		if _is_hovering_interactable(mouse_pos) or _is_hovering_interactable(alt_pos):
			return
		attack()

func _is_hovering_interactable(mouse_global: Vector2) -> bool:
	if not is_inside_tree() or not get_tree():
		return false
	# Elevadores
	for elevator in get_tree().get_nodes_in_group("elevators"):
		if is_instance_valid(elevator) and elevator.has_method("is_hovering_button"):
			if elevator.is_hovering_button(mouse_global):
				return true
	# Numpad
	if get_tree().current_scene:
		var numpad = get_tree().current_scene.find_child("numpad", true, false)
		if is_instance_valid(numpad) and numpad is Sprite2D:
			var local_np: Vector2 = numpad.to_local(mouse_global)
			if Rect2(-12, -12, 24, 24).has_point(local_np):
				return true
	# Puzzles
	for puzzle in get_tree().get_nodes_in_group("puzzles"):
		if is_instance_valid(puzzle) and puzzle.has_method("is_hovering_puzzle"):
			if puzzle.is_hovering_puzzle(mouse_global):
				return true
	# Salida
	if get_tree().current_scene:
		var salida = get_tree().current_scene.find_child("Salida", true, false)
		if not salida:
			salida = get_tree().current_scene.find_child("salida", true, false)
		if is_instance_valid(salida) and salida is Sprite2D:
			var local_salida: Vector2 = salida.to_local(mouse_global)
			var base_size: Vector2 = salida.region_rect.size if salida.region_enabled else Vector2(24, 32)
			if Rect2(-base_size / 2.0 - Vector2(4, 4), base_size + Vector2(8, 8)).has_point(local_salida):
				return true
	return false

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if not is_visible_in_tree() and sprite:
			if _attack_tween and _attack_tween.is_valid():
				_attack_tween.kill()
			sprite.position = Vector2.ZERO
			sprite.rotation = 0.0
			_is_attacking = false

func attack() -> void:
	if cooldown_timer > 0.0 or _is_attacking:
		return
	cooldown_timer = COOLDOWN
	_is_attacking = true
	
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_knife_attack"):
		gm.play_sfx_knife_attack()

	if not sprite:
		sprite = get_node_or_null("Sprite2D")

	# Animación de pinchazo (estocada recta hacia enfrente girando la punta hacia el frente de forma suave)
	if sprite:
		if _attack_tween and _attack_tween.is_valid():
			_attack_tween.kill()
		sprite.position = Vector2.ZERO
		sprite.rotation = 0.0

		_attack_tween = create_tween()
		# 1. Estocada hacia enfrente con rotación suave de la punta hacia el frente
		_attack_tween.tween_property(sprite, "position", Vector2(11, 0), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_attack_tween.parallel().tween_property(sprite, "rotation", deg_to_rad(32), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		
		# 2. Breve pausa en la extensión máxima
		_attack_tween.tween_interval(0.04)
		
		# 3. Retracción suave a la postura inicial
		_attack_tween.tween_property(sprite, "position", Vector2.ZERO, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		_attack_tween.parallel().tween_property(sprite, "rotation", 0.0, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		_attack_tween.tween_callback(_on_attack_finished)
	else:
		_on_attack_finished()
	
	_hit_enemies()

func _on_attack_finished() -> void:
	_is_attacking = false
	if sprite:
		sprite.position = Vector2.ZERO
		sprite.rotation = 0.0

func _hit_enemies() -> void:
	if not is_inside_tree() or not get_tree():
		return
	var player = get_parent()
	if not player:
		return

	# Dirección a la que mira el jugador (1 derecha, -1 izquierda)
	var facing_dir: float = 1.0 if scale.x > 0 else -1.0

	var candidates: Array = []
	for n in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(n) and not candidates.has(n):
			candidates.append(n)
	for n in get_tree().get_nodes_in_group("destructibles"):
		if is_instance_valid(n) and not candidates.has(n):
			candidates.append(n)

	for target in candidates:
		if not is_instance_valid(target):
			continue
		if target.has_method("die"):
			if _can_hit_node(player.global_position, target, facing_dir):
				target.die()

func _can_hit_node(player_pos: Vector2, target: Node2D, facing_dir: float) -> bool:
	var hit_pos: Vector2 = target.global_position
	var col_shape: CollisionShape2D = target.get_node_or_null("hitbox")
	if not col_shape:
		col_shape = target.get_node_or_null("CollisionShape2D")
	if not col_shape and target.has_node("HitboxArea/CollisionShape2D"):
		col_shape = target.get_node_or_null("HitboxArea/CollisionShape2D")
	if col_shape and col_shape.shape is RectangleShape2D:
		var rect: RectangleShape2D = col_shape.shape as RectangleShape2D
		var half_size: Vector2 = (rect.size * target.global_scale.abs()) / 2.0
		var center: Vector2 = col_shape.global_position
		hit_pos.x = clampf(player_pos.x, center.x - half_size.x, center.x + half_size.x)
		hit_pos.y = clampf(player_pos.y, center.y - half_size.y, center.y + half_size.y)

	var diff_x: float = hit_pos.x - player_pos.x
	var diff_y: float = absf(hit_pos.y - player_pos.y)
	if diff_y > ATTACK_HEIGHT:
		return false
	if absf(diff_x) > ATTACK_RANGE:
		return false
	# Permitir golpe si está en la dirección hacia la que mira o muy cerca del jugador
	return signf(diff_x) == facing_dir or absf(diff_x) < 12.0
