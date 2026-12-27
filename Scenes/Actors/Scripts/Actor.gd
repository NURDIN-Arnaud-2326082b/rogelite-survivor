extends CharacterBody2D
class_name Actor

@onready var animated_sprite: AnimatedSprite2D = $Sprite2D
@onready var hitbox: Area2D = $AttackHitBox

var facing_direction: Vector2 = Vector2.DOWN
var moving_direction: Vector2 = Vector2.ZERO

@export var max_health: int = 3
@export var attack_damage: int = 1
@onready var current_health: int = max_health

var dir_dict = {
	"Up": Vector2.UP,
	"Down": Vector2.DOWN,
	"Left": Vector2.LEFT,
	"Right": Vector2.RIGHT
}

enum STATE {
	IDLE,
	MOVE,
	ATTACK,
	HURT,
	BLOCK,
	PARRY,
	STUNNED,
	DEAD
}

# Résultat d'un coup reçu (voir receive_hit)
enum HIT_RESULT {
	HIT,
	BLOCKED,
	PARRIED
}

var current_state: STATE = STATE.IDLE
var opacity_tween: Tween
var has_attacked: bool = false
var parry_window_timer: float = 0.0
var parry_window_duration: float = 0.2
var stun_timer: float = 0.0

func _ready() -> void:
	if animated_sprite and animated_sprite.material:
		animated_sprite.material = animated_sprite.material.duplicate()

func _find_dir_name(dir: Vector2) -> String:
	# Une direction diagonale (ex : déplacement en diagonale du joueur) n'a pas
	# d'animation : on la ramène à la direction cardinale la plus proche.
	if dir != Vector2.ZERO and not dir in dir_dict.values():
		if abs(dir.x) > abs(dir.y):
			dir = Vector2.RIGHT if dir.x > 0 else Vector2.LEFT
		else:
			dir = Vector2.DOWN if dir.y > 0 else Vector2.UP
	var dir_array = dir_dict.values()
	var dir_index = dir_array.find(dir)
	if dir_index != -1:
		var dir_name_array = dir_dict.keys()
		return dir_name_array[dir_index]
	return ""

func _set_animation(dir_name: String) -> void:
	# Un acteur mort ne joue plus que son animation de mort
	if current_state == STATE.DEAD and not dir_name.begins_with("dead"):
		return
	animated_sprite.play(dir_name)

func _update_attack_hitbox_position() -> void:
	var angle = facing_direction.angle()
	hitbox.set_rotation_degrees(rad_to_deg(angle) - 90)

# Reçoit un coup : paré, bloqué ou encaissé. Règle commune au corps à corps et aux projectiles.
# direction : sens du coup, de l'attaquant vers cet acteur (normalisé)
func receive_hit(damage: int, direction: Vector2) -> HIT_RESULT:
	# Pour bloquer, il faut faire face au coup (produit scalaire proche de -1)
	var is_facing_hit := facing_direction.normalized().dot(direction) < -0.5
	if current_state == STATE.BLOCK and is_facing_hit:
		if parry_window_timer > 0:
			Utils.debug_log("Parry successful!")
			_on_parry_success()
			return HIT_RESULT.PARRIED
		Utils.debug_log("Block successful!")
		_on_block_success()
		return HIT_RESULT.BLOCKED
	_hurt()
	_deal_damage(damage)
	return HIT_RESULT.HIT

func _attack_effect() -> void:
	if has_attacked:
		return
	has_attacked = true
	var bodies_array = hitbox.get_overlapping_bodies()
	for body in bodies_array:
		if body == self:
			continue
		if body is Actor and body.receive_hit(attack_damage, facing_direction.normalized()) == HIT_RESULT.PARRIED:
			# Paré : l'attaquant est étourdi
			_get_stunned(2.0)
			return
		if body.has_method("destroy"):
			body.destroy()
		if body.has_method("interact"):
			body.interact()

