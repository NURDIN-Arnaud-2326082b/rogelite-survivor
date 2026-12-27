extends "res://Scenes/Actors/Enemies/Enemy.gd"
class_name Goblin

# Gobelin : rapide et agressif mais fragile. Toute la logique est dans Enemy.gd,
# les statistiques sont réglées dans Goblin.tscn.

# Pas d'animation "dead" (celle du squelette le montre se briser en os) :
# le gobelin bascule sur le côté et s'efface.
func _on_death_finished() -> void:
	_fall_and_fade()
