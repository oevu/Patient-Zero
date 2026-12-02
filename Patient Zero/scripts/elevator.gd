extends StaticBody2D

signal floor_reached(floor_number: int)
signal movement_started(direction: int, target_floor: int)
signal floor_unlocked(elevator_node: StaticBody2D)

# ─── Configuración exportada ──────────────────────────────────────────────────
@export_group("Pisos y Movimiento")
@export var total_floors: int = 5              # Cantidad total de pisos (0 .. total_floors - 1)
@export var move_distance: float = 409.0        # Píxeles por piso en modo uniforme
@export var floor_distances: Array[float] = [] # Píxeles por piso variable [piso 0->1, piso 1->2, ...]
@export var move_speed: float = 40.0           # Píxeles por segundo (más lento que la gravedad)

@export_group("Bloqueo")
@export var locked_floor: int = 2              # Piso a partir del cual está bloqueado (-1 para ninguno)
@export var is_locked: bool = true             # Estado de bloqueo (desbloqueado por código del numpad)
@export var unlock_puzzle_path: NodePath = ""    # Ruta opcional al puzzle o disparador que lo desbloquea

# ─── Nodos ───────────────────────────────────────────────────────────────────
@onready var btn_up       : Sprite2D         = $up
@onready var btn_down     : Sprite2D         = $down
@onready var wall_left    : CollisionShape2D = $wall_left
@onready var wall_right   : CollisionShape2D = $wall_right
@onready var detector     : Area2D           = $player_detector

# ─── Estado interno ──────────────────────────────────────────────────────────
var _is_moving: bool = false
var _player_inside: bool = false
var _move_target_y: float = 0.0
var _move_dir: float = 0.0  # -1.0 subiendo, +1.0 bajando
var _initial_y: float = 0.0
var _floor_cooldown_active: bool = false
var _cooldown_tween: Tween = null

func _ready() -> void:
	_initial_y = position.y
	add_to_group("elevators")
	if not detector.body_entered.is_connected(_on_player_entered):
		detector.body_entered.connect(_on_player_entered)
	if not detector.body_exited.is_connected(_on_player_exited):
		detector.body_exited.connect(_on_player_exited)
	
	_auto_detect_level_config()
	call_deferred("_setup_puzzle_connection")

func _is_nucleo_level() -> bool:
	if not is_inside_tree():
		return false
	var cur_scene: Node = get_tree().current_scene if get_tree() else null
	var scene_path: String = cur_scene.scene_file_path if cur_scene else ""
	if scene_path.ends_with("2_nucleo.tscn"):
		return true
	if cur_scene and cur_scene.name == "Game":
		if (cur_scene.get_node_or_null("bloqueos/bloqueo piso 1") or cur_scene.get_node_or_null("bloqueos/bloqueo 1") or cur_scene.get_node_or_null("bloqueos/bloqueo 2")) and not cur_scene.get_node_or_null("interactuables/numpad"):
			return true
	return false

func _auto_detect_level_config() -> void:
	if not is_inside_tree():
		return
	if _is_nucleo_level():
		if floor_distances.is_empty() or floor_distances == [270.0, 272.0, 304.0] or floor_distances == [288.0, 272.0, 304.0]:
			floor_distances = [288.0, 288.0, 304.0]
		total_floors = 4
		is_locked = false
	else:
		# Tutorial: Piso 0 (-260) -> Piso 1 (-669, subida 1 de 409px) -> Piso 2 (-1021, subida 2 de 352px adecuada)
		if floor_distances.is_empty() or floor_distances == [409.0, 409.0] or floor_distances == [409.0, 375.0]:
			floor_distances = [409.0, 352.0]
		total_floors = 3

