extends StaticBody2D

@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@export var coin_scene: PackedScene = preload("res://Scenes/objects/Coins/coin.tscn")

enum STATE {
	IDLE,
	OPENING,
	OPENEND
}

var current_state: int = STATE.IDLE

# Nombre de pièces du coffre. Fixé par le DungeonGenerator selon la profondeur
# de la salle ; -1 = tirage par défaut (coffre posé à la main dans une scène).
@export var coin_count := -1

func interact() -> void:
	if current_state != STATE.IDLE:
		return

	current_state = STATE.OPENING
	animated_sprite.play("open")
		
func _spawn_content() -> void:
	var count := coin_count if coin_count >= 0 else randi_range(1, 5)
	var spread := 16.0 + count  # Plus il y a de pièces, plus elles s'étalent
	for i in count:
		var offset: Vector2 = Vector2(randf_range(-spread, spread), randf_range(-spread, spread))
		EVENTS.emit_signal("spawn_special_item", coin_scene, global_position + offset)

func _on_animated_sprite_2d_animation_finished() -> void:
	if animated_sprite.get_animation() == "open":
		current_state = STATE.OPENEND
		collision_shape.disabled = true
		_spawn_content()
		# cacher le pot 
		animated_sprite.hide()
