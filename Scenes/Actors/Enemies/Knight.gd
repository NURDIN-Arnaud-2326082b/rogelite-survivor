extends "res://Scenes/Actors/Enemies/Enemy.gd"
class_name Knight

# Chevalier : avance bouclier levé et bloque les coups portés de face
# (STATE.BLOCK, vérifié dans Actor._attack_effect). Il faut le frapper pendant
# ou juste après son attaque, le parer, ou le toucher dans le dos.
# Les statistiques sont réglées dans Knight.tscn.

@export var guard_break_time := 1.1  # Temps sans garde après une attaque ou un coup reçu

func _physics_process(delta: float) -> void:
	super(delta)
	if _can_guard():
		current_state = STATE.BLOCK
		if current_ai_state == AI_STATE.ATTACK:
			_set_animation("block" + _find_dir_name(facing_direction))
	elif current_state == STATE.BLOCK:
		current_state = STATE.IDLE

func _can_guard() -> bool:
	if target == null or not current_state in [STATE.IDLE, STATE.BLOCK]:
		return false
	return attack_cooldown_timer <= attack_cooldown - guard_break_time

# Coup bloqué : son bouclier brille un instant (animation "parry")
func _on_block_success() -> void:
	_on_parry_success()

# Touché dans le dos : sa garde est brisée
func _hurt() -> void:
	if current_state == STATE.BLOCK:
		current_state = STATE.IDLE
	super()

# Pas d'animation "dead" : il bascule sur le côté et s'efface
func _on_death_finished() -> void:
	_fall_and_fade(0.4)