func _setup_puzzle_connection() -> void:
	if _is_nucleo_level():
		return
	var puzzle_node: Node = null
	if not unlock_puzzle_path.is_empty():
		puzzle_node = get_node_or_null(unlock_puzzle_path)
	elif is_inside_tree() and get_tree() and get_tree().current_scene:
		puzzle_node = get_tree().current_scene.get_node_or_null("interactuables/SlidePuzzle")
		if not puzzle_node:
			puzzle_node = get_tree().get_first_node_in_group("puzzles")
	
	if puzzle_node and puzzle_node.has_signal("puzzle_solved"):
		if not puzzle_node.puzzle_solved.is_connected(unlock_floor):
			puzzle_node.puzzle_solved.connect(unlock_floor)

func _on_player_entered(_body: Node2D) -> void:
	_player_inside = true

func _on_player_exited(_body: Node2D) -> void:
	if not _is_moving:
		_player_inside = false

# ─── Consultas de estado y pisos ─────────────────────────────────────────────
func get_total_floors() -> int:
	if floor_distances.size() > 0:
		return floor_distances.size() + 1
	return total_floors

func get_floor_y(floor_idx: int) -> float:
	if floor_distances.size() > 0:
		var target_y: float = _initial_y
		var count: int = mini(floor_idx, floor_distances.size())
		for i in range(count):
			target_y -= floor_distances[i]
		return target_y
	return _initial_y - float(floor_idx) * move_distance

func get_current_floor() -> int:
	if floor_distances.size() > 0:
		var closest_floor: int = 0
		var min_dist: float = INF
		var tot: int = get_total_floors()
		for i in range(tot):
			var fy: float = get_floor_y(i)
			var dist: float = absf(position.y - fy)
			if dist < min_dist:
				min_dist = dist
				closest_floor = i
		return closest_floor
	if move_distance <= 0.0:
		return 0
	return int(round((_initial_y - position.y) / move_distance))

func is_hovering_button(mouse_global: Vector2) -> bool:
	return _click_on_sprite(btn_up, mouse_global) or _click_on_sprite(btn_down, mouse_global)

# ─── Validación de movimiento hacia arriba y abajo ───────────────────────────
func can_move_up() -> bool:
	if _is_moving or not _player_inside or _floor_cooldown_active:
		return false
	var cur_floor: int = get_current_floor()
	var next_floor: int = cur_floor + 1
	if next_floor >= get_total_floors():
		return false

	# Nivel 2 / Núcleo
	if _is_nucleo_level():
		return _check_nucleo_can_move_up(cur_floor, next_floor)

	# Nivel tutorial (con numpad y slide puzzle)
	if is_locked:
		return false

	# Para subir al piso final (piso 2, hacia Salida) se requiere haber resuelto el SlidePuzzle
	if next_floor == 2 or next_floor == locked_floor:
		if not _check_puzzle_is_solved():
			return false

	return true

func _check_nucleo_can_move_up(_cur_floor: int, next_floor: int) -> bool:
	var gm: Node = get_node_or_null("/root/GameManager")

	# Piso 1 bloqueado hasta recoger la primer moneda de este nivel y matar a los 2 zombis de ese piso
	if next_floor == 1:
		var coin1: Node = _get_scene_node("recogibles/pickup_common_coin")
		var z1: Node = _get_scene_node("zombi")
		var z2: Node = _get_scene_node("zombi2")
		
		var coin1_taken: bool = false
		if gm and ("nucleo_coin_1_collected" in gm) and gm.nucleo_coin_1_collected:
			coin1_taken = true
		elif _is_coin_collected(coin1):
			coin1_taken = true

		if not coin1_taken:
			return false
		if not _is_target_dead(z1):
			return false
		if not _is_target_dead(z2):
			return false
		return true

	# Piso 2 y 3: al matar al tercer zombi y recoger la segunda moneda de este nivel dejará subir dos pisos
	if next_floor == 2 or next_floor == 3:
		var coin2: Node = _get_scene_node("recogibles/pickup_common_coin2")
		var z3: Node = _get_scene_node("Zombi3")
		if not z3:
			z3 = _get_scene_node("zombi3")
		
		var coin2_taken: bool = false
		if gm and ("nucleo_coin_2_collected" in gm) and gm.nucleo_coin_2_collected:
			coin2_taken = true
		elif _is_coin_collected(coin2):
			coin2_taken = true

		if not coin2_taken:
			return false
		if not _is_target_dead(z3):
			return false
		return true

	return true

