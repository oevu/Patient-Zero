extends StaticBody2D

var _dying := false

func _ready() -> void:
	add_to_group("destructibles")
	add_to_group("enemies")

	var cracks = get_node_or_null("Cracks")
	if cracks:
		var tw = create_tween().set_loops()
		tw.tween_property(cracks, "modulate", Color(0.85, 0.95, 1.0, 0.75), 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(cracks, "modulate", Color(1.1, 1.15, 1.25, 1.0), 1.2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func die() -> void:
	if _dying:
		return
	_dying = true
	
	_check_nucleo_restart_condition()

	# Desactivar colisión física inmediatamente
	var col = get_node_or_null("CollisionShape2D")
	if col:
		col.set_deferred("disabled", true)
	
	# Fade out visual
	var tw = create_tween()
	var spr = get_node_or_null("Sprite2D")
	var cracks = get_node_or_null("Cracks")
	if spr:
		tw.tween_property(spr, "modulate:a", 0.0, 0.3)
	if cracks:
		tw.parallel().tween_property(cracks, "modulate:a", 0.0, 0.3)
	if not spr and not cracks:
		tw.tween_property(self, "modulate:a", 0.0, 0.3)
	
	tw.tween_callback(queue_free)

func _check_nucleo_restart_condition() -> void:
	if not is_inside_tree() or not get_tree():
		return
	var cur_scene: Node = get_tree().current_scene
	if not cur_scene:
		return
	
	var is_bloqueo_2: bool = name == "bloqueo 2" or name == "bloqueo piso 2" or (name.to_lower().contains("bloqueo") and name.contains("2"))
	if not is_bloqueo_2:
		return

	var gm = get_node_or_null("/root/GameManager")
	var coin2_taken: bool = false
	if gm and ("nucleo_coin_2_collected" in gm) and gm.nucleo_coin_2_collected:
		coin2_taken = true
	else:
		var coin2: Node = cur_scene.get_node_or_null("recogibles/pickup_common_coin2")
		if not coin2:
			coin2 = cur_scene.find_child("pickup_common_coin2", true, false)
		if coin2 == null or not is_instance_valid(coin2) or coin2.is_queued_for_deletion():
			coin2_taken = true

	# Si la segunda moneda de este nivel aún no ha sido recogida
	#if not coin2_taken:
	#	var hud: Node = cur_scene.find_child("PlayerHUD", true, false)
	#	if not hud and get_tree():
	#		hud = get_tree().get_first_node_in_group("player_hud")
	#	if hud and hud.has_method("show_restart_notification"):
	#		hud.show_restart_notification("R para reiniciar")
