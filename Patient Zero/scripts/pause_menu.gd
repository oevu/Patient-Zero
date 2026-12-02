extends CanvasLayer

signal opened
signal closed

@onready var resume_btn: Button = get_node_or_null("Overlay/CenterContainer/HBoxContainer/VBoxContainer/ButtonsVBox/ResumeBtn")
@onready var restart_btn: Button = get_node_or_null("Overlay/CenterContainer/HBoxContainer/VBoxContainer/ButtonsVBox/RestartBtn")
@onready var controls_btn: Button = get_node_or_null("Overlay/CenterContainer/HBoxContainer/VBoxContainer/ButtonsVBox/ControlsBtn")
@onready var main_menu_btn: Button = get_node_or_null("Overlay/CenterContainer/HBoxContainer/VBoxContainer/ButtonsVBox/MainMenuBtn")
@onready var language_btn: Button = get_node_or_null("Overlay/CenterContainer/HBoxContainer/VBoxContainer/ButtonsVBox/LanguageBtn")
@onready var minimap_texture: TextureRect = get_node_or_null("Overlay/CenterContainer/HBoxContainer/MinimapPanel/MinimapVBox/MinimapTexture")
@onready var minimap_label: Label = get_node_or_null("Overlay/CenterContainer/HBoxContainer/MinimapPanel/MinimapVBox/MinimapLabel")
@onready var controls_modal: Control = get_node_or_null("Overlay/ControlsModal")

var _preview_tutorial = preload("res://assets/sprites/png/tutorial.png")
var _preview_morgue = preload("res://assets/sprites/png/morgue.png")
var _preview_nucleo = preload("res://assets/sprites/png/nucleo.jpg")

var _player_hud: CanvasLayer = null

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("pause_menu")

	if not resume_btn:
		resume_btn = find_child("ResumeBtn", true, false)
	if not restart_btn:
		restart_btn = find_child("RestartBtn", true, false)
	if not controls_btn:
		controls_btn = find_child("ControlsBtn", true, false)
	if not main_menu_btn:
		main_menu_btn = find_child("MainMenuBtn", true, false)
	if not minimap_texture:
		minimap_texture = find_child("MinimapTexture", true, false)
	if not minimap_label:
		minimap_label = find_child("MinimapLabel", true, false)
	if not controls_modal:
		controls_modal = find_child("ControlsModal", true, false)

	if resume_btn and not resume_btn.pressed.is_connected(_on_resume_pressed):
		resume_btn.pressed.connect(_on_resume_pressed)
	if restart_btn and not restart_btn.pressed.is_connected(_on_restart_pressed):
		restart_btn.pressed.connect(_on_restart_pressed)
	if controls_btn and not controls_btn.pressed.is_connected(_on_controls_pressed):
		controls_btn.pressed.connect(_on_controls_pressed)
	if main_menu_btn and not main_menu_btn.pressed.is_connected(_on_main_menu_pressed):
		main_menu_btn.pressed.connect(_on_main_menu_pressed)
	if language_btn and not language_btn.pressed.is_connected(_on_language_pressed):
		language_btn.pressed.connect(_on_language_pressed)
	var language_manager = get_node_or_null("/root/LanguageManager")
	if language_manager:
		if not language_manager.language_changed.is_connected(_update_language):
			language_manager.language_changed.connect(_update_language)
	_update_language()
	if controls_modal and not controls_modal.closed.is_connected(_on_controls_closed):
		controls_modal.closed.connect(_on_controls_closed)

	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.get("open_pause_on_reload") == true:
		gm.open_pause_on_reload = false
		call_deferred("abrir")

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
	if resume_btn: resume_btn.text = "Resume" if english else "Reanudar"
	if restart_btn: restart_btn.text = "Restart" if english else "Reiniciar"
	if controls_btn: controls_btn.text = "Settings / Controls" if english else "Configuración / Controles"
	if main_menu_btn: main_menu_btn.text = "Main Menu" if english else "Menú Principal"
	if language_btn: language_btn.text = "Language: English" if english else "Idioma: Español"
	var title = find_child("Title", true, false)
	if title: title.text = "PAUSED" if english else "PAUSA"
	var header = find_child("MinimapHeader", true, false)
	if header: header.text = "MAP" if english else "MAPA"
	if minimap_label: minimap_label.text = "Current Level" if english else "Nivel Actual"

