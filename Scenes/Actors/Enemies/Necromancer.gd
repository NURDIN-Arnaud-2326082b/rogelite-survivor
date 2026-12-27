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
	var pos := _find_minion_position()
	if pos == Vector2.INF:
		return
	var minion = MINION_SCENE.instantiate()
	minion.position = pos
	minion.attack_damage = attack_damage
	minion.speed_multiplier = speed_multiplier
	minion.coin_drop_chance = 0.0  # Sinon on pourrait récolter des pièces à l'infini
	get_parent().add_child(minion)
	minions.append(minion)

	# Petite apparition
	minion.animated_sprite.scale = Vector2(1, 0)
	var tween = minion.create_tween()
	tween.tween_property(minion.animated_sprite, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# Place libre autour de lui, dans la zone jouable du level
func _find_minion_position() -> Vector2:
	var level = get_parent()
	for attempt in range(20):
		var pos = position + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(48.0, 80.0)
		if level.get_play_area().grow(-level.spawn_margin).has_point(pos) and level.is_position_free(pos):
			return pos
	return Vector2.INF  # Aucune place libre trouvée

# Pas d'animation "dead" : il se dissipe comme un fantôme
func _on_death_finished() -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(animated_sprite, "modulate", Color(0.5, 0.9, 1.0, 0.0), 0.7)
	tween.tween_property(animated_sprite, "position:y", -16.0, 0.7)
	await tween.finished
	queue_free()
