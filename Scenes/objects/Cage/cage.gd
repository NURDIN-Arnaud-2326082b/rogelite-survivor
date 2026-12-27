extends StaticBody2D

# Cage où le Baron enferme la princesse (salle du boss du château).
# Les barreaux se lèvent quand la salle est terminée.

@onready var princess: AnimatedSprite2D = $Princess
@onready var bars: Sprite2D = $Bars

func _ready() -> void:
	owner.room_finished.connect(_open)

func _open() -> void:
	princess.play("free")
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(bars, "position:y", bars.position.y - 60.0, 0.8).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(bars, "modulate:a", 0.0, 0.8)
