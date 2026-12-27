extends "res://Scenes/Actors/Enemies/Enemy.gd"
class_name Bat

# Chauve-souris : fonce sur le joueur en zigzag, le mord puis s'éloigne avant de revenir
# (voir flee_range dans Enemy.gd). Les statistiques sont réglées dans Bat.tscn.

@export var zigzag_speed := 90.0      # Vitesse du décalage sur les côtés
@export var zigzag_frequency := 7.0   # Rapidité des changements de côté

var zigzag_timer := 0.0

# Vol irrégulier : un décalage sur le côté s'ajoute à la poursuite
func _ai_chase() -> void:
	super()
	zigzag_timer += get_physics_process_delta_time()
	velocity = moving_direction.orthogonal() * sin(zigzag_timer * zigzag_frequency) * zigzag_speed
	move_and_slide()

# Pas d'animation "dead" : elle tombe et s'efface
func _on_death_finished() -> void:
	_fall_and_fade()
