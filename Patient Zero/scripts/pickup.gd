extends Area2D

signal picked_up(type)

enum PickupType { PISTOL, AMMO, COMMON_COIN, SPECIAL_COIN }

@export var pickup_type: PickupType = PickupType.PISTOL
@export var ammo_amount: int = 18

# Animación de levitación suave
var _base_y: float = 0.0
var _time: float = 0.0
const FLOAT_AMPLITUDE: float = 3.0
const FLOAT_SPEED: float = 3.0

func _ready() -> void:
	_base_y = position.y
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

func _process(delta: float) -> void:
	_time += delta
	position.y = _base_y + sin(_time * FLOAT_SPEED) * FLOAT_AMPLITUDE

func _on_body_entered(body: Node2D) -> void:
	if not (body is CharacterBody2D) and not body.is_in_group("player"):
		return

	var gm = get_node_or_null("/root/GameManager")
	if gm and gm.has_method("play_sfx_coin_collect"):
		gm.play_sfx_coin_collect()

	match pickup_type:
		PickupType.PISTOL:
			if body.has_method("pickup_weapon"):
				body.pickup_weapon("pistol")
		PickupType.AMMO:
			if body.has_method("pickup_ammo"):
				body.pickup_ammo(ammo_amount)
		PickupType.COMMON_COIN:
			if gm:
				gm.add_common_coins(1)
				gm.floor_3_coin_collected = true
				if gm.has_method("on_coin_collected"):
					gm.on_coin_collected(self)
			elif body.has_method("pickup_coin"):
				body.pickup_coin(1)
		PickupType.SPECIAL_COIN:
			if gm:
				gm.special_coins += 1
				gm.special_coins_changed.emit(gm.special_coins)

	picked_up.emit(pickup_type)
	queue_free()
