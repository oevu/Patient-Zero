extends Node2D

# ─── Nodos ──────────────────────────────────────────────────────────────────
@onready var numpad_sprite : Sprite2D = get_node_or_null("interactuables/numpad")
@onready var salida_sprite : Sprite2D = _get_salida_sprite()
@onready var player        : CharacterBody2D = _get_player()
@onready var numpad_hud    : Node2D   = _get_numpad_hud()
@onready var pause_menu    : CanvasLayer = _get_pause_menu()

func _get_salida_sprite() -> Sprite2D:
	var s: Node = get_node_or_null("interactuables/Salida")
	if not s:
		s = get_node_or_null("interactuables/salida")
	if not s:
		s = find_child("Salida", true, false)
	if not s:
		s = find_child("salida", true, false)
	return s as Sprite2D

func _get_player() -> CharacterBody2D:
	if has_node("Scott"):
		return get_node("Scott") as CharacterBody2D
	if has_node("Player"):
		return get_node("Player") as CharacterBody2D
	return get_tree().get_first_node_in_group("player") as CharacterBody2D if is_inside_tree() else null

func _get_numpad_hud() -> Node2D:
	var h = find_child("numpad_hud", true, false)
	if h:
		return h as Node2D
	# Resiliencia si se borra o reemplaza a Scott en el editor
	var cam = null
	if player and player.has_node("camara"):
		cam = player.get_node("camara")
	elif has_node("Scott/camara"):
		cam = get_node("Scott/camara")
	elif get_tree() and get_tree().current_scene:
		cam = get_tree().current_scene.find_child("camara", true, false)
	
	if cam:
		var hud_scene = load("res://scenes/numpad_hud.tscn") as PackedScene
		if hud_scene:
			var hud_inst = hud_scene.instantiate()
			hud_inst.name = "numpad_hud"
			hud_inst.visible = false
			hud_inst.z_index = 9
			cam.add_child(hud_inst)
			return hud_inst
	return null

func _get_pause_menu() -> CanvasLayer:
	var p = find_child("PauseMenu", true, false)
	if p:
		return p as CanvasLayer
	if is_inside_tree() and get_tree():
		p = get_tree().get_first_node_in_group("pause_menu")
		if p:
			return p as CanvasLayer
	var pause_scene = load("res://scenes/pause_menu.tscn") as PackedScene
	if pause_scene:
		var inst = pause_scene.instantiate()
		inst.name = "PauseMenu"
		add_child(inst)
		return inst
	return null

var numpad_resuelto := false
var _is_camera_animating := false
var _morgue_ladder_1_unlocked := false
var _morgue_ladder_2_unlocked := false
var _nucleo_elevator_f1_unlocked := false
var _nucleo_elevator_f2_unlocked := false
var _game_completed := false

var cursor_interact = preload("res://assets/sprites/hud/cursor.png")
var _cursor_is_interact := false

func _is_hovering_numpad(mouse_global: Vector2) -> bool:
	if not numpad_sprite:
		return false
	var local := numpad_sprite.to_local(mouse_global)
	# El sprite mide aprox 16x16, permitir un área de interacción cómoda de 24x24 px
	if Rect2(-12, -12, 24, 24).has_point(local):
		return true
	return numpad_sprite.global_position.distance_to(mouse_global) <= 16.0

func _is_hovering_salida(mouse_global: Vector2) -> bool:
	if not salida_sprite or not is_instance_valid(salida_sprite):
		return false
	var local: Vector2 = salida_sprite.to_local(mouse_global)
	var base_size: Vector2 = salida_sprite.region_rect.size if salida_sprite.region_enabled else (salida_sprite.texture.get_size() if salida_sprite.texture else Vector2(24, 32))
	var rect: Rect2
	if salida_sprite.centered:
		rect = Rect2(-base_size / 2.0 - Vector2(6, 6), base_size + Vector2(12, 12))
	else:
		rect = Rect2(-Vector2(6, 6), base_size + Vector2(12, 12))
	return rect.has_point(local)

func _is_player_near_salida() -> bool:
	if not salida_sprite or not is_instance_valid(salida_sprite):
		return false
	var p = player if (player and is_instance_valid(player)) else _get_player()
	if not p:
		return false
	return p.global_position.distance_to(salida_sprite.global_position) <= 160.0

