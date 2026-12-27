extends "res://Scenes/Actors/Enemies/Enemy.gd"
class_name Archer

# Archer : tire des flèches à distance et recule quand le joueur s'approche
# (voir flee_range dans Enemy.gd). Les statistiques sont réglées dans Archer.tscn.

const ARROW_SCENE := preload("res://Scenes/objects/Arrows/arrow.tscn")

# Au lieu de frapper avec sa hitbox, il tire une flèche vers le joueur
func _attack_effect() -> void:
	if has_attacked or target == null:
		return
	has_attacked = true
	var arrow = ARROW_SCENE.instantiate()
	arrow.direction = (target.global_position - global_position).normalized()
	arrow.attack_damage = attack_damage
	arrow.position = position + arrow.direction * 20.0
	get_parent().add_child(arrow)

# Pas d'animation "dead" : il bascule sur le côté et s'efface
func _on_death_finished() -> void:
	_fall_and_fade()
