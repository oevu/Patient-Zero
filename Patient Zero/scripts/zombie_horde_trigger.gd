extends Area2D

signal horde_started
signal horde_completed

@export_group("Configuración de Horda")
@export var auto_start_on_body_entered: bool = true # Si es falso, solo inicia mediante llamada a start_horde()
@export var total_zombies: int = 15         # Cantidad total de zombis para acabar la horda
@export var max_simultaneous: int = 8       # Máximo de zombis vivos simultáneamente en pantalla
@export var spawn_batch_size: int = 4       # Vienen de 4 en 4
@export var spawn_interval: float = 4.0     # Segundos entre oleadas (el doble de tiempo)
@export var zombie_scene: PackedScene = preload("res://scenes/zombie.tscn")
@export var cientifico_scene: PackedScene = preload("res://scenes/zombie_cientifico.tscn")
@export var cientifico_every: int = 6       # Aparece un científico cada N zombis (posición 6, 12, 18…)
@export var max_cientificos: int = 2        # Máximo de científicos vivos en pantalla al mismo tiempo
@export var zombie_track_radius_x: float = 400.0 # Radio horizontal de detección al spawnear
@export var emerge_duration: float = 1.3    # Duración de la animación de salida de la tierra
@export var min_player_distance: float = 160.0 # Distancia mínima a Scott para no spawnearle encima

@export_group("Recompensa al Completar")
@export var reward_pickup_path: NodePath = "" # Ruta o referencia a la moneda que se revela al ganar
@export var reward_pickup: Node2D = null

@export_group("Límites de Suelo para Aparición")
@export var spawn_radius_x: float = 300.0   # Radio de búsqueda horizontal alrededor del trigger si no hay límites manuales
@export var spawn_x_min: float = 0.0        # Límite horizontal mínimo manual en coords globales
@export var spawn_x_max: float = 0.0        # Límite horizontal máximo manual en coords globales
@export var custom_spawn_points: Array[Node2D] = []

var _triggered: bool = false
var _is_active: bool = false
var _spawned_count: int = 0
var _alive_zombies: Array[Node2D] = []
var _spawn_timer: float = 0.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2 # Detectar al jugador (capa 2)
	
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

	call_deferred("_hide_reward")

func _get_reward_node() -> Node2D:
	if reward_pickup and is_instance_valid(reward_pickup):
		return reward_pickup
	if not reward_pickup_path.is_empty():
		var node = get_node_or_null(reward_pickup_path)
		if node is Node2D:
			return node
	return null

func _hide_reward() -> void:
	var reward = _get_reward_node()
	if not reward or not is_instance_valid(reward):
		return
	reward.visible = false
	if reward is Area2D:
		reward.set_deferred("monitoring", false)
		reward.set_deferred("monitorable", false)
	for child in reward.get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", true)

func _reveal_reward() -> void:
	var reward = _get_reward_node()
	if not reward or not is_instance_valid(reward):
		return
	reward.visible = true
	if reward is Area2D:
		reward.set_deferred("monitoring", true)
		reward.set_deferred("monitorable", true)
	for child in reward.get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred("disabled", false)

func _on_body_entered(body: Node) -> void:
	if not auto_start_on_body_entered:
		return
	if _triggered:
		return
	if not (body.is_in_group("player") or body.name == "Scott" or body.name == "Player" or body is CharacterBody2D):
		return
	
	start_horde()

func start_horde() -> void:
	if _triggered:
		return
	_triggered = true
	_is_active = true
	_spawn_timer = 0.0 # Generar el primer lote de zombis de inmediato

	var music = get_node_or_null("/root/Music")
	if music and music.has_method("play_horde"):
		music.play_horde()

	horde_started.emit()
	print("[ZombieHorde] ¡Horda de zombis iniciada! Total por derrotar: ", total_zombies)

	# Mostrar ícono de horda en el HUD del jugador
	var hud_node = get_tree().get_first_node_in_group("player_hud") if is_inside_tree() and get_tree() else null
	if hud_node and hud_node.has_method("show_horde_icon"):
		hud_node.show_horde_icon()

	var p = _get_player()
	# Shake de cámara de 1 segundo y parpadeo rojo como el de muerte
	if p and p.has_method("shake_camera"):
		p.shake_camera(1.0, 5.0)
	var hud: Node = null
	if p and p.has_method("_get_player_hud"):
		hud = p._get_player_hud()
	elif is_inside_tree() and get_tree():
		hud = get_tree().get_first_node_in_group("player_hud")
	if hud and hud.has_method("flash_red_filter"):
		hud.flash_red_filter(1.0)

