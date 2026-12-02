extends CharacterBody2D

var pos: Vector2
var rota: float
var dir: float
var speed = 800

var _dying := false

func _ready():
	z_index = 1
	global_position = pos
	global_rotation  = rota

func _physics_process(delta):
	if _dying:
		return
	velocity = Vector2(speed, 0).rotated(dir)
	move_and_slide()

	# Colisión física (paredes, suelo, etc.)
	if get_slide_collision_count() > 0:
		for i in get_slide_collision_count():
			var col = get_slide_collision(i).get_collider()
			if col and col.has_method("die"):
				col.die()
		_destroy()
		return

	# Detección por overlap para enemigos cercanos (Area2D del zombie)
	# Esto se maneja por la señal body_entered del HitboxArea del zombie

func _destroy():
	if _dying:
		return
	_dying = true
	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_bullet_hit"):
		gm.play_sfx_bullet_hit()
	$CollisionShape2D.set_deferred("disabled", true)
	var tw = create_tween()
	tw.tween_property($Sprite2D, "modulate:a", 0.0, 0.12)
	tw.tween_callback(queue_free)
