extends Node2D

@onready var bg_sprite: Sprite2D = get_node_or_null("Sprite2D")
@onready var bg_sprite2: Sprite2D = get_node_or_null("FondoMenuPz")

@onready var main_center: Control = $CanvasLayer/UI/CenterContainer
@onready var level_select_center: Control = $CanvasLayer/UI/LevelSelectCenter
@onready var controls_modal: Control = $CanvasLayer/UI/ControlsModal

@onready var play_btn: Button = $CanvasLayer/UI/CenterContainer/ButtonsVBox/Play
@onready var level_select_btn: Button = $CanvasLayer/UI/CenterContainer/ButtonsVBox/LevelSelect
@onready var controls_btn: Button = $CanvasLayer/UI/CenterContainer/ButtonsVBox/Controls
@onready var quit_btn: Button = $CanvasLayer/UI/CenterContainer/ButtonsVBox/Quit
@onready var language_btn: Button = $CanvasLayer/UI/CenterContainer/ButtonsVBox/Language

@onready var level1_btn: Button = $CanvasLayer/UI/LevelSelectCenter/VBoxContainer/HBoxContainer/LevelsVBox/Level1Btn
@onready var level2_btn: Button = $CanvasLayer/UI/LevelSelectCenter/VBoxContainer/HBoxContainer/LevelsVBox/Level2Btn
@onready var level3_btn: Button = $CanvasLayer/UI/LevelSelectCenter/VBoxContainer/HBoxContainer/LevelsVBox/Level3Btn
@onready var back_btn: Button = $CanvasLayer/UI/LevelSelectCenter/VBoxContainer/HBoxContainer/LevelsVBox/BackBtn

@onready var preview_texture: TextureRect = $CanvasLayer/UI/LevelSelectCenter/VBoxContainer/HBoxContainer/PreviewPanel/VBoxContainer/PreviewTexture
@onready var preview_label: Label = $CanvasLayer/UI/LevelSelectCenter/VBoxContainer/HBoxContainer/PreviewPanel/VBoxContainer/PreviewLabel

var _preview_tutorial = preload("res://assets/sprites/png/tutorial.png")
var _preview_nucleo = preload("res://assets/sprites/png/nucleo.jpg")
var _preview_morgue = preload("res://assets/sprites/png/morgue.png")

func _ready() -> void:
	Engine.time_scale = 1.0
	_adjust_background()
	if get_viewport():
		if not get_viewport().size_changed.is_connected(_adjust_background):
			get_viewport().size_changed.connect(_adjust_background)
	call_deferred("_adjust_background")

	var music = get_node_or_null("/root/Music")
	if music and music.has_method("play_menu"):
		music.play_menu()

	if main_center:
		main_center.visible = true
	if level_select_center:
		level_select_center.visible = false
	if controls_modal:
		controls_modal.visible = false
		if not controls_modal.closed.is_connected(_on_controls_closed):
			controls_modal.closed.connect(_on_controls_closed)

	if play_btn:
		if not play_btn.pressed.is_connected(_on_play_pressed):
			play_btn.pressed.connect(_on_play_pressed)
		play_btn.grab_focus()

	if level_select_btn and not level_select_btn.pressed.is_connected(_on_level_select_pressed):
		level_select_btn.pressed.connect(_on_level_select_pressed)

	if controls_btn and not controls_btn.pressed.is_connected(_on_controls_pressed):
		controls_btn.pressed.connect(_on_controls_pressed)

	if quit_btn and not quit_btn.pressed.is_connected(_on_quit_pressed):
		quit_btn.pressed.connect(_on_quit_pressed)

	# Configuración del idioma
	if language_btn and not language_btn.pressed.is_connected(_on_language_pressed):
		language_btn.pressed.connect(_on_language_pressed)

	var language_manager = get_node_or_null("/root/LanguageManager")

	if language_manager:
		if not language_manager.language_changed.is_connected(_update_language):
			language_manager.language_changed.connect(_update_language)

	_update_language()

	# Niveles
	if level1_btn:
		level1_btn.pressed.connect(func(): _start_level("res://scenes/5_tutorial.tscn"))
		level1_btn.mouse_entered.connect(func(): _update_preview("Nivel 1: Tutorial", _preview_tutorial))
		level1_btn.focus_entered.connect(func(): _update_preview("Nivel 1: Tutorial", _preview_tutorial))

	if level2_btn:
		level2_btn.pressed.connect(func(): _start_level("res://scenes/3_morgue.tscn"))
		level2_btn.mouse_entered.connect(func(): _update_preview("Nivel 2: Morgue", _preview_morgue))
		level2_btn.focus_entered.connect(func(): _update_preview("Nivel 2: Morgue", _preview_morgue))

	if level3_btn:
		level3_btn.pressed.connect(func(): _start_level("res://scenes/2_nucleo.tscn"))
		level3_btn.mouse_entered.connect(func(): _update_preview("Nivel 3: Núcleo", _preview_nucleo))
		level3_btn.focus_entered.connect(func(): _update_preview("Nivel 3: Núcleo", _preview_nucleo))

	if back_btn and not back_btn.pressed.is_connected(_on_back_pressed):
		back_btn.pressed.connect(_on_back_pressed)