func _physics_process(delta: float) -> void:
	if not _is_active:
		return
	
	# Limpiar zombis que hayan muerto o salido de la escena
	var i = _alive_zombies.size() - 1
	while i >= 0:
		var z = _alive_zombies[i]
		if not is_instance_valid(z) or z.is_queued_for_deletion() or ("_dying" in z and z._dying):
			_alive_zombies.remove_at(i)
		i -= 1
	
	# Comprobar si ya se eliminaron todos los zombis de la horda
	if _spawned_count >= total_zombies and _alive_zombies.is_empty():
		_is_active = false
		var music = get_node_or_null("/root/Music")
		if music and music.has_method("stop_horde"):
			music.stop_horde()
		horde_completed.emit()
		_reveal_reward()
		print("[ZombieHorde] ¡Horda completada! Todos los zombis han sido derrotados.")
		return
	
	# Generar zombis en lotes de 4 en 4 si hay cupo disponible (máximo 8 vivos)
	if _spawned_count < total_zombies:
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_timer = spawn_interval
			
			var available_slots = max_simultaneous - _alive_zombies.size()
			if available_slots > 0:
				var to_spawn = min(spawn_batch_size, available_slots)
				to_spawn = min(to_spawn, total_zombies - _spawned_count)
				if to_spawn > 0:
					var gm = get_node_or_null("/root/GameManager")
					if gm and gm.has_method("play_sfx_zombie_spawn"):
						gm.play_sfx_zombie_spawn()
					for s in range(to_spawn):
						_spawn_one_zombie()

func _spawn_one_zombie() -> void:
	# Determinar qué escena usar: científico cada N zombis (si no se supera el límite de científicos)
	var scene_to_use: PackedScene = zombie_scene
	if cientifico_scene and cientifico_every > 0:
		var next_index: int = _spawned_count + 1  # El número que tendrá ESTE zombi (base 1)
		if next_index % cientifico_every == 0:
			# Contar cuántos científicos hay vivos actualmente
			var alive_cient: int = 0
			if get_tree():
				for c in get_tree().get_nodes_in_group("zombie_cientifico"):
					if is_instance_valid(c) and not c._dying:
						alive_cient += 1
			if alive_cient < max_cientificos:
				scene_to_use = cientifico_scene

	if not scene_to_use:
		return
	var pos = _find_valid_spawn_pos()
	if pos == Vector2.ZERO:
		print("[ZombieHorde] Aviso: No se encontró suelo libre este tick para spawnear, reintentando...")
		return

	var z = scene_to_use.instantiate()
	z.z_index = 1
	if "track_radius_x" in z and zombie_track_radius_x > 0.0:
		z.track_radius_x = zombie_track_radius_x

	var parent_target = get_parent() if get_parent() else self
	parent_target.add_child(z)
	z.global_position = pos

	# Iniciar la animación de emerger de la tierra (sin daño ni movimiento hasta completar)
	if z.has_method("start_emerging"):
		z.start_emerging(emerge_duration)

	_alive_zombies.append(z)
	_spawned_count += 1
	print("[ZombieHorde] Zombi generado en ", pos, " (", _spawned_count, "/", total_zombies, ")", " tipo=", scene_to_use.resource_path.get_file())

func _get_player() -> Node2D:
	if not is_inside_tree() or not get_tree():
		return null
	var p = get_tree().get_first_node_in_group("player") as Node2D
	if p and is_instance_valid(p):
		return p
	if get_tree().current_scene:
		p = get_tree().current_scene.find_child("Scott", true, false) as Node2D
		if p and is_instance_valid(p):
			return p
	return null

