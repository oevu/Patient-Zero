extends Area2D

@onready var timer = $Timer

func _on_body_entered(body):
	var parent_node = get_parent()
	if parent_node and parent_node.is_in_group("enemies"):
		if parent_node.has_method("_on_killzone_body_entered"):
			return
		if body.has_method("take_damage"):
			body.take_damage(2, global_position)
		elif body.has_method("die"):
			_kill_player(body)
		return

	# Si es el abismo o trampa ambiental mortal
	_kill_player(body)

func _kill_player(body):
	print("You died!")
	var gm = get_node_or_null("/root/GameManager")
	if gm:
		gm.open_pause_on_reload = true

	if body.has_method("die"):
		body.die()
	else:
		Engine.time_scale = 0.5
		var cs = body.get_node_or_null("CollisionShape2D")
		if cs:
			cs.set_deferred("disabled", true)
		timer.start()

func _on_timer_timeout():
	Engine.time_scale = 1.0
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("restart_current_level"):
		gm.restart_current_level()
	get_tree().reload_current_scene()
