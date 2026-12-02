extends CanvasLayer

@export var player_node: NodePath = ""
@export var show_special_coins: bool = false

var pause_menu_active: bool = false:
	set(val):
		pause_menu_active = val
		_refresh_visibility()

var _player: CharacterBody2D = null

# Texturas UI elements spritesheet (256x256)
var _ui_elements: Texture2D = preload("res://assets/sprites/hud/UI elements.png")
var _ammo_texture: Texture2D = preload("res://assets/sprites/items/ammo.png")
var _knife_texture: Texture2D = preload("res://assets/sprites/guns/knife.png")
var _pistol_atlas: AtlasTexture = null

# Regiones del spritesheet UI elements (256x256)
const HEART_FULL_REGION  := Rect2(135, 105, 18, 15)
const HEART_HALF_REGION  := Rect2(167, 105, 18, 15)
const HEART_EMPTY_REGION := Rect2(199, 105, 18, 15)
const SKULL_REGION       := Rect2(130, 66, 28, 29)

# Nodos de corazones (creados dinámicamente)
var _heart_textures: Array[TextureRect] = []
var _horde_icon: TextureRect = null
var _horde_tween: Tween = null

# Referencias a nodos UI de Salud
@onready var health_panel: PanelContainer = $Root/HealthPanel
@onready var health_bar: ProgressBar = get_node_or_null("Root/HealthPanel/HealthHBox/HealthBar")
@onready var health_label: Label = get_node_or_null("Root/HealthPanel/HealthHBox/HealthLabel")

# Referencias a nodos UI de Armas
@onready var weapon_panel: PanelContainer = $Root/PanelContainer
@onready var weapon_icon: TextureRect = $Root/PanelContainer/HBoxContainer/WeaponBox/WeaponIcon
@onready var ammo_icon: TextureRect = $Root/PanelContainer/HBoxContainer/AmmoBox/AmmoIcon
@onready var mag_label: Label = $Root/PanelContainer/HBoxContainer/AmmoBox/MagLabel
@onready var divider_label: Label = $Root/PanelContainer/HBoxContainer/AmmoBox/DividerLabel
@onready var reserve_label: Label = $Root/PanelContainer/HBoxContainer/AmmoBox/ReserveLabel

# Referencias a nodos UI de Monedas
@onready var coin_panel: PanelContainer = $Root/CoinPanel
@onready var common_coin_label: Label = $Root/CoinPanel/CoinVBox/CommonCoinRow/CommonCoinLabel
@onready var special_coin_row: HBoxContainer = $Root/CoinPanel/CoinVBox/SpecialCoinRow
@onready var special_coin_label: Label = $Root/CoinPanel/CoinVBox/SpecialCoinRow/SpecialCoinLabel

# Referencias a nodos UI de Notificación
@onready var restart_panel: PanelContainer = $Root/RestartNotification
@onready var restart_label: Label = $Root/RestartNotification/RestartLabel
@onready var checkpoint_panel: PanelContainer = get_node_or_null("Root/CheckpointNotification")
@onready var checkpoint_label: Label = get_node_or_null("Root/CheckpointNotification/CheckpointLabel")
@onready var death_filter: ColorRect = get_node_or_null("Root/DeathFilter")
@onready var death_menu: CenterContainer = get_node_or_null("Root/DeathMenu")
@onready var death_restart_btn: Button = get_node_or_null("Root/DeathMenu/DeathVBox/ButtonsVBox/RestartBtn")
@onready var death_quit_btn: Button = get_node_or_null("Root/DeathMenu/DeathVBox/ButtonsVBox/QuitBtn")

var _checkpoint_tween: Tween = null
var restart_prompt_active: bool = false

func show_death_filter(duration: float = 2.0) -> void:
	if not death_filter:
		death_filter = get_node_or_null("Root/DeathFilter")
	if death_filter:
		death_filter.visible = true
		death_filter.color = Color(0.75, 0.08, 0.08, 0.0)
		var tween = create_tween()
		tween.tween_property(death_filter, "color", Color(0.75, 0.08, 0.08, 0.35), min(duration * 0.4, 0.8))

func flash_red_filter(duration: float = 1.0) -> void:
	if not death_filter:
		death_filter = get_node_or_null("Root/DeathFilter")
	if death_filter:
		death_filter.visible = true
		death_filter.color = Color(0.75, 0.08, 0.08, 0.0)
		var tween = create_tween()
		tween.tween_property(death_filter, "color", Color(0.75, 0.08, 0.08, 0.35), duration * 0.3)
		tween.tween_property(death_filter, "color", Color(0.75, 0.08, 0.08, 0.0), duration * 0.7)
		tween.tween_callback(func():
			if not (_player and "is_dead" in _player and _player.is_dead):
				death_filter.visible = false
		)

