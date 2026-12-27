extends Actor
class_name Character

const BASE_SPEED = 300.0
var speed := BASE_SPEED

# Applique les améliorations achetées dans le menu (autoload GAME)
func _ready() -> void:
	super()
	max_health += GAME.get_bonus_max_hp()
	current_health = max_health
	attack_damage += GAME.get_bonus_damage()
	speed = BASE_SPEED * GAME.get_speed_multiplier()
	EVENTS.emit_signal("character_max_hp_changed", max_health)
	EVENTS.emit_signal("character_hp_changed", current_health)

@export var max_mana: int = 100
@onready var current_mana: int = max_mana
@onready var camera: Camera2D = $Camera2D

# Bloque la caméra aux bords de la salle pour ne pas montrer le vide autour
# (appelé à chaque changement de level)
func set_camera_limits(area: Rect2) -> void:
	camera.limit_left = ceili(area.position.x)
	camera.limit_top = ceili(area.position.y)
	camera.limit_right = floori(area.end.x)
	camera.limit_bottom = floori(area.end.y)

# Applique l'effet d'un item. Retourne false s'il n'a eu aucun effet (il n'est alors pas consommé).
# Dans ItemData, damage_amount négatif = soin / gain (ex : potion de vie -10 => +10 PV).
func use_item(item_data: ItemData) -> bool:
	if current_state == STATE.DEAD:
		return false
	var amount := -item_data.damage_amount
	match item_data.damage_type:
		ItemData.DAMAGE_TYPE.HP:
			var old_hp := get_hp()
			set_hp(old_hp + amount)
			if get_hp() == old_hp:
				return false
			EVENTS.emit_signal("character_hp_changed", current_health)
		ItemData.DAMAGE_TYPE.MP:
			var old_mp := current_mana
			set_mana(old_mp + amount)
			if current_mana == old_mp:
				return false
	Utils.debug_log("Used ", item_data.item_name, " -> HP: ", current_health, ", MP: ", current_mana)
	return true

func set_mana(amount: int) -> void:
	current_mana = clampi(amount, 0, max_mana)
	EVENTS.emit_signal("character_mp_changed", current_mana)

func _physics_process(_delta: float) -> void:
	if current_state == STATE.DEAD:
		return
	if get_hp() <= 0:
		die()
		return
	
	# Gérer les timers
	if parry_window_timer > 0:
		parry_window_timer -= _delta
	if stun_timer > 0:
		stun_timer -= _delta
		if stun_timer <= 0:
			current_state = STATE.IDLE
	
	# Si stunned, ne rien faire
	if current_state == STATE.STUNNED:
		velocity = Vector2.ZERO
		move_and_slide()
		return
	
	_move()
	if moving_direction != Vector2.ZERO:
		facing_direction = moving_direction.normalized()
	_update_attack_hitbox_position()

	var dir_name = _find_dir_name(facing_direction)

	if current_state == STATE.HURT or current_state == STATE.PARRY:
		return

	if Input.is_action_just_pressed("ui_accept"):
		current_state = STATE.ATTACK
	
	if Input.is_action_just_pressed("block"):
		_start_parry_window()
		current_state = STATE.BLOCK
	elif Input.is_action_pressed("block"):
		current_state = STATE.BLOCK
	elif current_state == STATE.BLOCK and not Input.is_action_pressed("block"):
		current_state = STATE.IDLE

	if current_state == STATE.ATTACK:
		if dir_name != "":
			_set_animation("attack" + dir_name)
	elif current_state == STATE.BLOCK:
		if dir_name != "":
			_set_animation("block" + dir_name)
	else:
		current_state = STATE.IDLE
		if moving_direction == Vector2.ZERO:
			if dir_name != "":
				_set_animation("idle" + dir_name)
		else:
			if dir_name != "" and current_state == STATE.IDLE:
				current_state = STATE.MOVE
				_set_animation("move" + dir_name)
	
		

func _move() -> void:
	moving_direction.x = Input.get_axis("ui_left", "ui_right")
	moving_direction.y = Input.get_axis("ui_up", "ui_down")	
	velocity = moving_direction.normalized() * speed
	move_and_slide()

func _hurt() -> void:
	if current_state == STATE.DEAD:
		return
	if current_state != STATE.HURT:
		current_state = STATE.HURT
		flash_opacity(0.3, 0.1, 3)
		var dir_name = _find_dir_name(facing_direction)
		if dir_name != "":
			_set_animation("hurt" + dir_name)

# Le joueur n'est pas supprimé à sa mort : sa Camera2D est attachée à lui,
# la supprimer ramènerait la vue sur l'origine de la scène.
func _on_death_finished() -> void:
	# Pas d'animation "dead" pour le personnage : petit effet de chute
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(animated_sprite, "rotation_degrees", 90.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(animated_sprite, "modulate", Color(1, 0.3, 0.3, 0.8), 0.4)
	await tween.finished
	await get_tree().create_timer(0.5).timeout
	EVENTS.emit_signal("player_died")

func _deal_damage(damage: int) -> void:
	super._deal_damage(damage)
	EVENTS.emit_signal("character_hp_changed", current_health)
	