func _find_player_hud() -> CanvasLayer:
	if _player_hud and is_instance_valid(_player_hud):
		return _player_hud
	if is_inside_tree() and get_tree():
		_player_hud = get_tree().get_first_node_in_group("player_hud") as CanvasLayer
		if not _player_hud and get_tree().current_scene:
			_player_hud = get_tree().current_scene.find_child("PlayerHUD", true, false) as CanvasLayer
	return _player_hud

func _update_minimap() -> void:
	if not minimap_texture:
		minimap_texture = find_child("MinimapTexture", true, false)
	if not minimap_label:
		minimap_label = find_child("MinimapLabel", true, false)
	if not minimap_texture:
		return

	var scene_path: String = ""
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		scene_path = get_tree().current_scene.scene_file_path if get_tree().current_scene.scene_file_path else ""

	var cur_scene: Node = get_tree().current_scene if (is_inside_tree() and get_tree()) else null
	var is_morgue: bool = scene_path.ends_with("3_morgue.tscn") or (cur_scene != null and (cur_scene.has_node("escaleras 1") or cur_scene.has_node("escaleras 2")))
	var is_tutorial: bool = scene_path.ends_with("5_tutorial.tscn") or (cur_scene != null and cur_scene.has_node("textos/texto codigo"))
	var is_nucleo: bool = scene_path.ends_with("2_nucleo.tscn") or (cur_scene != null and cur_scene.name == "Game" and cur_scene.get_node_or_null("bloqueos/bloqueo 2") != null and not is_tutorial)

	if is_tutorial:
		minimap_texture.texture = _preview_tutorial
		if minimap_label:
			minimap_label.text = "Nivel 1: Tutorial"
	elif is_morgue:
		minimap_texture.texture = _preview_morgue
		if minimap_label:
			minimap_label.text = "Nivel 2: Morgue"
	elif is_nucleo:
		minimap_texture.texture = _preview_nucleo
		if minimap_label:
			minimap_label.text = "Nivel 3: Núcleo"
	else:
		minimap_texture.texture = _preview_tutorial
		if minimap_label:
			minimap_label.text = "Minimapa"

func abrir() -> void:
	if visible:
		return
	_update_minimap()
	visible = true
	get_tree().paused = true

	# Notificar a PlayerHUD para mostrar las monedas especiales mientras está en pausa
	var hud = _find_player_hud()
	if hud and "pause_menu_active" in hud:
		hud.pause_menu_active = true

	# Asegurar que el cursor esté visible
	Input.set_custom_mouse_cursor(null)

	if resume_btn:
		resume_btn.grab_focus()

	opened.emit()

func cerrar() -> void:
	if not visible:
		return
	if controls_modal and controls_modal.visible:
		controls_modal.cerrar()
	visible = false
	get_tree().paused = false

	# Notificar a PlayerHUD para restaurar visibilidad de monedas especiales
	var hud = _find_player_hud()
	if hud and "pause_menu_active" in hud:
		hud.pause_menu_active = false

	closed.emit()

func toggle() -> void:
	if visible:
		cerrar()
	else:
		abrir()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if controls_modal and controls_modal.visible:
				controls_modal.cerrar()
				get_viewport().set_input_as_handled()
				return
			var gm = get_node_or_null("/root/GameManager")
			if gm and gm.has_method("play_sfx_cancel"):
				gm.play_sfx_cancel()
			cerrar()
			get_viewport().set_input_as_handled()

func _on_controls_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()
	if controls_modal:
		controls_modal.abrir()

func _on_controls_closed() -> void:
	if visible and controls_btn:
		controls_btn.grab_focus()

func _on_resume_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()
	cerrar()

func _on_restart_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()
	get_tree().paused = false
	Engine.time_scale = 1.0
	var hud = _find_player_hud()
	if hud and "pause_menu_active" in hud:
		hud.pause_menu_active = false
	if gm and gm.has_method("restart_current_level"):
		gm.restart_current_level()
	get_tree().reload_current_scene()

func _on_main_menu_pressed() -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()
	get_tree().paused = false
	Engine.time_scale = 1.0
	var hud = _find_player_hud()
	if hud and "pause_menu_active" in hud:
		hud.pause_menu_active = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