func can_move_down() -> bool:
	if _is_moving or not _player_inside:
		return false
	var prev_floor: int = get_current_floor() - 1
	if prev_floor < 0 or position.y >= _initial_y - 0.1:
		return false
	return true

# ─── Búsqueda e inspección de nodos de la escena ─────────────────────────────
func _get_scene_node(node_path: String) -> Node:
	if is_inside_tree() and get_tree().current_scene:
		var n: Node = get_tree().current_scene.get_node_or_null(node_path)
		if n:
			return n
	if owner:
		var n_owner: Node = owner.get_node_or_null(node_path)
		if n_owner:
			return n_owner
	var root: Node = get_parent()
	while root and root.get_parent() and root.get_parent() != get_tree().root:
		root = root.get_parent()
	if root:
		return root.get_node_or_null(node_path)
	return null

func _is_target_dead(node: Node) -> bool:
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return true
	if "_dying" in node and node._dying:
		return true
	return false

func _is_coin_collected(node: Node) -> bool:
	if not node:
		return false
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return true
	return false

func _check_puzzle_is_solved() -> bool:
	var puzzle_node: Node = null
	if not unlock_puzzle_path.is_empty():
		puzzle_node = get_node_or_null(unlock_puzzle_path)
	elif is_inside_tree() and get_tree() and get_tree().current_scene:
		puzzle_node = get_tree().current_scene.get_node_or_null("interactuables/SlidePuzzle")
		if not puzzle_node:
			puzzle_node = get_tree().get_first_node_in_group("puzzles")
	
	if not puzzle_node:
		return true
	if "is_solved" in puzzle_node:
		return bool(puzzle_node.is_solved)
	return false

# ─── Métodos públicos para controlar el bloqueo ──────────────────────────────
func unlock_floor() -> void:
	is_locked = false
	floor_unlocked.emit(self)

func lock_floor() -> void:
	is_locked = true

# ─── Efecto visual de botón bloqueado ────────────────────────────────────────
func _flash_blocked(btn: Sprite2D) -> void:
	if not btn:
		return
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_cancel"):
		gm.play_sfx_cancel()
	var tw: Tween = create_tween()
	tw.tween_property(btn, "modulate", Color(2.0, 0.2, 0.2, 1.0), 0.1)
	tw.tween_property(btn, "modulate", Color.WHITE, 0.15)

# ─── Input ───────────────────────────────────────────────────────────────────
func _input(event: InputEvent) -> void:
	if _is_moving or not _player_inside:
		return

	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
		var mouse_pos: Vector2 = get_global_mouse_position()
		var alt_pos: Vector2 = event.global_position if (event is InputEventMouse and event.global_position != Vector2.ZERO) else mouse_pos

		if _click_on_sprite(btn_up, mouse_pos) or _click_on_sprite(btn_up, alt_pos):
			get_viewport().set_input_as_handled()
			if can_move_up():
				_start_move_to_floor(get_current_floor() + 1)
			else:
				_flash_blocked(btn_up)
		elif _click_on_sprite(btn_down, mouse_pos) or _click_on_sprite(btn_down, alt_pos):
			get_viewport().set_input_as_handled()
			if can_move_down():
				_start_move_to_floor(get_current_floor() - 1)
			else:
				_flash_blocked(btn_down)

# ─── Helpers ─────────────────────────────────────────────────────────────────
func _click_on_sprite(spr: Sprite2D, mouse_global: Vector2) -> bool:
	if not spr:
		return false
	var local: Vector2 = spr.to_local(mouse_global)
	var size: Vector2 = spr.region_rect.size if spr.region_enabled else spr.texture.get_size()
	return Rect2(-size / 2.0, size).has_point(local)

