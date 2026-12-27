extends "res://Scenes/Actors/Enemies/Enemy.gd"
class_name Necromancer

# Nécromancien : n'attaque pas lui-même, il invoque des squelettes autour de lui
# et garde ses distances (voir flee_range dans Enemy.gd).
# Les statistiques sont réglées dans Necromancer.tscn.

const MINION_SCENE := preload("res://Scenes/Actors/Enemies/Skeleton.tscn")

@export var max_minions := 2  # Nombre maximum de squelettes en vie en même temps

var minions : Array = []

func _physics_process(delta: float) -> void:
	# Assez de squelettes en vie : il attend avant d'en invoquer un autre
	if current_state != STATE.ATTACK and _count_minions() >= max_minions:
		attack_cooldown_timer = maxf(attack_cooldown_timer, 1.0)
	super(delta)

func _count_minions() -> int:
	minions = minions.filter(func(minion): return is_instance_valid(minion) and minion.current_state != STATE.DEAD)
	return minions.size()

# Au lieu de frapper avec sa hitbox, il fait sortir un squelette du sol
func _attack_effect() -> void:
	if has_attacked:
		return
	has_attacked = true
	var minion := _summon_minion(MINION_SCENE)
	if minion:
		minions.append(minion)

# Pas d'animation "dead" : il se dissipe comme un fantôme
func _on_death_finished() -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(animated_sprite, "modulate", Color(0.5, 0.9, 1.0, 0.0), 0.7)
	tween.tween_property(animated_sprite, "position:y", -16.0, 0.7)
	await tween.finished
	queue_free()
