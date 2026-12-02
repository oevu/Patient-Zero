extends AudioStreamPlayer

var tracks: Dictionary = {}
var current_track: String = ""
var _previous_level_track: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus = &"Music"
	volume_db = 0.0
	set_music_volume_percent(0.5)
	_load_tracks()
	if not finished.is_connected(_on_music_finished):
		finished.connect(_on_music_finished)
	call_deferred("_auto_start_scene_music")

func set_music_volume_percent(percent: float) -> void:
	var clamped: float = clampf(percent, 0.0, 1.0)
	var bus_idx: int = AudioServer.get_bus_index(&"Music")
	if bus_idx != -1:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(clamped))

func _auto_start_scene_music() -> void:
	if not playing and current_track.is_empty():
		var scene_track = get_scene_music_track()
		if not scene_track.is_empty():
			play_track(scene_track)

func _load_tracks() -> void:
	tracks = {
		"menu": preload("res://assets/music/Menu.wav"),
		"tutorial_nucleo": preload("res://assets/music/Tutorial Nucleo.wav"),
		"morgue": preload("res://assets/music/Morgue.wav"),
		"horde": preload("res://assets/music/Horde Music.wav"),
	}

func _on_music_finished() -> void:
	if not current_track.is_empty() and stream:
		play()

func play_track(track_name: String) -> void:
	if not tracks.has(track_name):
		print("[MusicController] Pista no encontrada: ", track_name)
		return
	if current_track == track_name and playing:
		return

	var s = tracks[track_name]
	if not s:
		print("[MusicController] Stream nulo para pista: ", track_name)
		return

	current_track = track_name
	stream = s
	play()
	print("[MusicController] Reproduciendo pista: ", track_name)

func play_menu() -> void:
	_previous_level_track = ""
	play_track("menu")

func play_tutorial_nucleo() -> void:
	_previous_level_track = "tutorial_nucleo"
	play_track("tutorial_nucleo")

func play_morgue() -> void:
	_previous_level_track = "morgue"
	play_track("morgue")

func play_horde() -> void:
	if current_track != "horde" and not current_track.is_empty():
		_previous_level_track = current_track
	play_track("horde")

func stop_horde() -> void:
	if current_track != "horde":
		return
	if not _previous_level_track.is_empty() and tracks.has(_previous_level_track):
		play_track(_previous_level_track)
	else:
		var fallback: String = get_scene_music_track()
		if not fallback.is_empty() and fallback != "horde":
			play_track(fallback)
		else:
			stop_music()

func stop_music() -> void:
	stop()
	current_track = ""

func get_scene_music_track() -> String:
	if not is_inside_tree() or not get_tree() or not get_tree().current_scene:
		return ""
	var scene: Node = get_tree().current_scene
	var path: String = scene.scene_file_path if scene.scene_file_path else ""
	if path.ends_with("main_menu.tscn"):
		return "menu"
	elif path.ends_with("3_morgue.tscn") or scene.has_node("escaleras 1"):
		return "morgue"
	elif path.ends_with("2_nucleo.tscn") or path.ends_with("5_tutorial.tscn"):
		return "tutorial_nucleo"
	elif scene.name == "Game":
		if scene.get_node_or_null("bloqueos/bloqueo 2") != null and not scene.has_node("textos/texto codigo"):
			return "tutorial_nucleo"
		elif scene.has_node("textos/texto codigo"):
			return "tutorial_nucleo"
	return ""
