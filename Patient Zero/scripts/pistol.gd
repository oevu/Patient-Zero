extends CharacterBody2D

var bullet_path = preload("res://scenes/bullet.tscn")

const COOLDOWN = 0.5
const MAG_SIZE = 6         # Capacidad del cartucho

var cooldown_timer := 0.0
var ammo_in_mag := 6       # 6 balas en el cartucho
var ammo_reserve := 12     # 12 balas en la recámara/reserva
var _is_reloading := false

@onready var fire_sprite: Sprite2D = get_node_or_null("fire")
var fire_timer: float = 0.0
const FIRE_DURATION: float = 0.2

func _ready() -> void:
	if not fire_sprite:
		fire_sprite = get_node_or_null("fire")
	if fire_sprite:
		fire_sprite.visible = false

func _physics_process(delta):
	if cooldown_timer > 0.0:
		cooldown_timer -= delta
	else:
		_is_reloading = false

	if fire_timer > 0.0:
		fire_timer -= delta
		if fire_timer <= 0.0 and fire_sprite:
			fire_sprite.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return

	# Checar si el jugador tiene los controles bloqueados o si la pistola no es el arma actual
	var player = get_parent().get_parent() if get_parent() else null
	if player:
		if "is_dead" in player and player.is_dead:
			return
		if "input_enabled" in player and not player.input_enabled:
			return
		if "modal_open" in player and player.modal_open:
			return
		if player.has_method("get_current_weapon") and player.get_current_weapon() != "pistol":
			return

	# Disparo con click izquierdo
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var mouse_pos: Vector2 = get_global_mouse_position()
		var alt_pos: Vector2 = event.global_position if (event is InputEventMouse and event.global_position != Vector2.ZERO) else mouse_pos
		if _is_hovering_interactable(mouse_pos) or _is_hovering_interactable(alt_pos):
			return
		fire()
	
	# Recarga manual con tecla R
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			var hud: Node = get_tree().get_first_node_in_group("player_hud") if is_inside_tree() and get_tree() else null
			if hud and "restart_prompt_active" in hud and hud.restart_prompt_active:
				return
			if ammo_in_mag < MAG_SIZE and ammo_reserve > 0:
				_reload()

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

func fire():
	if cooldown_timer > 0.0 or _is_reloading:
		return

	# Si no quedan balas en el cartucho, intentar recargar
	if ammo_in_mag <= 0:
		if ammo_reserve > 0:
			_reload()
		return
	
	cooldown_timer = COOLDOWN
	ammo_in_mag -= 1

	var gm_shot = get_node_or_null("/root/GameManager")
	if gm_shot and gm_shot.has_method("play_sfx_shot"):
		gm_shot.play_sfx_shot()

	fire_timer = FIRE_DURATION
	if not fire_sprite:
		fire_sprite = get_node_or_null("fire")
	if fire_sprite:
		fire_sprite.visible = true

	# La bala va hacia donde apunta el mouse
	var mouse_pos = get_global_mouse_position()
	var spawn_pos = $Node2D.global_position
	var shoot_dir = (mouse_pos - spawn_pos).angle()

	var bullet = bullet_path.instantiate()
	bullet.z_index = 1
	bullet.dir  = shoot_dir
	bullet.pos  = spawn_pos
	bullet.rota = shoot_dir
	get_tree().current_scene.add_child(bullet)

func _reload():
	if ammo_reserve <= 0 or _is_reloading:
		return
	var needed = MAG_SIZE - ammo_in_mag
	if needed <= 0:
		return
	_is_reloading = true

	var gm_reload = get_node_or_null("/root/GameManager")
	if gm_reload and gm_reload.has_method("play_sfx_reload"):
		gm_reload.play_sfx_reload()

	var to_load: int = mini(needed, ammo_reserve)
	ammo_in_mag += to_load
	ammo_reserve -= to_load
	cooldown_timer = 0.8  # Tiempo de recarga

func add_ammo(amount: int) -> void:
	ammo_reserve += amount
	# Si el cartucho estaba vacío, recargar automáticamente
	if ammo_in_mag == 0:
		_reload()

func get_ammo_in_mag() -> int:
	return ammo_in_mag

func get_ammo_reserve() -> int:
	return ammo_reserve
