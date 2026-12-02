extends Area2D

signal checkpoint_reached(checkpoint_name: String)

@export var is_active: bool = true
@export var heal_amount: int = -1 # -1 = toda la vida (max_health)

var _base_y: float = 0.0
var _time: float = 0.0
const FLOAT_AMPLITUDE: float = 3.0
const FLOAT_SPEED: float = 3.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

func _ready() -> void:
	_base_y = position.y
	
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

	# Si ya fue recogido en esta sesión en este nivel, eliminarlo
	var gm = get_node_or_null("/root/GameManager")
	var cur_path: String = _get_current_scene_path()
	if gm and gm.has_method("ensure_scene_checkpoint_state"):
		gm.ensure_scene_checkpoint_state(cur_path)
	if gm and gm.has_method("is_checkpoint_collected") and gm.is_checkpoint_collected(cur_path, name):
		queue_free()
		return

	_update_active_state()

func _get_current_scene_path() -> String:
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		return get_tree().current_scene.scene_file_path
	return ""

func set_active(active: bool) -> void:
	is_active = active
	_update_active_state()

func activate() -> void:
	set_active(true)

func _update_active_state() -> void:
	visible = is_active
	monitoring = is_active
	monitorable = is_active
	if collision_shape:
		collision_shape.set_deferred("disabled", not is_active)

func _process(delta: float) -> void:
	if not is_active:
		return
	_time += delta
	position.y = _base_y + sin(_time * FLOAT_SPEED) * FLOAT_AMPLITUDE

func _on_body_entered(body: Node2D) -> void:
	if not is_active:
		return
	if not (body is CharacterBody2D) and not body.is_in_group("player"):
		return

	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_coin_collect"):
		gm.play_sfx_coin_collect()

	# 1. Subir la vida del jugador
	if body.has_method("heal"):
		body.heal(heal_amount)
	elif "current_health" in body and "max_health" in body:
		body.current_health = body.max_health
		if body.has_method("_get_player_hud"):
			var hud = body._get_player_hud()
			if hud and hud.has_method("_update_health"):
				hud._update_health()

	# 2. Registrar checkpoint en GameManager para respawn
	var cur_path: String = _get_current_scene_path()
	if gm and gm.has_method("set_checkpoint"):
		gm.set_checkpoint(cur_path, global_position, name)

	# 3. Mostrar mensaje verde "Checkpoint alcanzado" en el HUD
	var hud_node: Node = null
	if body.has_method("_get_player_hud"):
		hud_node = body._get_player_hud()
	elif is_inside_tree() and get_tree():
		hud_node = get_tree().get_first_node_in_group("player_hud")

	if hud_node and hud_node.has_method("show_checkpoint_notification"):
		hud_node.show_checkpoint_notification("Checkpoint alcanzado")

	checkpoint_reached.emit(name)
	queue_free()
