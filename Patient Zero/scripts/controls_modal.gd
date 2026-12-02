extends Control

signal closed

@onready var volver_btn: Button = $CenterContainer/PanelContainer/VBoxContainer/VolverBtn

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	if volver_btn and not volver_btn.pressed.is_connected(_on_volver_pressed):
		volver_btn.pressed.connect(_on_volver_pressed)
	var language_manager = get_node_or_null("/root/LanguageManager")
	if language_manager:
		if not language_manager.language_changed.is_connected(_update_language):
			language_manager.language_changed.connect(_update_language)
	_update_language()

func _update_language(_language: String = "") -> void:
	var manager = get_node_or_null("/root/LanguageManager")
	var english : bool = manager != null and not manager.is_spanish()
	var translations := {
		"Title": ["CONTROLS", "CONTROLES"],
		"CardMovimiento/VBox/Header": ["MOVEMENT", "MOVIMIENTO"],
		"CardMovimiento/VBox/Row1/Desc1": ["Move", "Moverse"],
		"CardMovimiento/VBox/Row2/Desc2": ["Jump", "Saltar"],
		"CardMovimiento/VBox/Row3/Desc3": ["Climb / Descend stairs", "Subir / Bajar escaleras"],
		"CardCombate/VBox/Header": ["COMBAT", "COMBATE"],
		"CardCombate/VBox/Row1/Desc1": ["Attack / Shoot", "Atacar / Disparar"],
		"CardCombate/VBox/Row2/Desc2": ["Reload pistol", "Recargar pistola"],
		"CardCombate/VBox/Row3/Desc3": ["Knife / Pistol", "Cuchillo / Pistola"],
		"CardInteraccion/VBox/Header": ["INTERACTION", "INTERACCIÓN"],
		"CardInteraccion/VBox/Row1/Desc1": ["Interact / Puzzles", "Interactuar / Puzzles"],
		"CardInteraccion/VBox/Row2/Desc2": ["Door code (Numpad)", "Código de puerta (Numpad)"],
		"CardInteraccion/VBox/Row3/Desc3": ["Aim and use objects", "Apuntar y accionar objetos"],
		"CardSistema/VBox/Header": ["MENUS AND SYSTEM", "MENÚS Y SISTEMA"],
		"CardSistema/VBox/Row1/Desc1": ["Pause / Back / Close", "Pausar / Volver / Cerrar"],
		"CardSistema/VBox/Row2/Desc2": ["Accept / Select", "Aceptar / Seleccionar"],
		"CardSistema/VBox/Row3/Desc3": ["Restart level after death", "Reiniciar nivel al morir"],
		"NoteLabel": ["* Tip: Use W and SPACE to jump; W and S to climb stairs.", "* Consejo: Con W y ESPACIO brincas; con W y S subes o bajas escaleras."],
		"VolverBtn": ["Back", "Volver"]
	}
	for node_path in translations:
		var label = get_node_or_null("CenterContainer/PanelContainer/VBoxContainer/" + node_path)
		if label:
			label.text = translations[node_path][0 if english else 1]

func abrir() -> void:
	visible = true
	if volver_btn:
		volver_btn.grab_focus()

func cerrar() -> void:
	if not visible:
		return
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_cancel"):
		gm.play_sfx_cancel()
	visible = false
	closed.emit()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			cerrar()
			get_viewport().set_input_as_handled()

func _on_volver_pressed() -> void:
	cerrar()