func _on_sprite_2d_animation_finished() -> void:
	if current_state == STATE.DEAD:
		return
	# Étourdi : c'est stun_timer qui met fin au stun, pas la fin de l'animation "hurt"
	if current_state == STATE.STUNNED:
		return
	if "attack".is_subsequence_of(animated_sprite.get_animation()):
		current_state = STATE.IDLE
		has_attacked = false
		var dir_name = _find_dir_name(facing_direction)
		animated_sprite.set_animation("idle" + dir_name)
		animated_sprite.frame = 0
	elif "hurt".is_subsequence_of(animated_sprite.get_animation()):
		current_state = STATE.IDLE
		if opacity_tween:
			opacity_tween.kill()
		if animated_sprite.material and animated_sprite.material.get_shader_parameter("opacity") != null:
			animated_sprite.material.set_shader_parameter("opacity", 0.0)
		else:
			animated_sprite.modulate.a = 1.0
	elif "block".is_subsequence_of(animated_sprite.get_animation()):
		current_state = STATE.IDLE
		var dir_name = _find_dir_name(facing_direction)
		animated_sprite.set_animation("idle" + dir_name)
		animated_sprite.frame = 0
	elif "parry".is_subsequence_of(animated_sprite.get_animation()):
		current_state = STATE.IDLE
		var dir_name = _find_dir_name(facing_direction)
		animated_sprite.set_animation("idle" + dir_name)
		animated_sprite.frame = 0

func _on_sprite_2d_frame_changed() -> void:
	if current_state == STATE.DEAD:  # Tué en pleine attaque : l'animation continue mais ne fait plus rien
		return
	if "attack".is_subsequence_of(animated_sprite.get_animation()):
		if animated_sprite.frame == 2:
			_attack_effect()

func set_opacity(target_opacity: float, duration: float = 0.3) -> void:
	if opacity_tween:
		opacity_tween.kill()
	opacity_tween = create_tween()
	if animated_sprite.material and animated_sprite.material.get_shader_parameter("opacity") != null:
		opacity_tween.tween_method(func(value): animated_sprite.material.set_shader_parameter("opacity", value), animated_sprite.material.get_shader_parameter("opacity"), target_opacity, duration)
	else:
		opacity_tween.tween_property(animated_sprite, "modulate:a", target_opacity, duration)

func set_color(target_color: Color, duration: float = 0.3) -> void:
	if opacity_tween:
		opacity_tween.kill()
	opacity_tween = create_tween()
	if animated_sprite.material and animated_sprite.material.get_shader_parameter("flash_color") != null:
		var current_color = animated_sprite.material.get_shader_parameter("flash_color")
		opacity_tween.tween_method(func(value): animated_sprite.material.set_shader_parameter("flash_color", value), current_color, target_color, duration)
	else:
		opacity_tween.tween_property(animated_sprite, "modulate", target_color, duration)

func flash_opacity(min_opacity: float = 0.3, flash_duration: float = 0.1, flash_count: int = 3) -> void:
	if opacity_tween:
		opacity_tween.kill()
	opacity_tween = create_tween()
	var current_opacity = 1.0
	if animated_sprite.material and animated_sprite.material.get_shader_parameter("opacity") != null:
		# Remettre flash_color à blanc pour le hurt normal
		animated_sprite.material.set_shader_parameter("flash_color", Color.WHITE)
		current_opacity = animated_sprite.material.get_shader_parameter("opacity")
		for i in flash_count:
			opacity_tween.tween_method(func(value): animated_sprite.material.set_shader_parameter("opacity", value), current_opacity, min_opacity, flash_duration)
			opacity_tween.tween_method(func(value): animated_sprite.material.set_shader_parameter("opacity", value), min_opacity, 1.0, flash_duration)
			current_opacity = 1.0
		# Revenir à la couleur normale à la fin (sinon le sprite reste blanc si l'anim "hurt" est interrompue)
		opacity_tween.tween_method(func(value): animated_sprite.material.set_shader_parameter("opacity", value), 1.0, 0.0, flash_duration)
	else:
		for i in flash_count:
			opacity_tween.tween_property(animated_sprite, "modulate:a", min_opacity, flash_duration)
			opacity_tween.tween_property(animated_sprite, "modulate:a", 1.0, flash_duration)