# ─── Movimiento frame a frame ────────────────────────────────────────────────
func _start_move_to_floor(target_floor: int) -> void:
	var gm: Node = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()

	var target_y: float = get_floor_y(target_floor)
	_is_moving = true
	_move_target_y = target_y
	_move_dir = signf(target_y - position.y)
	
	wall_left.set_deferred("disabled", false)
	wall_right.set_deferred("disabled", false)
	
	var dir_int: int = -1 if _move_dir < 0.0 else 1
	movement_started.emit(dir_int, target_floor)

func _start_move(dist_y: float) -> void:
	if floor_distances.size() > 0:
		var cur_floor: int = get_current_floor()
		var next_fl: int = cur_floor - 1 if dist_y > 0.0 else cur_floor + 1
		_start_move_to_floor(next_fl)
		return

	_is_moving = true
	_move_target_y = position.y + dist_y
	_move_dir = signf(dist_y)
	
	wall_left.set_deferred("disabled", false)
	wall_right.set_deferred("disabled", false)
	
	var dir_int: int = -1 if dist_y < 0.0 else 1
	var target_floor: int = int(round((_initial_y - _move_target_y) / move_distance))
	movement_started.emit(dir_int, target_floor)

func _physics_process(delta: float) -> void:
	if not _is_moving:
		return
	
	var step: float = move_speed * delta * _move_dir
	position.y += step
	
	# Verificar si llegamos al destino
	if (_move_dir > 0.0 and position.y >= _move_target_y) or \
			(_move_dir < 0.0 and position.y <= _move_target_y):
		position.y = _move_target_y
		_is_moving = false
		wall_left.set_deferred("disabled", true)
		wall_right.set_deferred("disabled", true)
		var reached_floor: int = get_current_floor()
		floor_reached.emit(reached_floor)
		
		# Al llegar al segundo nivel (piso 1), parpadear en rojo ambos botones por 4 segundos y luego encender verde subir
		if reached_floor == 1:
			_start_floor_1_arrival_cooldown()

		var gm: Node = get_node_or_null("/root/GameManager")
		if gm:
			if _is_nucleo_level() and reached_floor == get_total_floors() - 1:
				var coins_ok: bool = true
				if "nucleo_coins_collected" in gm:
					coins_ok = (gm.nucleo_coins_collected >= 2)
				if coins_ok and gm.has_method("complete_level"):
					gm.complete_level("nucleo")
			elif not _is_nucleo_level() and reached_floor == get_total_floors() - 1:
				if gm.has_method("complete_level"):
					gm.complete_level("lab")

func _start_floor_1_arrival_cooldown() -> void:
	_floor_cooldown_active = true
	if _cooldown_tween and _cooldown_tween.is_valid():
		_cooldown_tween.kill()

	_cooldown_tween = create_tween()
	# Parpadear en rojo ambos botones durante 4 segundos (8 ciclos de 0.25s)
	for _i in range(8):
		_cooldown_tween.tween_property(btn_up, "modulate", Color(2.0, 0.2, 0.2, 1.0), 0.25)
		_cooldown_tween.parallel().tween_property(btn_down, "modulate", Color(2.0, 0.2, 0.2, 1.0), 0.25)
		_cooldown_tween.tween_property(btn_up, "modulate", Color.WHITE, 0.25)
		_cooldown_tween.parallel().tween_property(btn_down, "modulate", Color.WHITE, 0.25)

	# Después de 4 segundos, se prende de color verde el botón de subir y permite subir
	_cooldown_tween.tween_callback(func():
		_floor_cooldown_active = false
		if is_instance_valid(btn_up):
			btn_up.modulate = Color(0.1, 1.5, 0.2, 1.0)
		if is_instance_valid(btn_down):
			btn_down.modulate = Color.WHITE
	)
