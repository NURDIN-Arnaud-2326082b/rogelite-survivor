extends "res://Scenes/Actors/Enemies/Enemy.gd"
class_name Goblin

# Gobelin : rapide et agressif mais fragile. Toute la logique est dans Enemy.gd,
# les statistiques sont réglées dans Goblin.tscn.

# Pas d'animation "dead" (celle du squelette le montre se briser en os) :
# le gobelin bascule sur le côté et s'efface.
func _on_death_finished() -> void:
	var fall_direction := -1.0 if facing_direction == Vector2.LEFT else 1.0
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(animated_sprite, "rotation_degrees", 90.0 * fall_direction, 0.3) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(animated_sprite, "modulate:a", 0.0, 0.5).set_delay(0.3)
	await tween.finished
	queue_free()