func flash_color(flash_color_value: Color = Color.YELLOW, flash_duration: float = 0.1, flash_count: int = 3) -> void:
	if opacity_tween:
		opacity_tween.kill()
	opacity_tween = create_tween()
	if animated_sprite.material and animated_sprite.material.get_shader_parameter("flash_color") != null:
		# Définir la couleur du flash
		animated_sprite.material.set_shader_parameter("flash_color", flash_color_value)
		# Faire clignoter l'opacité entre 0 et 1
		for i in flash_count:
			opacity_tween.tween_method(func(value): animated_sprite.material.set_shader_parameter("opacity", value), 0.0, 0.8, flash_duration)
			opacity_tween.tween_method(func(value): animated_sprite.material.set_shader_parameter("opacity", value), 0.8, 0.0, flash_duration)
		# Remettre à 0 à la fin
		opacity_tween.tween_callback(func(): animated_sprite.material.set_shader_parameter("opacity", 0.0))
	else:
		for i in flash_count:
			opacity_tween.tween_property(animated_sprite, "modulate", flash_color_value, flash_duration)
			opacity_tween.tween_property(animated_sprite, "modulate", Color.WHITE, flash_duration)
		opacity_tween.tween_callback(func(): animated_sprite.modulate = Color.WHITE)
	
func set_hp(amount: int) -> void:
	current_health = Maths.clampi(amount, 0, max_health)

func get_hp() -> int:
	return current_health

func _deal_damage(damage: int) -> void:
	# Ignorer les dégâts si l'acteur est déjà mort
	if current_state == STATE.DEAD:
		return
	
	set_hp(current_health - damage)
	Utils.debug_log("Actor HP: ", current_health)

func _start_parry_window() -> void:
	parry_window_timer = parry_window_duration

# Réaction à un coup encaissé / bloqué : à redéfinir selon l'acteur
func _hurt() -> void:
	pass

func _on_block_success() -> void:
	pass

func _on_parry_success() -> void:
	current_state = STATE.PARRY
	parry_window_timer = 0.0
	var dir_name = _find_dir_name(facing_direction)
	if dir_name != "" and animated_sprite.sprite_frames.has_animation("parry" + dir_name):
		_set_animation("parry" + dir_name)
	else:
		push_warning("Animation parry introuvable pour la direction ", dir_name)

func _get_stunned(duration: float) -> void:
	current_state = STATE.STUNNED
	stun_timer = duration
	flash_color(Color.YELLOW, 0.15, int(duration / 0.3))
	var dir_name = _find_dir_name(facing_direction)
	if dir_name != "" and animated_sprite.sprite_frames.has_animation("hurt" + dir_name):
		_set_animation("hurt" + dir_name)
	Utils.debug_log("Actor stunned for", duration, "seconds")

func die() -> void:
	# Empêcher de mourir plusieurs fois
	if current_state == STATE.DEAD:
		return
	
	current_state = STATE.DEAD
	EVENTS.emit_signal("actor_died", self)
	
	# Le cadavre ne bouge plus, ne bloque plus et ne peut plus être frappé
	velocity = Vector2.ZERO
	moving_direction = Vector2.ZERO
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	if hitbox:
		hitbox.set_deferred("monitoring", false)
	if opacity_tween:
		opacity_tween.kill()
	if animated_sprite.material and animated_sprite.material.get_shader_parameter("opacity") != null:
		animated_sprite.material.set_shader_parameter("opacity", 0.0)
	
	var dir_name = _find_dir_name(facing_direction)
	var dead_anim = "dead" + dir_name
	if dir_name != "" and animated_sprite.sprite_frames.has_animation(dead_anim):
		_set_animation(dead_anim)
		# Sécurité : si l'animation est quand même remplacée, on n'attend pas indéfiniment
		var timeout = get_tree().create_timer(3.0)
		while animated_sprite.animation == dead_anim and animated_sprite.is_playing() and timeout.time_left > 0:
			await get_tree().process_frame
	
	_on_death_finished()

# Fin de la mort : par défaut l'acteur disparaît. Le joueur le redéfinit
# pour rester dans la scène (sa caméra est attachée à lui).
func _on_death_finished() -> void:
	queue_free()
