extends Node
## Gestor sencillo de idioma. Guarda la elección para próximas ejecuciones.
signal language_changed(language: String)

const SAVE_PATH := "user://settings.cfg"
var language: String = "es"

func _ready() -> void:
    var config := ConfigFile.new()
    if config.load(SAVE_PATH) == OK:
        language = str(config.get_value("settings", "language", "es"))
    _apply_locale()

func toggle_language() -> void:
    set_language("en" if language == "es" else "es")

func set_language(value: String) -> void:
    if value != "es" and value != "en":
        return
    if language == value:
        return
    language = value
    var config := ConfigFile.new()
    config.set_value("settings", "language", language)
    config.save(SAVE_PATH)
    _apply_locale()
    language_changed.emit(language)

func _apply_locale() -> void:
    TranslationServer.set_locale("es" if language == "es" else "en")

func is_spanish() -> bool:
    return language == "es"