func _interact_salida() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()

	# 1. Guardar inventario en GameManager
	var scene_path: String = scene_file_path if scene_file_path else ""
	var is_tutorial: bool = scene_path.ends_with("5_tutorial.tscn") or scene_path.ends_with("tutorial.tscn") or has_node("textos/texto codigo")
	var is_morgue: bool = scene_path.ends_with("3_morgue.tscn") or has_node("escaleras 1") or has_node("escaleras 2")
	var p = player if (player and is_instance_valid(player)) else _get_player()

	if gm:
		if p and p.has_method("get_inventory_data"):
			gm.save_player_inventory(p.get_inventory_data())
		if gm.has_method("complete_level"):
			if is_tutorial:
				gm.complete_level("tutorial")
			elif is_morgue:
				gm.complete_level("morgue")
			else:
				gm.complete_level("nucleo")
	
	# 2. Transición al siguiente nivel en el orden:
	# main menu -> 5_tutorial -> 3_morgue -> 2_nucleo
	if is_tutorial:
		if ResourceLoader.exists("res://scenes/3_morgue.tscn"):
			get_tree().change_scene_to_file("res://scenes/3_morgue.tscn")
		else:
			get_tree().change_scene_to_file("res://scenes/2_nucleo.tscn")
	elif is_morgue:
		get_tree().change_scene_to_file("res://scenes/2_nucleo.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/2_nucleo.tscn")

func _unlock_morgue_ladder(ladder_idx: int) -> void:
	if ladder_idx == 1:
		if _morgue_ladder_1_unlocked:
			return
		_morgue_ladder_1_unlocked = true
	elif ladder_idx == 2:
		if _morgue_ladder_2_unlocked:
			return
		_morgue_ladder_2_unlocked = true

	var ladder_name := "escaleras 1" if ladder_idx == 1 else "escaleras 2"
	var esc: TileMapLayer = get_node_or_null(ladder_name) as TileMapLayer
	if not esc:
		return
	esc.visible = true
	var p = player if (player and is_instance_valid(player)) else _get_player()
	if p and p.has_method("refresh_ladders"):
		p.refresh_ladders()

	_animar_camara_hacia_escalera(esc)

