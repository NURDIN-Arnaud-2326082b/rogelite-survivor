extends Area2D

# Flèche tirée par l'archer : vole tout droit jusqu'au premier obstacle.
# Elle peut être bloquée ou parée comme une attaque au corps à corps
# (même règle de direction que Actor._attack_effect).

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
		_hit_character(body)
	elif body.has_method("destroy"):
		body.destroy()
	queue_free()

func _hit_character(character: Character) -> void:
	# Le joueur doit bloquer dans la direction opposée à la flèche
	var is_facing_arrow := character.facing_direction.normalized().dot(direction) < -0.5
	if character.current_state == Actor.STATE.BLOCK and is_facing_arrow:
		if character.parry_window_timer > 0:
			print("Parry successful!")
			character._on_parry_success()
		else:
			print("Block successful!")
		return
	character._hurt()
	character._deal_damage(attack_damage)