func show_death_menu() -> void:
	if not death_menu:
		death_menu = get_node_or_null("Root/DeathMenu")
	if death_menu:
		death_menu.visible = true
	_refresh_visibility()
	get_tree().paused = true
	Input.set_custom_mouse_cursor(null)
	if death_restart_btn:
		death_restart_btn.grab_focus()

func _on_death_restart_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()
	get_tree().paused = false
	Engine.time_scale = 1.0
	if gm and gm.has_method("restart_current_level"):
		gm.restart_current_level()
	get_tree().reload_current_scene()

func _on_death_quit_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_cancel"):
		gm.play_sfx_cancel()
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func hide_death_filter() -> void:
	if death_filter:
		death_filter.visible = false
		death_filter.color = Color(0.75, 0.08, 0.08, 0.0)

func show_restart_notification(prompt_text: String = "R para reiniciar") -> void:
	restart_prompt_active = true
	if restart_label:
		restart_label.text = prompt_text
	if restart_panel:
		restart_panel.visible = true

func hide_restart_notification() -> void:
	restart_prompt_active = false
	if restart_panel:
		restart_panel.visible = false

func show_checkpoint_notification(text_msg: String = "Checkpoint alcanzado") -> void:
	if not checkpoint_panel:
		checkpoint_panel = get_node_or_null("Root/CheckpointNotification")
	if not checkpoint_label:
		checkpoint_label = get_node_or_null("Root/CheckpointNotification/CheckpointLabel")
	if not checkpoint_panel or not checkpoint_label:
		return

	checkpoint_label.text = text_msg
	checkpoint_panel.visible = true
	checkpoint_panel.modulate.a = 0.0

	if _checkpoint_tween and _checkpoint_tween.is_valid():
		_checkpoint_tween.kill()

	_checkpoint_tween = create_tween()
	_checkpoint_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_checkpoint_tween.tween_property(checkpoint_panel, "modulate:a", 1.0, 0.25).set_ease(Tween.EASE_OUT)
	_checkpoint_tween.tween_interval(2.2)
	_checkpoint_tween.tween_property(checkpoint_panel, "modulate:a", 0.0, 0.5).set_ease(Tween.EASE_IN)
	_checkpoint_tween.tween_callback(func():
		if checkpoint_panel:
			checkpoint_panel.visible = false
	)

func _unhandled_input(event: InputEvent) -> void:
	if restart_prompt_active and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			get_viewport().set_input_as_handled()
			Engine.time_scale = 1.0
			var gm = get_node_or_null("/root/GameManager")
			if gm and gm.has_method("restart_current_level"):
				gm.restart_current_level()
			get_tree().reload_current_scene()

# Cache de estado
var _prev_weapon: String = ""
var _prev_in_mag: int = -999
var _prev_reserve: int = -999
var _prev_common_coins: int = -999
var _prev_special_coins: int = -999

func _ready() -> void:
	# Configurar AtlasTexture para la pistola (oculta la bala suelta del sprite 16x16)
	_pistol_atlas = AtlasTexture.new()
	_pistol_atlas.atlas = preload("res://assets/sprites/guns/pistol.png")
	_pistol_atlas.region = Rect2(0, 0, 16, 10)

	if ammo_icon:
		ammo_icon.texture = _ammo_texture

	if death_menu:
		death_menu.visible = false
	if death_restart_btn and not death_restart_btn.pressed.is_connected(_on_death_restart_pressed):
		death_restart_btn.pressed.connect(_on_death_restart_pressed)
	if death_quit_btn and not death_quit_btn.pressed.is_connected(_on_death_quit_pressed):
		death_quit_btn.pressed.connect(_on_death_quit_pressed)

	add_to_group("player_hud")
	_find_player()
	_setup_heart_ui()
	_setup_horde_icon()

	hide_death_filter()
	_refresh_visibility()
	_update_coins()
	_update_hud(true)
	_update_health()

# --- Corazones UI ---

