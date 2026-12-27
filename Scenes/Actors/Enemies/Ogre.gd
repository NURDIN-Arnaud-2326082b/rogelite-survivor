extends "res://Scenes/Actors/Enemies/Enemy.gd"
class_name Ogre

# Ogre : lent mais très résistant, et chacun de ses coups fait mal.
# Les statistiques sont réglées dans Ogre.tscn.

# Trop massif pour être interrompu : il clignote mais continue son attaque
func _hurt() -> void:
	if current_state == STATE.DEAD:
		return
	flash_opacity(0.3, 0.1, 1)

# Pas d'animation "dead" : il s'écroule lourdement sur le côté
func _on_death_finished() -> void:
	_fall_and_fade(0.6)