func _find_valid_spawn_pos() -> Vector2:
	if not custom_spawn_points.is_empty():
		var valid_pts: Array[Vector2] = []
		for pt in custom_spawn_points:
			if is_instance_valid(pt):
				valid_pts.append(pt.global_position)
		if not valid_pts.is_empty():
			return valid_pts.pick_random()

	# 1. Determinar el rango horizontal de spawn
	var min_x: float
	var max_x: float
	var col: CollisionShape2D = get_node_or_null("CollisionShape2D")
	var half_w: float = spawn_radius_x
	var half_h: float = 40.0
	var center: Vector2 = global_position

	if col and is_instance_valid(col):
		center = col.global_position
		if col.shape is RectangleShape2D:
			var rect: RectangleShape2D = col.shape as RectangleShape2D
			half_w = rect.size.x * 0.5 * absf(col.global_scale.x)
			half_h = rect.size.y * 0.5 * absf(col.global_scale.y)

	var manual_defined: bool = (spawn_x_min != 0.0 or spawn_x_max != 0.0)
	var manual_valid: bool = manual_defined and (center.x >= minf(spawn_x_min, spawn_x_max) - 150.0 and center.x <= maxf(spawn_x_min, spawn_x_max) + 150.0)

	if manual_valid:
		min_x = minf(spawn_x_min, spawn_x_max) + 20.0
		max_x = maxf(spawn_x_min, spawn_x_max) - 20.0
	else:
		var radius: float = minf(spawn_radius_x, half_w) if half_w > 0.0 else spawn_radius_x
		min_x = center.x - radius + 20.0
		max_x = center.x + radius - 20.0
	if max_x < min_x:
		min_x = center.x
		max_x = center.x

	# 2. Altura de inicio para buscar suelo: desde la parte superior del trigger hacia abajo
	var ray_start_y: float = center.y - half_h + 4.0

	var space_state = get_world_2d().direct_space_state if get_world_2d() else null
	var player = _get_player()
	var best_fallback_pos: Vector2 = Vector2.ZERO
	var best_fallback_dist: float = 0.0

	# 3. Muestreo aleatorio por Raycast en la física (Capa 1 = terreno sólido)
	if space_state:
		for attempt in range(45):
			var test_x: float = randf_range(min_x, max_x) if min_x != max_x else min_x
			var ray_from := Vector2(test_x, ray_start_y)
			var ray_to := Vector2(test_x, ray_start_y + 1500.0)

			var query := PhysicsRayQueryParameters2D.create(ray_from, ray_to)
			query.collision_mask = 1 # Capa 1: pared sólido / terreno
			query.collide_with_areas = false
			query.collide_with_bodies = true

			var hit = space_state.intersect_ray(query)
			if hit and not hit.is_empty():
				# Debe ser superficie horizontal firme (suelo)
				if hit.normal.y < -0.7:
					var cand_pos: Vector2 = hit.position + Vector2(0, -12.0)

					# 3.1. Que no aparezca pegado a la pared (mínimo 20 px libres a la izquierda y derecha a la altura del cuerpo)
					var check_body_y: float = cand_pos.y - 8.0
					var left_wall_q := PhysicsRayQueryParameters2D.create(Vector2(cand_pos.x, check_body_y), Vector2(cand_pos.x - 20.0, check_body_y))
					left_wall_q.collision_mask = 1
					var left_hit = space_state.intersect_ray(left_wall_q)
					if left_hit and not left_hit.is_empty():
						continue

					var right_wall_q := PhysicsRayQueryParameters2D.create(Vector2(cand_pos.x, check_body_y), Vector2(cand_pos.x + 20.0, check_body_y))
					right_wall_q.collision_mask = 1
					var right_hit = space_state.intersect_ray(right_wall_q)
					if right_hit and not right_hit.is_empty():
						continue

					# 3.2. Tierra firme con espacio para caminar (verificar suelo sólido a 16 px a la izquierda y derecha)
					var floor_left_q := PhysicsRayQueryParameters2D.create(Vector2(cand_pos.x - 16.0, hit.position.y - 8.0), Vector2(cand_pos.x - 16.0, hit.position.y + 16.0))
					floor_left_q.collision_mask = 1
					var floor_left_hit = space_state.intersect_ray(floor_left_q)
					if floor_left_hit.is_empty() or floor_left_hit.normal.y >= -0.6:
						continue
					if _is_position_hazardous(Vector2(cand_pos.x - 16.0, hit.position.y - 12.0)):
						continue

					var floor_right_q := PhysicsRayQueryParameters2D.create(Vector2(cand_pos.x + 16.0, hit.position.y - 8.0), Vector2(cand_pos.x + 16.0, hit.position.y + 16.0))
					floor_right_q.collision_mask = 1
					var floor_right_hit = space_state.intersect_ray(floor_right_q)
					if floor_right_hit.is_empty() or floor_right_hit.normal.y >= -0.6:
						continue
					if _is_position_hazardous(Vector2(cand_pos.x + 16.0, hit.position.y - 12.0)):
						continue

					# 3.3. Espacio libre vertical sobre el zombi (que no esté incrustado en techo)
					var clear_query := PhysicsRayQueryParameters2D.create(cand_pos, cand_pos + Vector2(0, -28.0))
					clear_query.collision_mask = 1
					var clear_hit = space_state.intersect_ray(clear_query)
					if clear_hit and not clear_hit.is_empty():
						continue

					# 3.4. No pisar pinchos ni ácido
					if _is_position_hazardous(cand_pos):
						continue

					# 3.5. Separación mínima entre zombis
					var too_close: bool = false
					for other in _alive_zombies:
						if is_instance_valid(other) and other.global_position.distance_to(cand_pos) < 28.0:
							too_close = true
							break
					if too_close:
						continue

					# 3.6. Distancia mínima a Scott para que no aparezcan tan cerca de él
					if player and is_instance_valid(player):
						var p_dist: float = cand_pos.distance_to(player.global_position)
						var p_dx: float = absf(cand_pos.x - player.global_position.x)
						if p_dist < min_player_distance or p_dx < (min_player_distance * 0.75):
							if p_dist > best_fallback_dist:
								best_fallback_dist = p_dist
								best_fallback_pos = cand_pos
							continue

					return cand_pos

		if best_fallback_pos != Vector2.ZERO and best_fallback_dist >= 80.0:
			return best_fallback_pos

	# 4. Fallback directo buscando baldosas en TileMapLayer 'pared solido'
	var tilemap_layer: TileMapLayer = _find_solid_tilemap()
	if tilemap_layer:
		var step_x: float = 32.0
		var curr_x: float = min_x + 16.0
		while curr_x <= max_x:
			var local_pt: Vector2 = tilemap_layer.to_local(Vector2(curr_x, ray_start_y))
			var map_coord: Vector2i = tilemap_layer.local_to_map(local_pt)

			for dy in range(0, 30):
				var check_coord := Vector2i(map_coord.x, map_coord.y + dy)
				if tilemap_layer.get_cell_source_id(check_coord) != -1:
					var cell_local: Vector2 = tilemap_layer.map_to_local(check_coord)
					var cell_world: Vector2 = tilemap_layer.to_global(cell_local)
					var floor_surface_y: float = cell_world.y - 16.0
					var fb_cand_pos := Vector2(curr_x, floor_surface_y - 12.0)
					if not _is_position_hazardous(fb_cand_pos):
						if player and is_instance_valid(player):
							var fb_p_dist: float = fb_cand_pos.distance_to(player.global_position)
							var fb_p_dx: float = absf(fb_cand_pos.x - player.global_position.x)
							if fb_p_dist < min_player_distance or fb_p_dx < (min_player_distance * 0.75):
								break
						return fb_cand_pos
					break
			curr_x += step_x

	return Vector2.ZERO