func _setup_heart_ui() -> void:
	if not health_panel:
		return
	var hbox: HBoxContainer = health_panel.get_node_or_null("HealthHBox") as HBoxContainer
	if not hbox:
		hbox = health_panel.get_node_or_null("HeartsHBox") as HBoxContainer
	if not hbox:
		hbox = HBoxContainer.new()
		hbox.name = "HealthHBox"
		health_panel.add_child(hbox)

	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 6)

	# Ocultar barra de vida legacy y label
	var hp_title = hbox.get_node_or_null("HPTitleLabel")
	if hp_title:
		hp_title.visible = false
	if health_bar:
		health_bar.visible = false
	if health_label:
		health_label.visible = false

	# Limpiar corazones previos
	for c in hbox.get_children():
		if c.name.begins_with("Heart_") or c.name.begins_with("Heart"):
			c.queue_free()
	_heart_textures.clear()

	# Crear 5 TextureRect de corazones (cada uno vale 2 HP, total 10 HP)
	for i in range(5):
		var tr := TextureRect.new()
		tr.name = "Heart_" + str(i)
		tr.custom_minimum_size = Vector2(32, 28)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var atlas := AtlasTexture.new()
		atlas.atlas = _ui_elements
		atlas.region = HEART_FULL_REGION
		tr.texture = atlas
		hbox.add_child(tr)
		_heart_textures.append(tr)

func _update_hearts(cur_hp: int) -> void:
	if _heart_textures.is_empty():
		_setup_heart_ui()
	# Cada corazón = 2 HP. 5 corazones = 10 HP
	for i in range(_heart_textures.size()):
		var tr: TextureRect = _heart_textures[i]
		if not is_instance_valid(tr):
			continue
		var threshold_full: int = (i + 1) * 2  # 2, 4, 6, 8, 10
		var threshold_half: int = i * 2 + 1    # 1, 3, 5, 7, 9
		var atlas: AtlasTexture = tr.texture as AtlasTexture
		if not atlas:
			atlas = AtlasTexture.new()
			atlas.atlas = _ui_elements
			tr.texture = atlas
		if cur_hp >= threshold_full:
			atlas.region = HEART_FULL_REGION
		elif cur_hp >= threshold_half:
			atlas.region = HEART_HALF_REGION
		else:
			atlas.region = HEART_EMPTY_REGION

# --- Ícono de Horda ---

func _setup_horde_icon() -> void:
	if not is_inside_tree():
		return
	var root_node: Control = get_node_or_null("Root") as Control
	if not root_node:
		return
	if root_node.has_node("HordeIcon"):
		_horde_icon = root_node.get_node("HordeIcon") as TextureRect
		return
	_horde_icon = TextureRect.new()
	_horde_icon.name = "HordeIcon"
	var atlas := AtlasTexture.new()
	atlas.atlas = _ui_elements
	atlas.region = SKULL_REGION
	_horde_icon.texture = atlas
	_horde_icon.custom_minimum_size = Vector2(84, 87)
	_horde_icon.size = Vector2(84, 87)
	_horde_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_horde_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_horde_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_horde_icon.anchor_left = 0.5
	_horde_icon.anchor_right = 0.5
	_horde_icon.anchor_top = 0.0
	_horde_icon.anchor_bottom = 0.0
	_horde_icon.offset_left = -42.0
	_horde_icon.offset_right = 42.0
	_horde_icon.offset_top = 40.0
	_horde_icon.offset_bottom = 127.0
	_horde_icon.pivot_offset = Vector2(42.0, 43.5)
	_horde_icon.z_index = 20
	_horde_icon.visible = false
	_horde_icon.modulate = Color(1.0, 1.0, 1.0, 0.0)
	root_node.add_child(_horde_icon)

