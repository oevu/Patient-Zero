extends Node2D

# ─── Señal ───────────────────────────────────────────────────────────────────
signal puzzle_solved

# ─── Config ──────────────────────────────────────────────────────────────────
const CELL := 16.0          # tamaño de cada celda en px
const TWEEN_DUR := 0.18     # duración de animación de movimiento
const HOLD_TIME := 5.0      # segundos sosteniendo pieza 5 para auto-resolver

# ─── Estado ──────────────────────────────────────────────────────────────────
var is_solved := false
var _is_animating := false

# _grid[row][col] = número de pieza (0 = vacío)
var _grid := []
var _empty := Vector2i.ZERO  # (col, row) del espacio vacío

# Sprites indexados por número de pieza (1..9)
var _sprites := {}

# Pieza removida (cualquiera excepto la 5)
var _removed_piece := 0

# Hold para auto-resolver al mantener presionada la pieza 5
var _hold_timer := 0.0
var _holding_5 := false

# ─── Conversión de coordenadas ───────────────────────────────────────────────
func _grid_to_local(g: Vector2i) -> Vector2:
	return Vector2((g.x - 1) * CELL, (g.y - 1) * CELL)

func _local_to_grid(local_pos: Vector2) -> Vector2i:
	var half_board := CELL * 1.5
	if local_pos.x < -half_board or local_pos.x >= half_board or local_pos.y < -half_board or local_pos.y >= half_board:
		return Vector2i(-1, -1)
	var col := int(floor((local_pos.x + half_board) / CELL))
	var row := int(floor((local_pos.y + half_board) / CELL))
	return Vector2i(clampi(col, 0, 2), clampi(row, 0, 2))

func is_hovering_puzzle(mouse_global: Vector2) -> bool:
	if is_solved:
		return false
	var local_pos := to_local(mouse_global)
	var g := _local_to_grid(local_pos)
	return g.x != -1 and g.y != -1

# ─── Inicialización ──────────────────────────────────────────────────────────
func _ready() -> void:
	randomize()
	for i in range(1, 10):
		var spr := get_node_or_null(str(i))
		if spr:
			_sprites[i] = spr
			spr.visible = true

	# Elegir pieza faltante al azar (cualquiera menos la 5)
	var candidates := [1, 2, 3, 4, 6, 7, 8, 9]
	_removed_piece = candidates[randi() % candidates.size()]
	if _removed_piece in _sprites:
		_sprites[_removed_piece].visible = false

	# Construir grilla inicial resuelta
	_reset_grid_to_solved()

	# Desordenar con movimientos válidos reales para que siempre sea resoluble
	_shuffle(45)

	# Actualizar posición visual de cada pieza
	_update_all_sprite_positions()

func _reset_grid_to_solved() -> void:
	_grid = []
	for r in range(3):
		var row_arr := []
		for c in range(3):
			var num := r * 3 + c + 1
			if num == _removed_piece:
				row_arr.append(0)
				_empty = Vector2i(c, r)
			else:
				row_arr.append(num)
		_grid.append(row_arr)

func _update_all_sprite_positions() -> void:
	for r in range(3):
		for c in range(3):
			var num: int = _grid[r][c]
			if num != 0 and num in _sprites:
				_sprites[num].position = _grid_to_local(Vector2i(c, r))

# ─── Mezclar ─────────────────────────────────────────────────────────────────
func _shuffle(moves: int) -> void:
	var last_empty := Vector2i(-1, -1)
	for _i in range(moves):
		var neighbors := _get_movable_neighbors(last_empty)
		if neighbors.is_empty():
			neighbors = _get_movable_neighbors(Vector2i(-1, -1))
		var pick: Vector2i = neighbors[randi() % neighbors.size()]
		last_empty = _empty
		_swap_grid(pick)

	# Si por casualidad quedó resuelto tras mezclar, hacer un movimiento más
	if _is_grid_solved():
		var final_neighbors := _get_movable_neighbors(Vector2i(-1, -1))
		if not final_neighbors.is_empty():
			_swap_grid(final_neighbors[0])

func _get_movable_neighbors(exclude: Vector2i) -> Array:
	var result := []
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for d in dirs:
		var n: Vector2i = _empty + d
		if n.x >= 0 and n.x <= 2 and n.y >= 0 and n.y <= 2 and n != exclude:
			if _grid[n.y][n.x] != 0:
				result.append(n)
	return result

func _swap_grid(from: Vector2i) -> void:
	var num: int = _grid[from.y][from.x]
	_grid[_empty.y][_empty.x] = num
	_grid[from.y][from.x] = 0
	_empty = from

# ─── Input ───────────────────────────────────────────────────────────────────
func _input(event: InputEvent) -> void:
	if is_solved:
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				_holding_5 = false
				return

			var local_pos := to_local(get_global_mouse_position())
			var grid_pos := _local_to_grid(local_pos)
			if grid_pos.x == -1:
				return

			# Consumir el click para que no dispare mientras interactúa con el puzzle
			get_viewport().set_input_as_handled()

			# Verificar si se presionó sobre la pieza 5
			var p5_grid := _find_piece(5)
			if p5_grid == grid_pos:
				_holding_5 = true
				_hold_timer = 0.0

			# Mover la pieza si no hay animación en curso
			if not _is_animating:
				_try_move(grid_pos)

# ─── Process (Hold de 5 segundos en pieza 5) ─────────────────────────────────
func _process(delta: float) -> void:
	if is_solved:
		return

	if _holding_5:
		var still_pressing := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		if not still_pressing:
			_holding_5 = false
			return

		_hold_timer += delta
		if _hold_timer >= HOLD_TIME:
			_holding_5 = false
			_auto_solve()

# ─── Mover pieza ─────────────────────────────────────────────────────────────
func _try_move(clicked: Vector2i) -> void:
	var num: int = _grid[clicked.y][clicked.x]
	if num == 0:
		return

	# Debe ser adyacente ortogonalmente al espacio vacío
	var diff := clicked - _empty
	if abs(diff.x) + abs(diff.y) != 1:
		return

	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()

	var target_pos := _grid_to_local(_empty)
	_swap_grid(clicked)

	_is_animating = true
	var tw := create_tween()
	tw.tween_property(_sprites[num], "position", target_pos, TWEEN_DUR) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_on_move_finished)

func _on_move_finished() -> void:
	_is_animating = false
	if _is_grid_solved():
		is_solved = true
		emit_signal("puzzle_solved")

# ─── Verificar solución ──────────────────────────────────────────────────────
func _is_grid_solved() -> bool:
	for r in range(3):
		for c in range(3):
			var expected := r * 3 + c + 1
			if expected == _removed_piece:
				if _grid[r][c] != 0:
					return false
			else:
				if _grid[r][c] != expected:
					return false
	return true

func _find_piece(num: int) -> Vector2i:
	for r in range(3):
		for c in range(3):
			if _grid[r][c] == num:
				return Vector2i(c, r)
	return Vector2i(-1, -1)

# ─── Auto-resolver con animación ─────────────────────────────────────────────
func _auto_solve() -> void:
	is_solved = true
	_is_animating = true

	_reset_grid_to_solved()

	var tw := create_tween().set_parallel(true)
	for r in range(3):
		for c in range(3):
			var expected := r * 3 + c + 1
			if expected == _removed_piece:
				continue
			if expected in _sprites:
				var target := _grid_to_local(Vector2i(c, r))
				tw.tween_property(_sprites[expected], "position", target, 0.5) \
					.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	tw.chain().tween_callback(_on_auto_solve_finished)

func _on_auto_solve_finished() -> void:
	_is_animating = false
	emit_signal("puzzle_solved")
