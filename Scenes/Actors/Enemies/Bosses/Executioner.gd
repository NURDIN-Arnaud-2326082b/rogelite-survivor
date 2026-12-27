extends "res://Scenes/Actors/Enemies/Bosses/Boss.gd"
class_name Executioner

# Bourreau (boss du donjon) : prend son élan puis charge tout droit vers l'endroit où était le
# joueur. S'il le rate et percute un mur, il reste sonné : c'est le moment de le frapper.
# Les statistiques sont réglées dans Executioner.tscn.

@export var charge_speed := 460.0
@export var charge_time := 1.3   # Durée maximale de la charge
@export var crash_stun := 1.6    # Durée pendant laquelle il est sonné contre un mur

var charge_direction := Vector2.ZERO
var charge_timer := 0.0

# La direction est choisie dès l'élan, pour que le joueur ait le temps de s'écarter
func _start_special() -> void:
	super()
	charge_direction = (target.global_position - global_position).normalized()

func _special_effect() -> void:
	charge_timer = charge_time
	facing_direction = _get_cardinal_direction(charge_direction)
	animated_sprite.speed_scale = 2.5
	_set_animation("move" + _find_dir_name(facing_direction))

func _process_special(delta: float) -> void:
	if charge_timer <= 0:  # Il prend encore son élan
		return
	charge_timer -= delta
	velocity = charge_direction * charge_speed
	move_and_slide()
	for i in range(get_slide_collision_count()):
		var collision := get_slide_collision(i)
		var body := collision.get_collider()
		if body is Character:
			_end_special()
			if body.receive_hit(attack_damage, charge_direction) == HIT_RESULT.PARRIED:
				_get_stunned(2.0)
			return
		# Un mur bien en face, pas un mur qu'il longe
		if collision.get_normal().dot(charge_direction) < -0.5:
			_get_stunned(crash_stun)
			return
	if charge_timer <= 0:
		_end_special()

func _end_special() -> void:
	super()
	_stop_charge()

func _get_stunned(duration: float) -> void:
	_stop_charge()
	super(duration)

func die() -> void:
	_stop_charge()
	super()

func _stop_charge() -> void:
	charge_timer = 0.0
	animated_sprite.speed_scale = 1.0
