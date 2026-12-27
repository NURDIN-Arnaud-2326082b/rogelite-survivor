extends Area2D

# Flèche tirée par l'archer : vole tout droit jusqu'au premier obstacle.
# Elle peut être bloquée ou parée comme une attaque au corps à corps (Actor.receive_hit).

@export var speed := 340.0
@export var life_time := 4.0  # Sécurité : disparaît même si elle ne touche rien

var direction := Vector2.RIGHT  # Fixés par l'archer avant add_child
var attack_damage := 1

func _ready() -> void:
	rotation = direction.angle()
	get_tree().create_timer(life_time, false).timeout.connect(queue_free)

func _physics_process(delta: float) -> void:
	position += direction * speed * delta

func _on_body_entered(body: Node2D) -> void:
	# Les ennemis ne se tirent pas dessus
	if body is Enemy:
		return
	if body is Character:
		body.receive_hit(attack_damage, direction)
	elif body.has_method("destroy"):
		body.destroy()
	queue_free()
