extends Area2D

# Racine de l'homme-arbre : une fissure s'ouvre au sol, puis la racine en sort et blesse
# le joueur s'il est resté dessus. Elle ne peut pas être bloquée.

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

@export var warning_time := 0.8  # Temps laissé au joueur pour s'écarter

var attack_damage := 1  # Fixé par l'homme-arbre avant add_child

func _ready() -> void:
	get_tree().create_timer(warning_time, false).timeout.connect(animated_sprite.play.bind("strike"))

func _on_animated_sprite_2d_frame_changed() -> void:
	if animated_sprite.animation != "strike" or animated_sprite.frame != 1:
		return
	for body in get_overlapping_bodies():
		if body is Character:
			body.receive_hit(attack_damage, Vector2.ZERO)

func _on_animated_sprite_2d_animation_finished() -> void:
	queue_free()
