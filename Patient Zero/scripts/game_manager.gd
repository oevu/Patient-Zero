extends Node

signal common_coins_changed(new_amount: int)
signal special_coins_changed(new_amount: int)
signal level_completed(level_id: String)
signal next_level_unlocked(level_id: String)

var common_coins: int = 0
var special_coins: int = 0

# Registra qué niveles ya otorgaron su moneda especial (solo 1 por nivel)
var completed_levels: Dictionary = {}

# Progreso del laboratorio actual
var floor_3_coin_collected: bool = false
var is_next_level_unlocked: bool = false

# Control de monedas recogidas específicamente en Nivel Núcleo
var nucleo_coins_collected: int = 0
var nucleo_coin_1_collected: bool = false
var nucleo_coin_2_collected: bool = false

# Control de monedas recogidas en Nivel Morgue
var morgue_coin_1_collected: bool = false
var morgue_coin_2_collected: bool = false

# Checkpoints
var active_checkpoints: Dictionary = {} # scene_path -> { "position": Vector2, "name": String }
var collected_checkpoints: Dictionary = {} # scene_path -> Array[String]
var nucleo_slide_puzzle_solved: bool = false
var nucleo_horde_completed: bool = false

# Estado interno del nivel actual para decidir si los checkpoints se conservan
# (respawn tras morir/reiniciar) o se reinician (entrada nueva al nivel).
var _checkpoint_scene_instance: int = 0
var _checkpoint_respawn_pending: bool = false
var _checkpoint_respawn_scene: String = ""

var coins_at_level_start: int = 0
var open_pause_on_reload: bool = false

# Inventario persistente del jugador
var player_inventory: Dictionary = {
	"has_pistol": false,
	"current_weapon": "knife",
	"pistol_ammo_in_mag": 6,
	"pistol_ammo_reserve": 12,
	"pending_ammo": 0
}

# Sistema de Efectos de Sonido (SFX)
var _sfx_streams: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
const SFX_POOL_SIZE: int = 16

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_sfx()

func _init_sfx() -> void:
	_sfx_streams = {
		"cancel": preload("res://assets/sfx/Cancel 1.wav"),
		"confirm": preload("res://assets/sfx/Confirm 1.wav"),
		"knife_attack": preload("res://assets/sfx/Attack player knife.wav"),
		"bullet_hit": preload("res://assets/sfx/Bullet hit.wav"),
		"coin_collect": preload("res://assets/sfx/Coin collect.wav"),
		"player_death": preload("res://assets/sfx/Death player.wav"),
		"player_hit": preload("res://assets/sfx/Hit player.wav"),
		"player_jump": preload("res://assets/sfx/Jump player.wav"),
		"zombie_spawn": preload("res://assets/sfx/Spawn zombie.wav"),
		"reload": preload("res://assets/sfx/Reload.wav"),
		"shot": preload("res://assets/sfx/Shot.ogg"),
	}
	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_sfx_pool.append(player)

