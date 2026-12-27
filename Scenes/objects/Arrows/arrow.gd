extends Area2D

# Flèche tirée par l'archer : vole tout droit jusqu'au premier obstacle.
# Sert aussi aux projectiles des boss (os, boules de magie).
# Elle traverse les ennemis (calque absent de son collision_mask).
# Elle peut être bloquée ou parée comme une attaque au corps à corps (Actor.receive_hit).

@export var speed := 340.0
@export var life_time := 4.0  # Sécurité : disparaît même si elle ne touche rien
@export var hits_hurt_player := true  # false : traverse le joueur s'il vient d'être touché (volées des boss)
@export var spin_speed := 0.0  # Le projectile tourne sur lui-même (0 = jamais)

var direction := Vector2.RIGHT  # Fixés par le tireur avant add_child
var attack_damage := 1

func _ready() -> void:
	rotation = direction.angle()
	get_tree().create_timer(life_time, false).timeout.connect(queue_free)

func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	rotation += spin_speed * delta

func _on_body_entered(body: Node2D) -> void:
	if body is Character:
		if not hits_hurt_player and body.current_state == Actor.STATE.HURT:
			return
		body.receive_hit(attack_damage, direction)
	elif body.has_method("destroy"):
		body.destroy()
	queue_free()