func _find_solid_tilemap() -> TileMapLayer:
	if not is_inside_tree() or not get_tree():
		return null
	var scene = get_tree().current_scene
	if not scene:
		return null
	var node = scene.find_child("pared solido", true, false)
	if node is TileMapLayer:
		return node
	return null

func _is_position_hazardous(pos: Vector2) -> bool:
	if not is_inside_tree() or not get_tree():
		return false
	var scene = get_tree().current_scene
	if not scene:
		return false

	# 1. Buscar en grupos de peligro ("pinchos", "acido", "hazards")
	for gname in ["pinchos", "acido", "ácido", "hazards"]:
		for node in get_tree().get_nodes_in_group(gname):
			if node is TileMapLayer and is_instance_valid(node):
				var local_p = node.to_local(pos)
				var map_p = node.local_to_map(local_p)
				if node.get_cell_source_id(map_p) != -1:
					return true

	# 2. Buscar por nombre directo de nodos
	for target_name in ["pinchos", "acido", "ácido"]:
		var node = scene.find_child(target_name, true, false)
		if node is TileMapLayer and is_instance_valid(node):
			var target_local_p = node.to_local(pos)
			var target_map_p = node.local_to_map(target_local_p)
			if node.get_cell_source_id(target_map_p) != -1:
				return true

	return false
