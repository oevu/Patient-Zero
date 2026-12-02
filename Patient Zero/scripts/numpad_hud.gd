extends Node2D

# ─── Señal emitida cuando se introduce el código correcto ────────────────────
signal codigo_correcto
signal cerrado

var codigo_secreto := "511"
const MAX_DIGITOS    := 3

var _entrada := ""

# ── Referencias a nodos (se buscan en _ready) ────────────────────────────────
@onready var sprite      : Sprite2D = $Sprite2D   # imagen del numpad (scale 0.5)
var hint_label           : Label    = null        # label que muestra la entrada (se crea en _ready)

# Posición y tamaño de cada botón en coordenadas LOCALES del Sprite2D (scale 0.5)
const _BUTTONS := {
	"1": Rect2(-36, -3,  21, 21),
	"2": Rect2(-10,  -3,  21, 21),
	"3": Rect2(17,   -3,  21, 21),
	"4": Rect2(-36, 22, 21, 21),
	"5": Rect2(-10,  22, 21, 21),
	"6": Rect2(17,   22, 21, 21),
	"7": Rect2(-36, 46, 21, 21),
	"8": Rect2(-10,  46, 21, 21),
	"9": Rect2(17,   46, 21, 21),
	"*": Rect2(-36, 70, 21, 21),
	"0": Rect2(-10,  70, 21, 21),
	"#": Rect2(17,   70, 21, 21),
	"OK": Rect2(-36, -30, 75, 18),
}

func _ready() -> void:
	visible = false   # empieza oculto
	_crear_label()

func _crear_label() -> void:
	if has_node("HintLabel"):
		hint_label = get_node("HintLabel")
		return
	var lbl := Label.new()
	lbl.name = "HintLabel"
	lbl.text = ""
	var font = load("res://assets/fonts/PixelOperator8.ttf") as Font
	if font:
		lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", Color.BLACK)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.position = Vector2(-22, -43)   # Centrado en el display
	lbl.size = Vector2(44, 26)
	add_child(lbl)
	hint_label = lbl

func abrir() -> void:
	visible = true
	_entrada = ""
	# Centrar el HUD en la vista de la cámara (compensar el offset)
	var cam = get_parent()
	if cam is Camera2D:
		position = cam.offset
	if sprite:
		sprite.modulate = Color.WHITE
	_actualizar_display()

func cerrar(play_sound: bool = true) -> void:
	if not visible:
		return
	if play_sound:
		var gm = get_node_or_null("/root/GameManager")
		if gm and gm.has_method("play_sfx_cancel"):
			gm.play_sfx_cancel()
	visible = false
	emit_signal("cerrado")

func _process(_delta: float) -> void:
	if not visible:
		return
	var cam = get_parent()
	if cam is Camera2D:
		position = cam.offset

func _actualizar_display() -> void:
	if hint_label:
		hint_label.text = _entrada

func _input(event: InputEvent) -> void:
	if not visible:
		return

	# ─── Entrada por Teclado Físico ───────────────────────────────────────────
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			cerrar()
			get_viewport().set_input_as_handled()
			return
		
		if event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER:
			_presionar_tecla("OK")
			get_viewport().set_input_as_handled()
			return
		
		if event.physical_keycode == KEY_BACKSPACE:
			if _entrada.length() > 0:
				_entrada = _entrada.substr(0, _entrada.length() - 1)
				_actualizar_display()
			get_viewport().set_input_as_handled()
			return
		
		var digit := -1
		if event.physical_keycode >= KEY_0 and event.physical_keycode <= KEY_9:
			digit = event.physical_keycode - KEY_0
		elif event.physical_keycode >= KEY_KP_0 and event.physical_keycode <= KEY_KP_9:
			digit = event.physical_keycode - KEY_KP_0
		
		if digit >= 0:
			_presionar_tecla(str(digit))
			get_viewport().set_input_as_handled()
			return

	# ─── Entrada por Mouse (Click Izquierdo o Derecho) ────────────────────────
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
		var click_pos: Vector2 = event.global_position if event is InputEventMouse else get_global_mouse_position()
		var local_pos: Vector2 = sprite.to_local(click_pos)
		var tecla_presionada: bool = false

		for key in _BUTTONS:
			if _BUTTONS[key].has_point(local_pos):
				_presionar_tecla(key)
				get_viewport().set_input_as_handled()
				tecla_presionada = true
				break
		
		# Si no acertó con event.global_position, intentar con get_global_mouse_position()
		if not tecla_presionada:
			var mouse_local := sprite.to_local(get_global_mouse_position())
			for key in _BUTTONS:
				if _BUTTONS[key].has_point(mouse_local):
					_presionar_tecla(key)
					get_viewport().set_input_as_handled()
					tecla_presionada = true
					break
		
		# Si se hizo click fuera de una tecla, verificar si fue fuera del numpad para cerrarlo
		if not tecla_presionada:
			var sprite_rect := sprite.get_rect()
			if not sprite_rect.has_point(local_pos) and not sprite_rect.has_point(sprite.to_local(get_global_mouse_position())):
				cerrar()
			get_viewport().set_input_as_handled()

func _presionar_tecla(key: String) -> void:
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_confirm"):
		gm.play_sfx_confirm()

	if key == "OK":
		_verificar_codigo()
	elif key == "*" or key == "#":
		pass  # ignorar teclas especiales
	else:
		if _entrada.length() < MAX_DIGITOS:
			_entrada += key
			_actualizar_display()

func _verificar_codigo() -> void:
	if _entrada == codigo_secreto:
		emit_signal("codigo_correcto")
	else:
		var gm = get_node_or_null("/root/GameManager")
		if gm and gm.has_method("play_sfx_cancel"):
			gm.play_sfx_cancel()

		# Flash rojo y cerrar si está mal
		var tw = create_tween()
		sprite.modulate = Color.RED
		tw.tween_property(sprite, "modulate", Color.WHITE, 0.4)
		tw.tween_callback(func(): cerrar(false))
		
	# Borrar entrada siempre al presionar OK
	_entrada = ""
	_actualizar_display()