func play_sfx(sound_name: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if not _sfx_streams.has(sound_name):
		return
	var stream: AudioStream = _sfx_streams[sound_name]
	if not stream:
		return

	var available_player: AudioStreamPlayer = null
	for p in _sfx_pool:
		if not p.playing:
			available_player = p
			break

	if not available_player and not _sfx_pool.is_empty():
		available_player = _sfx_pool[0]

	if available_player:
		available_player.stream = stream
		available_player.volume_db = volume_db
		available_player.pitch_scale = pitch_scale
		available_player.play()

func play_sfx_cancel() -> void:
	play_sfx("cancel")

func play_sfx_confirm() -> void:
	play_sfx("confirm")

func play_sfx_knife_attack() -> void:
	play_sfx("knife_attack")

func play_sfx_bullet_hit() -> void:
	play_sfx("bullet_hit")

func play_sfx_coin_collect() -> void:
	play_sfx("coin_collect")

func play_sfx_player_death() -> void:
	play_sfx("player_death")

func play_sfx_player_hit() -> void:
	play_sfx("player_hit")

func play_sfx_player_jump() -> void:
	play_sfx("player_jump")

func play_sfx_zombie_spawn() -> void:
	play_sfx("zombie_spawn")

func play_sfx_reload() -> void:
	play_sfx("reload")

func play_sfx_shot() -> void:
	play_sfx("shot")

func save_player_inventory(inv: Dictionary) -> void:
	player_inventory = inv.duplicate()

func get_player_inventory() -> Dictionary:
	return player_inventory

func reset_player_inventory() -> void:
	player_inventory = {
		"has_pistol": false,
		"current_weapon": "knife",
		"pistol_ammo_in_mag": 0,
		"pistol_ammo_reserve": 0,
		"pending_ammo": 0
	}

func reset_lab_inventory() -> void:
	reset_player_inventory()
	var lab_key = _normalize_scene_path("res://scenes/5_tutorial.tscn")
	active_checkpoints.erase(lab_key)
	collected_checkpoints.erase(lab_key)

func setup_morgue_or_nucleo_inventory() -> void:
	if not player_inventory.get("has_pistol", false):
		player_inventory = {
			"has_pistol": true,
			"current_weapon": "pistol",
			"pistol_ammo_in_mag": 6,
			"pistol_ammo_reserve": 12,
			"pending_ammo": 0
		}

func reset_game_data() -> void:
	Engine.time_scale = 1.0
	common_coins = 0
	special_coins = 0
	completed_levels.clear()
	floor_3_coin_collected = false
	nucleo_coins_collected = 0
	nucleo_coin_1_collected = false
	nucleo_coin_2_collected = false
	morgue_coin_1_collected = false
	morgue_coin_2_collected = false
	active_checkpoints.clear()
	collected_checkpoints.clear()
	nucleo_slide_puzzle_solved = false
	nucleo_horde_completed = false
	coins_at_level_start = 0
	_checkpoint_scene_instance = 0
	_checkpoint_respawn_pending = false
	_checkpoint_respawn_scene = ""
	reset_player_inventory()
	common_coins_changed.emit(0)
	special_coins_changed.emit(0)

func set_checkpoint(scene_path: String, pos: Vector2, cp_name: String) -> void:
	var key: String = _normalize_scene_path(scene_path)
	active_checkpoints[key] = { "position": pos, "name": cp_name }
	if not collected_checkpoints.has(key):
		collected_checkpoints[key] = []
	if not collected_checkpoints[key].has(cp_name):
		collected_checkpoints[key].append(cp_name)
	print("[GameManager] Checkpoint '", cp_name, "' guardado en ", pos, " para ", key)

func get_checkpoint_for_scene(scene_path: String) -> Vector2:
	var key: String = _normalize_scene_path(scene_path)
	if active_checkpoints.has(key):
		return active_checkpoints[key].get("position", Vector2.ZERO)
	return Vector2.ZERO

func is_checkpoint_collected(scene_path: String, cp_name: String) -> bool:
	var key: String = _normalize_scene_path(scene_path)
	if collected_checkpoints.has(key):
		return collected_checkpoints[key].has(cp_name)
	return false

# Se llama al iniciar Scott y cada checkpoint. Detecta si es la primera carga
# de esta instancia de escena; en ese caso limpia los checkpoints del nivel,
# salvo que la carga sea un respawn tras morir o reiniciar (ahí se conservan).
func ensure_scene_checkpoint_state(scene_path: String) -> void:
	var scene: Node = get_tree().current_scene if get_tree() else null
	var instance_id: int = scene.get_instance_id() if scene else 0
	if instance_id == _checkpoint_scene_instance:
		return

	_checkpoint_scene_instance = instance_id
	var key: String = _normalize_scene_path(scene_path)
	var is_respawn: bool = _checkpoint_respawn_pending and key == _checkpoint_respawn_scene
	_checkpoint_respawn_pending = false
	_checkpoint_respawn_scene = ""

	if not is_respawn:
		active_checkpoints.erase(key)
		collected_checkpoints.erase(key)

func _normalize_scene_path(path: String) -> String:
	if path.is_empty():
		return ""
	var file_name: String = path.get_file()
	if not file_name.is_empty():
		return file_name
	return path

func record_level_start() -> void:
	Engine.time_scale = 1.0
	coins_at_level_start = common_coins
	nucleo_coins_collected = 0
	nucleo_coin_1_collected = false
	nucleo_coin_2_collected = false
	morgue_coin_1_collected = false
	morgue_coin_2_collected = false

func restart_current_level() -> void:
	Engine.time_scale = 1.0
	var cur_scene: Node = get_tree().current_scene if get_tree() else null
	_checkpoint_respawn_scene = _normalize_scene_path(cur_scene.scene_file_path) if cur_scene else ""
	_checkpoint_respawn_pending = true
	common_coins = coins_at_level_start
	nucleo_coins_collected = 0
	nucleo_coin_1_collected = false
	nucleo_coin_2_collected = false
	morgue_coin_1_collected = false
	morgue_coin_2_collected = false
	common_coins_changed.emit(common_coins)

func on_coin_collected(coin_node: Node) -> void:
	var cur_scene: Node = get_tree().current_scene if get_tree() else null
	var is_morgue: bool = false
	var is_nucleo: bool = false
	if cur_scene:
		if cur_scene.scene_file_path.ends_with("3_morgue.tscn") or cur_scene.has_node("escaleras 1"):
			is_morgue = true
		elif cur_scene.scene_file_path.ends_with("2_nucleo.tscn"):
			is_nucleo = true
		elif cur_scene.name == "Game" and cur_scene.get_node_or_null("bloqueos/bloqueo 2") != null:
			if not cur_scene.has_node("escaleras 1") and not cur_scene.has_node("textos/texto codigo"):
				is_nucleo = true

	if is_nucleo and coin_node:
		nucleo_coins_collected += 1
		if coin_node.name == "pickup_common_coin":
			nucleo_coin_1_collected = true
		elif coin_node.name == "pickup_common_coin2":
			nucleo_coin_2_collected = true
	elif is_morgue and coin_node:
		if coin_node.name == "pickup_common_coin":
			morgue_coin_1_collected = true
		elif coin_node.name == "pickup_common_coin2":
			morgue_coin_2_collected = true

func add_common_coins(amount: int = 1) -> void:
	common_coins += amount
	common_coins_changed.emit(common_coins)

func unlock_next_level(level_id: String = "nivel_1") -> void:
	is_next_level_unlocked = true
	next_level_unlocked.emit(level_id)

func complete_level(level_id: String) -> bool:
	# Retorna true si se le otorgó una nueva special coin, false si ya se había completado antes
	if completed_levels.has(level_id):
		return false
	completed_levels[level_id] = true
	special_coins += 1
	special_coins_changed.emit(special_coins)
	level_completed.emit(level_id)
	return true

func has_completed_level(level_id: String) -> bool:
	return completed_levels.get(level_id, false)

func reset_coins_for_debug() -> void:
	common_coins = 0
	special_coins = 0
	completed_levels.clear()
	floor_3_coin_collected = false
	common_coins_changed.emit(0)
	special_coins_changed.emit(0)