func _on_language_pressed() -> void:
	var language_manager = get_node_or_null("/root/LanguageManager")
	if language_manager:
		language_manager.toggle_language()
		var gm = get_node_or_null("/root/GameManager")
		if gm and gm.has_method("play_sfx_confirm"):
			gm.play_sfx_confirm()

func _update_language(_language: String = "") -> void:
	var language_manager = get_node_or_null("/root/LanguageManager")
	var english : bool = language_manager != null and not language_manager.is_spanish()
	if play_btn: play_btn.text = "Play" if english else "Jugar"
	if level_select_btn: level_select_btn.text = "Select Level" if english else "Seleccionar Nivel"
	if controls_btn: controls_btn.text = "Settings / Controls" if english else "Configuración / Controles"
	if quit_btn: quit_btn.text = "Quit" if english else "Salir"
	if language_btn: language_btn.text = "Language: English" if english else "Idioma: Español"
	if level_select_center:
		var title = level_select_center.get_node_or_null("VBoxContainer/Title")
		if title: title.text = "SELECT LEVEL" if english else "SELECCIONAR NIVEL"
	if level1_btn: level1_btn.text = "Level 1: Tutorial" if english else "Nivel 1: Tutorial"
	if level2_btn: level2_btn.text = "Level 2: Morgue" if english else "Nivel 2: Morgue"
	if level3_btn: level3_btn.text = "Level 3: Core" if english else "Nivel 3: Núcleo"
	if back_btn: back_btn.text = "Back" if english else "Volver"
	if level_select_center and level_select_center.visible:
		_update_preview("Level 1: Tutorial" if english else "Nivel 1: Tutorial", _preview_tutorial)

func _update_preview(level_title: String, preview_tex: Texture2D = null) -> void:
	if preview_label:
		preview_label.text = level_title
	if preview_texture:
		if preview_tex:
			preview_texture.texture = preview_tex
		elif _preview_tutorial:
			preview_texture.texture = _preview_tutorial

func _on_play_pressed() -> void:
	_start_level("res://scenes/5_tutorial.tscn")

func _start_level(scene_path: String) -> void:
	Engine.time_scale = 1.0
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()

	var is_lab: bool = scene_path.ends_with("5_tutorial.tscn") or scene_path.ends_with("tutorial.tscn")
	var is_morgue_or_nucleo: bool = scene_path.ends_with("3_morgue.tscn") or scene_path.ends_with("2_nucleo.tscn")

	if is_lab:
		if gm and gm.has_method("reset_lab_inventory"):
			gm.reset_lab_inventory()
	elif is_morgue_or_nucleo:
		if gm and gm.has_method("setup_morgue_or_nucleo_inventory"):
			gm.setup_morgue_or_nucleo_inventory()

	if ResourceLoader.exists(scene_path):
		get_tree().change_scene_to_file(scene_path)
	elif ResourceLoader.exists("res://scenes/5_tutorial.tscn"):
		get_tree().change_scene_to_file("res://scenes/5_tutorial.tscn")

func _on_level_select_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()
	if main_center:
		main_center.visible = false
	if level_select_center:
		level_select_center.visible = true
	_update_preview("Nivel 1: Tutorial", _preview_tutorial)
	if level1_btn:
		level1_btn.grab_focus()

func _on_back_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_cancel"):
		gm.play_sfx_cancel()
	if level_select_center:
		level_select_center.visible = false
	if main_center:
		main_center.visible = true
	if level_select_btn:
		level_select_btn.grab_focus()

func _on_controls_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()
	if controls_modal:
		controls_modal.abrir()

func _on_controls_closed() -> void:
	if controls_btn:
		controls_btn.grab_focus()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if controls_modal and controls_modal.visible:
				controls_modal.cerrar()
				get_viewport().set_input_as_handled()
				return
			if level_select_center and level_select_center.visible:
				_on_back_pressed()
				get_viewport().set_input_as_handled()
				return

func _on_quit_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_cancel"):
		gm.play_sfx_cancel()
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED:
		_adjust_background()

func _adjust_background() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return

	# Escalar Sprite2D principal (fondo viejo)
	if bg_sprite and is_instance_valid(bg_sprite) and bg_sprite.texture:
		bg_sprite.position = vp_size / 2.0
		var tex_size: Vector2 = bg_sprite.texture.get_size()
		if tex_size.x > 0.0 and tex_size.y > 0.0:
			var scale_x: float = vp_size.x / tex_size.x
			var scale_y: float = vp_size.y / tex_size.y
			var max_scale: float = maxf(scale_x, scale_y)
			bg_sprite.scale = Vector2(max_scale, max_scale)

	# Escalar FondoMenuPz (sprite de 1.5.0)
	if bg_sprite2 and is_instance_valid(bg_sprite2) and bg_sprite2.texture:
		bg_sprite2.position = vp_size / 2.0
		var tex_size2: Vector2 = bg_sprite2.texture.get_size()
		if tex_size2.x > 0.0 and tex_size2.y > 0.0:
			var scale_x2: float = vp_size.x / tex_size2.x
			var scale_y2: float = vp_size.y / tex_size2.y
			var max_scale2: float = maxf(scale_x2, scale_y2)
			bg_sprite2.scale = Vector2(max_scale2, max_scale2)