func _animar_camara_hacia_escalera(esc: TileMapLayer) -> void:
	if not esc or not is_instance_valid(esc):
		return
	if _is_camera_animating:
		return
	if player and ("is_dead" in player) and player.is_dead:
		return

	_is_camera_animating = true
	_toggle_player_movement(false)

	var cam: Camera2D = null
	if player and player.has_node("camara"):
		cam = player.get_node("camara") as Camera2D
	elif has_node("Scott/camara"):
		cam = get_node("Scott/camara") as Camera2D

	if not cam:
		_toggle_player_movement(true)
		_is_camera_animating = false
		return

	# Calcular centro de la escalera visible (el tramo más cercano a la posición del jugador)
	var used_cells: Array[Vector2i] = esc.get_used_cells()
	var target_pos: Vector2 = esc.global_position
	if not used_cells.is_empty():
		var player_pos: Vector2 = player.global_position if (player and is_instance_valid(player)) else cam.global_position
		
		# Encontrar la celda más cercana a Scott
		var closest_cell: Vector2i = used_cells[0]
		var min_dist_sq: float = INF
		for cell in used_cells:
			var cell_pos: Vector2 = esc.to_global(esc.map_to_local(cell))
			var d_sq: float = cell_pos.distance_squared_to(player_pos)
			if d_sq < min_dist_sq:
				min_dist_sq = d_sq
				closest_cell = cell

		# Agrupar las celdas que pertenecen a ese mismo tramo vertical de escalera
		var cluster_cells: Array[Vector2i] = []
		for cell in used_cells:
			if absi(cell.x - closest_cell.x) <= 3:
				cluster_cells.append(cell)
		if cluster_cells.is_empty():
			cluster_cells = used_cells

		var sum_pos := Vector2.ZERO
		for cell in cluster_cells:
			sum_pos += esc.to_global(esc.map_to_local(cell))
		target_pos = sum_pos / float(cluster_cells.size())

	var player_orig_pos: Vector2 = player.global_position if player else cam.global_position

	cam.top_level = true
	cam.global_position = player_orig_pos + Vector2(0, -7)

	var tw: Tween = create_tween()
	# 1. Pan suave hacia la escalera
	tw.tween_property(cam, "global_position", target_pos, 1.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	# 2. Resaltar la escalera que acaba de aparecer
	tw.tween_interval(0.15)
	for _i in range(3):
		tw.tween_property(esc, "modulate", Color(1.5, 1.5, 1.2, 1.0), 0.16)
		tw.tween_property(esc, "modulate", Color.WHITE, 0.16)

	tw.tween_interval(0.3)

	# 3. Regresar la cámara hacia el jugador
	tw.tween_property(cam, "global_position", player_orig_pos + Vector2(0, -7), 1.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	# 4. Restaurar estado de cámara y movimiento
	tw.tween_callback(func() -> void:
		cam.top_level = false
		cam.position = Vector2(0, -7)
		_toggle_player_movement(true)
		_is_camera_animating = false
	)

func _hide_coin(coin: Node) -> void:
	if not coin or not is_instance_valid(coin):
		return
	coin.visible = false
	if coin is Area2D:
		coin.set_deferred("monitoring", false)
		coin.set_deferred("monitorable", false)
	for child in coin.get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", true)

func _reveal_coin(coin: Node) -> void:
	if not coin or not is_instance_valid(coin):
		return
	coin.visible = true
	if coin is Area2D:
		coin.set_deferred("monitoring", true)
		coin.set_deferred("monitorable", true)
	for child in coin.get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", false)

func _ready() -> void:
	if not numpad_hud:
		numpad_hud = _get_numpad_hud()

	# Randomizar el texto del código y asignar código secreto
	var texto_label = get_node_or_null("textos/texto codigo")
	if texto_label:
		var lineas = ["5 Pisos", "1 Vida", "1 Salida"]
		lineas.shuffle()
		texto_label.text = "\n".join(lineas)
		
		var nuevo_codigo = ""
		for linea in lineas:
			nuevo_codigo += linea[0]
		if numpad_hud:
			numpad_hud.codigo_secreto = nuevo_codigo

	# Cursor por defecto: el de Windows (null = sistema operativo)
	Input.set_custom_mouse_cursor(null)
	
	# Conectar la señal del numpad_hud si existe
	if numpad_hud:
		if not numpad_hud.codigo_correcto.is_connected(_on_codigo_correcto):
			numpad_hud.codigo_correcto.connect(_on_codigo_correcto)
		if not numpad_hud.cerrado.is_connected(_on_hud_cerrado):
			numpad_hud.cerrado.connect(_on_hud_cerrado)

	# Conectar señal de SlidePuzzle para desbloquear el siguiente nivel
	var puzzle = get_node_or_null("interactuables/SlidePuzzle")
	if puzzle and puzzle.has_signal("puzzle_solved"):
		if not puzzle.puzzle_solved.is_connected(_on_puzzle_solved):
			puzzle.puzzle_solved.connect(_on_puzzle_solved)

	# Si estamos iniciando nivel morgue o nivel núcleo, registrar inicio
	var scene_path: String = scene_file_path if scene_file_path else ""
	var is_morgue: bool = scene_path.ends_with("3_morgue.tscn") or has_node("escaleras 1") or has_node("escaleras 2")
	var is_nucleo: bool = scene_path.ends_with("2_nucleo.tscn")
	if not is_nucleo and not is_morgue and name == "Game" and get_node_or_null("bloqueos/bloqueo 2") != null:
		if not has_node("textos/texto codigo"):
			is_nucleo = true

	# En Morgue y Núcleo el jugador ya empieza con la pistola, remover el pickup redundante
	if is_morgue or is_nucleo:
		var p_pistol = find_child("PickupPistol", true, false)
		if p_pistol and is_instance_valid(p_pistol):
			p_pistol.queue_free()

	var music = get_node_or_null("/root/Music")
	if music:
		if is_morgue:
			music.play_morgue()
		else:
			music.play_tutorial_nucleo()

	var gm = get_node_or_null("/root/GameManager")
	var horde2 = null

	if is_morgue:
		if gm and gm.has_method("record_level_start"):
			gm.record_level_start()

		# Ocultar escaleras 1 y 2 al inicio (se desbloquean al recoger sus monedas)
		var esc1 = get_node_or_null("escaleras 1")
		var esc2 = get_node_or_null("escaleras 2")
		if esc1:
			esc1.visible = false
		if esc2:
			esc2.visible = false

		# Monedas recogibles: ocultas hasta derrotar su respectiva horda
		var coin1 = get_node_or_null("recogibles/pickup_common_coin")
		var coin2 = get_node_or_null("recogibles/pickup_common_coin2")
		if coin1:
			_hide_coin(coin1)
			coin1.tree_exited.connect(func():
				_unlock_morgue_ladder(1)
			, CONNECT_DEFERRED)
			if coin1.has_signal("picked_up"):
				coin1.picked_up.connect(func(_type):
					_unlock_morgue_ladder(1)
				)

		if coin2:
			_hide_coin(coin2)
			coin2.tree_exited.connect(func():
				_unlock_morgue_ladder(2)
			, CONNECT_DEFERRED)
			if coin2.has_signal("picked_up"):
				coin2.picked_up.connect(func(_type):
					_unlock_morgue_ladder(2)
				)

		# Conectar hordas para revelar sus monedas correspondientes
		var horde1 = get_node_or_null("ZombieHordeTrigger")
		if horde1 and horde1.has_signal("horde_completed"):
			horde1.horde_completed.connect(func():
				_reveal_coin(coin1)
			)

		horde2 = get_node_or_null("ZombieHordeTrigger2")
		if horde2 and horde2.has_signal("horde_completed"):
			horde2.horde_completed.connect(func():
				_reveal_coin(coin2)
			)
	elif is_nucleo:
		if gm and gm.has_method("record_level_start"):
			gm.record_level_start()

		# Asegurar que pared pinchos tenga colisión sólida y funcione como pinchos normales
		var pared_pinchos = find_child("pared pinchos", true, false)
		if pared_pinchos and is_instance_valid(pared_pinchos):
			if not pared_pinchos.has_node("StaticBody2D"):
				var sb := StaticBody2D.new()
				sb.name = "StaticBody2D"
				var cs := CollisionShape2D.new()
				var rect := RectangleShape2D.new()
				rect.size = Vector2(44, 15)
				cs.shape = rect
				sb.add_child(cs)
				pared_pinchos.add_child(sb)

			# Daño de pinchos normales si el jugador toca la pared antes de romperla
			if not pared_pinchos.has_node("PinchosHazard"):
				var hazard := Area2D.new()
				hazard.name = "PinchosHazard"
				hazard.collision_layer = 0
				hazard.collision_mask = 2 # Jugador
				var cs_h := CollisionShape2D.new()
				var rect_h := RectangleShape2D.new()
				rect_h.size = Vector2(50, 24)
				cs_h.shape = rect_h
				hazard.add_child(cs_h)
				hazard.body_entered.connect(func(b: Node) -> void:
					if not (b.is_in_group("player") or b.name == "Scott" or b.name == "Player" or b is CharacterBody2D):
						return
					if b.has_method("_handle_pinchos_hit"):
						b._handle_pinchos_hit()
					elif b.has_method("take_damage"):
						b.take_damage(2, pared_pinchos.global_position)
				)
				pared_pinchos.add_child(hazard)

		# Configuración de horda 2 y segundo checkpoint en núcleo
		var cp2 = find_child("checkpoint 2", true, false)
		horde2 = find_child("ZombieHordeTrigger2", true, false)

		if gm and gm.get("nucleo_horde_completed") == true:
			if pared_pinchos and is_instance_valid(pared_pinchos):
				pared_pinchos.queue_free()
		elif gm and gm.get("nucleo_slide_puzzle_solved") == true:
			if cp2 and cp2.has_method("activate"):
				cp2.activate()
			if horde2:
				horde2.auto_start_on_body_entered = false
				if not horde2.horde_completed.is_connected(_on_nucleo_horde_completed):
					horde2.horde_completed.connect(_on_nucleo_horde_completed)
				call_deferred("_start_nucleo_horde_delayed", horde2)
		else:
			if cp2 and cp2.has_method("set_active"):
				cp2.set_active(false)
			if horde2:
				horde2.auto_start_on_body_entered = false
				if not horde2.horde_completed.is_connected(_on_nucleo_horde_completed):
					horde2.horde_completed.connect(_on_nucleo_horde_completed)

		# Trigger de fin de juego al cruzar el umbral detrás de pared pinchos
		var trigger_pos: Vector2 = Vector2(pared_pinchos.global_position.x + 50.0, pared_pinchos.global_position.y) if (pared_pinchos and is_instance_valid(pared_pinchos)) else Vector2(777, -834)
		_setup_nucleo_end_trigger(trigger_pos)

	# Conectar señal de desbloqueo de elevador en cualquier nivel
	for elev in get_tree().get_nodes_in_group("elevators"):
		if elev.has_signal("floor_unlocked") and not elev.floor_unlocked.is_connected(_animar_desbloqueo_elevador):
			elev.floor_unlocked.connect(_animar_desbloqueo_elevador)

# ─── Bloqueo de Movimiento ───────────────────────────────────────────────────
func _toggle_player_movement(can_move: bool) -> void:
	if player:
		if "modal_open" in player:
			player.modal_open = not can_move
		if "input_enabled" in player:
			player.input_enabled = can_move
		if not can_move and player.has_node("AnimatedSprite2D"):
			player.get_node("AnimatedSprite2D").play("idle")
		if player.has_method("_update_weapon_input_state"):
			player._update_weapon_input_state()

func _on_hud_cerrado() -> void:
	_toggle_player_movement(true)

# ─── Cursor interactivo ─────────────────────────────────────────────────────
func _process(delta: float) -> void:
	if pause_menu and pause_menu.visible:
		return

	var mouse_global := get_global_mouse_position()
	var should_interact := false
	
	# Numpad del mundo
	if not numpad_resuelto and (not numpad_hud or not numpad_hud.visible):
		if _is_hovering_numpad(mouse_global):
			should_interact = true
	
	# Botones del elevador
	if not should_interact:
		for elevator in get_tree().get_nodes_in_group("elevators"):
			if elevator is CanvasItem and not elevator.is_visible_in_tree():
				continue
			if elevator.has_method("is_hovering_button"):
				if elevator.is_hovering_button(mouse_global):
					should_interact = true
					break
	
	# SlidePuzzle
	if not should_interact:
		var puzzle = get_node_or_null("interactuables/SlidePuzzle")
		if puzzle and puzzle.has_method("is_hovering_puzzle") and puzzle.is_hovering_puzzle(mouse_global):
			should_interact = true
	
	# Salida al nivel núcleo
	if not should_interact and salida_sprite and is_instance_valid(salida_sprite):
		if _is_hovering_salida(mouse_global):
			should_interact = true
	
	# Aplicar cursor
	if should_interact and not _cursor_is_interact:
		Input.set_custom_mouse_cursor(cursor_interact, Input.CURSOR_ARROW, Vector2.ZERO)
		_cursor_is_interact = true
	elif not should_interact and _cursor_is_interact:
		Input.set_custom_mouse_cursor(null)
		_cursor_is_interact = false

	# Detección de desbloqueo de elevador en el Núcleo
	var cur_scene_path: String = scene_file_path if scene_file_path else ""
	var in_nucleo: bool = cur_scene_path.ends_with("2_nucleo.tscn") or (name == "Game" and get_node_or_null("bloqueos/bloqueo 2") != null and not has_node("textos/texto codigo"))
	if in_nucleo and not _is_camera_animating and (player and not bool(player.get("is_dead"))):
		var elev: StaticBody2D = get_node_or_null("interactuables/elevator") as StaticBody2D
		if not elev:
			elev = get_tree().get_first_node_in_group("elevators") as StaticBody2D
		if elev:
			if not _nucleo_elevator_f1_unlocked:
				var coin1 = find_child("pickup_common_coin", true, false)
				var z1 = find_child("zombi", true, false)
				var z2 = find_child("zombi2", true, false)
				var c1_taken: bool = (coin1 == null or not is_instance_valid(coin1) or coin1.is_queued_for_deletion())
				var z1_dead: bool = (z1 == null or not is_instance_valid(z1) or z1.is_queued_for_deletion() or bool(z1.get("_dying")))
				var z2_dead: bool = (z2 == null or not is_instance_valid(z2) or z2.is_queued_for_deletion() or bool(z2.get("_dying")))
				if c1_taken and z1_dead and z2_dead:
					_nucleo_elevator_f1_unlocked = true
					_animar_desbloqueo_elevador(elev)

			if not _nucleo_elevator_f2_unlocked and _nucleo_elevator_f1_unlocked:
				var coin2 = find_child("pickup_common_coin2", true, false)
				var z3 = find_child("Zombi3", true, false)
				if not z3:
					z3 = find_child("zombi3", true, false)
				var c2_taken: bool = (coin2 == null or not is_instance_valid(coin2) or coin2.is_queued_for_deletion())
				var z3_dead: bool = (z3 == null or not is_instance_valid(z3) or z3.is_queued_for_deletion() or bool(z3.get("_dying")))
				if c2_taken and z3_dead:
					_nucleo_elevator_f2_unlocked = true
					_animar_desbloqueo_elevador(elev)

# ─── Detección de clic en el numpad del mundo y menú de pausa ────────────────
func _input(event: InputEvent) -> void:
	# Tecla ESC: si no hay modal abierto, abrir o cerrar menú de pausa
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			# 1. Si el numpad está abierto, cerrarlo primero
			if numpad_hud and numpad_hud.visible:
				numpad_hud.cerrar()
				_toggle_player_movement(true)
				get_viewport().set_input_as_handled()
				return
			
			# 2. Si hay otro modal abierto (ej. animación de cámara), ignorar
			if player and ("modal_open" in player) and player.modal_open and (not pause_menu or not pause_menu.visible):
				return

			# 3. Toggle de menú de pausa
			if not pause_menu:
				pause_menu = _get_pause_menu()
			if pause_menu:
				pause_menu.toggle()
				get_viewport().set_input_as_handled()
				return

	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
		var mouse_global: Vector2 = get_global_mouse_position()
		if _is_hovering_numpad(mouse_global):
			get_viewport().set_input_as_handled()
			if numpad_resuelto:
				return
			if not numpad_hud:
				numpad_hud = _get_numpad_hud()
			if numpad_hud:
				if numpad_hud.visible:
					numpad_hud.cerrar()
				else:
					var gm = get_node_or_null("/root/GameManager")
					if gm and gm.has_method("play_sfx_confirm"):
						gm.play_sfx_confirm()
					numpad_hud.abrir()
					_toggle_player_movement(false)
			return

		# Interacción con la salida hacia siguiente nivel
		if salida_sprite and is_instance_valid(salida_sprite) and _is_hovering_salida(mouse_global):
			if _is_player_near_salida():
				get_viewport().set_input_as_handled()
				_interact_salida()
				return

	# Interacción alternativa por teclado (tecla E) cerca de la salida
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_E and _is_player_near_salida():
			get_viewport().set_input_as_handled()
			_interact_salida()
			return

# ─── Código correcto → desbloquear elevador y animación ─────────────────────
func _on_codigo_correcto() -> void:
	numpad_resuelto = true
	if numpad_hud:
		numpad_hud.cerrar()

	var elevator: StaticBody2D = get_node_or_null("interactuables/elevator") as StaticBody2D
	if not elevator:
		elevator = get_tree().get_first_node_in_group("elevators") as StaticBody2D
	if elevator and elevator.has_method("unlock_floor"):
		elevator.unlock_floor()

	_animar_desbloqueo_elevador(elevator)

func _animar_desbloqueo_elevador(elevator: StaticBody2D) -> void:
	if not elevator or not is_instance_valid(elevator):
		return
	if _is_camera_animating:
		return
	if player and ("is_dead" in player) and player.is_dead:
		return

	_is_camera_animating = true
	_toggle_player_movement(false)

	var cam: Camera2D = null
	if player and player.has_node("camara"):
		cam = player.get_node("camara") as Camera2D
	elif has_node("Scott/camara"):
		cam = get_node("Scott/camara") as Camera2D

	if not cam:
		_toggle_player_movement(true)
		_is_camera_animating = false
		return

	var player_orig_pos: Vector2 = player.global_position if player else cam.global_position
	var target_pos: Vector2 = elevator.global_position + Vector2(0, -15)

	cam.top_level = true
	cam.global_position = player_orig_pos + Vector2(0, -7)

	var tw: Tween = create_tween()
	# 1. Mover cámara suavemente hacia el elevador
	tw.tween_property(cam, "global_position", target_pos, 1.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	# 2. Parpadear la flechita up en verde
	var btn_up: Sprite2D = elevator.get_node_or_null("up") as Sprite2D
	if btn_up:
		tw.tween_interval(0.15)
		for _i in range(3):
			tw.tween_property(btn_up, "modulate", Color(0.1, 1.5, 0.2, 1.0), 0.16)
			tw.tween_property(btn_up, "modulate", Color.WHITE, 0.16)

	tw.tween_interval(0.3)

	# 3. Regresar la cámara hacia el jugador
	tw.tween_property(cam, "global_position", player_orig_pos + Vector2(0, -7), 1.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	# 4. Restaurar cámara y movimiento
	tw.tween_callback(func() -> void:
		cam.top_level = false
		cam.position = Vector2(0, -7)
		_toggle_player_movement(true)
		_is_camera_animating = false
	)

func _start_nucleo_horde_delayed(horde_node: Node) -> void:
	if horde_node and is_instance_valid(horde_node) and horde_node.has_method("start_horde"):
		horde_node.start_horde()

# ─── SlidePuzzle resuelto → Romper pared pinchos o horda de núcleo ───────────
func _on_puzzle_solved() -> void:
	var cur_scene_path: String = scene_file_path if scene_file_path else ""
	var in_nucleo: bool = cur_scene_path.ends_with("2_nucleo.tscn") or (name == "Game" and get_node_or_null("bloqueos/bloqueo 2") != null and not has_node("textos/texto codigo"))
	var gm = get_node_or_null("/root/GameManager")

	if in_nucleo:
		if gm:
			gm.nucleo_slide_puzzle_solved = true

		# 1. Activar el segundo checkpoint en núcleo
		var cp2 = find_child("checkpoint 2", true, false)
		if cp2:
			if cp2.has_method("activate"):
				cp2.activate()
			else:
				cp2.visible = true

		# 2. Hacer aparecer zombis con la horda invisible (ZombieHordeTrigger2)
		var horde2 = find_child("ZombieHordeTrigger2", true, false)
		if horde2 and horde2.has_method("start_horde"):
			horde2.start_horde()
		return

	var pared: Sprite2D = find_child("pared pinchos", true, false) as Sprite2D
	if pared and is_instance_valid(pared):
		_animar_romper_pared_pinchos(pared)
	else:
		if gm:
			if gm.has_method("unlock_next_level"):
				gm.unlock_next_level("nivel_1")
			if gm.has_method("complete_level"):
				gm.complete_level("tutorial")

func _on_nucleo_horde_completed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm:
		gm.nucleo_horde_completed = true
	var pared: Sprite2D = find_child("pared pinchos", true, false) as Sprite2D
	if pared and is_instance_valid(pared):
		_animar_romper_pared_pinchos(pared)

func _animar_romper_pared_pinchos(pared: Sprite2D) -> void:
	if not pared or not is_instance_valid(pared):
		return
	if _is_camera_animating:
		return
	if player and ("is_dead" in player) and player.is_dead:
		return

	_is_camera_animating = true
	_toggle_player_movement(false)

	var cam: Camera2D = null
	if player and player.has_node("camara"):
		cam = player.get_node("camara") as Camera2D
	elif has_node("Scott/camara"):
		cam = get_node("Scott/camara") as Camera2D

	if not cam:
		_toggle_player_movement(true)
		_is_camera_animating = false
		return

	var player_orig_pos: Vector2 = player.global_position if player else cam.global_position
	var target_pos: Vector2 = pared.global_position

	cam.top_level = true
	cam.global_position = player_orig_pos + Vector2(0, -7)

	var tw: Tween = create_tween()
	# 1. Pan de cámara hacia la pared con pinchos
	tw.tween_property(cam, "global_position", target_pos, 1.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_interval(0.3)

	# 2. La pared cae al suelo (aceleración por caída)
	var fall_distance: float = 24.0
	tw.tween_property(pared, "position:y", pared.position.y + fall_distance, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	# 3. Al tocar el suelo, se rompe en pedazos
	tw.tween_callback(func() -> void:
		_spawn_wall_debris(pared)
		var sb = pared.get_node_or_null("StaticBody2D")
		if sb:
			sb.queue_free()
		pared.visible = false
	)

	tw.tween_interval(0.6)

	# 4. Regresar la cámara hacia el jugador
	tw.tween_property(cam, "global_position", player_orig_pos + Vector2(0, -7), 1.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	# 5. Restaurar estado de cámara y movimiento
	tw.tween_callback(func() -> void:
		cam.top_level = false
		cam.position = Vector2(0, -7)
		_toggle_player_movement(true)
		_is_camera_animating = false
		if is_instance_valid(pared):
			pared.queue_free()
	)

func _spawn_wall_debris(pared: Sprite2D) -> void:
	if not pared or not is_instance_valid(pared):
		return
	var parent_node = pared.get_parent() if pared.get_parent() else self
	var tex = pared.texture
	var base_rect: Rect2 = pared.region_rect if pared.region_enabled else Rect2(0, 0, 44, 15)

	var cols := 4
	var rows := 2
	var piece_w := base_rect.size.x / float(cols)
	var piece_h := base_rect.size.y / float(rows)

	for r in range(rows):
		for c in range(cols):
			var shard := Sprite2D.new()
			shard.texture = tex
			shard.region_enabled = true
			shard.region_rect = Rect2(
				base_rect.position.x + float(c) * piece_w,
				base_rect.position.y + float(r) * piece_h,
				piece_w,
				piece_h
			)
			shard.global_position = pared.global_position + Vector2(randf_range(-8, 8), randf_range(-12, 12))
			shard.rotation = randf_range(-PI, PI)
			parent_node.add_child(shard)

			var target_offset := Vector2(randf_range(-35.0, 35.0), randf_range(10.0, 30.0))
			var rot_offset := randf_range(-4.0, 4.0)
			var shard_tw: Tween = shard.create_tween()
			shard_tw.set_parallel(true)
			shard_tw.tween_property(shard, "position", shard.position + target_offset, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			shard_tw.tween_property(shard, "rotation", shard.rotation + rot_offset, 0.6)
			shard_tw.tween_property(shard, "modulate:a", 0.0, 0.6).set_ease(Tween.EASE_IN)
			shard_tw.chain().tween_callback(shard.queue_free)

func _setup_nucleo_end_trigger(trigger_pos: Vector2) -> void:
	if find_child("FinJuegoTrigger", true, false):
		return
	var area := Area2D.new()
	area.name = "FinJuegoTrigger"
	area.collision_layer = 0
	area.collision_mask = 2 # Detectar jugador
	area.global_position = trigger_pos

	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(40, 70)
	cs.shape = rect
	area.add_child(cs)

	area.body_entered.connect(_on_cruzar_pared_pinchos)
	add_child(area)

func _on_cruzar_pared_pinchos(body: Node) -> void:
	if not (body.is_in_group("player") or body.name == "Scott" or body.name == "Player" or body is CharacterBody2D):
		return
	var gm = get_node_or_null("/root/GameManager")
	# NO permitir finalizar el juego hasta que la horda de zombis se acabe por completo
	if not gm or not gm.get("nucleo_horde_completed"):
		return
	if _game_completed:
		return
	_game_completed = true

	# Bloquear movimiento del jugador para secuencia final
	_toggle_player_movement(false)

	if gm and gm.has_method("complete_level"):
		gm.complete_level("nucleo")

	# Mostrar notificación en el HUD
	var hud = body._get_player_hud() if body.has_method("_get_player_hud") else null
	if not hud and is_inside_tree() and get_tree():
		hud = get_tree().get_first_node_in_group("player_hud")
	if hud and hud.has_method("show_checkpoint_notification"):
		hud.show_checkpoint_notification("¡Juego Completado!")

	# Transición suave al menú principal
	var tw: Tween = create_tween()
	tw.tween_interval(1.5)
	tw.tween_callback(func() -> void:
		var music = get_node_or_null("/root/Music")
		if music and music.has_method("play_menu"):
			music.play_menu()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	)