func show_horde_icon() -> void:
	if not _horde_icon or not is_instance_valid(_horde_icon):
		_setup_horde_icon()
	if not _horde_icon or not is_instance_valid(_horde_icon):
		return
	_horde_icon.visible = true
	_horde_icon.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_horde_icon.scale = Vector2(0.3, 0.3)
	if _horde_tween and _horde_tween.is_valid():
		_horde_tween.kill()
	_horde_tween = create_tween()
	_horde_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_horde_tween.set_parallel(true)
	_horde_tween.tween_property(_horde_icon, "modulate:a", 1.0, 0.35).set_ease(Tween.EASE_OUT)
	_horde_tween.tween_property(_horde_icon, "scale", Vector2(1.25, 1.25), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_horde_tween.chain().tween_property(_horde_icon, "scale", Vector2(1.0, 1.0), 0.15)
	_horde_tween.chain().tween_interval(2.2)
	_horde_tween.chain().tween_property(_horde_icon, "modulate:a", 0.0, 0.5).set_ease(Tween.EASE_IN)
	_horde_tween.chain().tween_callback(func():
		if _horde_icon and is_instance_valid(_horde_icon):
			_horde_icon.visible = false
	)

func _refresh_visibility() -> void:
	var is_main_menu: bool = (get_tree() and get_tree().current_scene and get_tree().current_scene.name == "Main Menu")
	var is_dead_menu: bool = (death_menu != null and death_menu.visible)
	if special_coin_row:
		special_coin_row.visible = show_special_coins or is_main_menu or pause_menu_active
	
	if weapon_panel:
		weapon_panel.visible = (_player != null and not is_main_menu and not pause_menu_active and not is_dead_menu)
	if health_panel:
		health_panel.visible = (_player != null and not is_main_menu and not pause_menu_active and not is_dead_menu)

func _find_player() -> void:
	if not is_inside_tree():
		return
	if not player_node.is_empty():
		_player = get_node_or_null(player_node) as CharacterBody2D
	if not _player and get_tree():
		_player = get_tree().get_first_node_in_group("player") as CharacterBody2D
	if not _player:
		_player = get_node_or_null("../Scott") as CharacterBody2D
	if not _player and get_tree() and get_tree().root:
		_player = get_tree().root.get_node_or_null("Game/Scott") as CharacterBody2D
		if not _player:
			_player = get_tree().root.find_child("Scott", true, false) as CharacterBody2D

func _process(_delta: float) -> void:
	_update_coins()

	var is_main_menu: bool = (get_tree() and get_tree().current_scene and get_tree().current_scene.name == "Main Menu")
	if is_main_menu or pause_menu_active:
		if weapon_panel and weapon_panel.visible:
			weapon_panel.visible = false
		if health_panel and health_panel.visible:
			health_panel.visible = false
		return

	if not _player or not is_instance_valid(_player):
		_find_player()
		if not _player:
			if weapon_panel and weapon_panel.visible:
				weapon_panel.visible = false
			if health_panel and health_panel.visible:
				health_panel.visible = false
			return

	if weapon_panel and not weapon_panel.visible:
		weapon_panel.visible = true
	if health_panel and not health_panel.visible:
		health_panel.visible = true

	_update_hud(false)
	_update_health()

func _update_health() -> void:
	if not _player or not is_instance_valid(_player):
		return
	if not _player.has_method("get_health_info"):
		return
	var h_info: Dictionary = _player.get_health_info()
	var cur_hp: int = int(h_info.get("current", 10))

	# Actualizar corazones del spritesheet
	_update_hearts(cur_hp)

	# Legacy: mantener barra y label si existen y son visibles
	var max_hp: int = int(h_info.get("max", 10))
	if health_bar and health_bar.visible:
		health_bar.max_value = max_hp
		health_bar.value = cur_hp
	if health_label and health_label.visible:
		health_label.text = str(cur_hp) + "/" + str(max_hp)

func _update_coins() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if not gm:
		return
	
	if gm.common_coins != _prev_common_coins:
		_prev_common_coins = gm.common_coins
		if common_coin_label:
			common_coin_label.text = str(gm.common_coins)
	
	if gm.special_coins != _prev_special_coins:
		_prev_special_coins = gm.special_coins
		if special_coin_label:
			special_coin_label.text = str(gm.special_coins)

func _update_hud(force: bool) -> void:
	if not _player or not is_instance_valid(_player):
		return

	var ammo_info: Dictionary = {}
	if _player.has_method("get_ammo_info"):
		ammo_info = _player.get_ammo_info()
	else:
		return

	var current_weapon: String = str(ammo_info.get("weapon", "knife"))
	var is_melee: bool = bool(ammo_info.get("is_melee", true))
	var in_mag: int = int(ammo_info.get("in_mag", 0))
	var reserve: int = int(ammo_info.get("reserve", 0))

	if not force and current_weapon == _prev_weapon and in_mag == _prev_in_mag and reserve == _prev_reserve:
		return

	_prev_weapon = current_weapon
	_prev_in_mag = in_mag
	_prev_reserve = reserve

	# 1. Icono del arma actual
	if weapon_icon:
		if current_weapon == "knife":
			weapon_icon.texture = _knife_texture
		else:
			weapon_icon.texture = _pistol_atlas

	# 2. Indicadores de munición
	if is_melee:
		# Arma cuerpo a cuerpo -> munición ilimitada (∞)
		if mag_label:
			mag_label.text = "∞"
			mag_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
			mag_label.add_theme_font_size_override("font_size", 24)
		if divider_label:
			divider_label.visible = false
		if reserve_label:
			reserve_label.visible = false
	else:
		# Arma de fuego -> cartucho / recámara
		if mag_label:
			mag_label.text = str(in_mag)
			mag_label.add_theme_font_size_override("font_size", 20)
			if in_mag <= 0:
				mag_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
			elif in_mag <= 2:
				mag_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
			else:
				mag_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))

		if divider_label:
			divider_label.visible = true
			divider_label.text = "/"
			divider_label.add_theme_font_size_override("font_size", 16)
			divider_label.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))

		if reserve_label:
			reserve_label.visible = true
			reserve_label.text = str(reserve)
			reserve_label.add_theme_font_size_override("font_size", 16)
			if reserve <= 0:
				reserve_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
			else:
				reserve_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
