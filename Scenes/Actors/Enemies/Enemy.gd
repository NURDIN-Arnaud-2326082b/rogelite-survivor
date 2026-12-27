extends Actor
class_name Enemy

# Ennemi générique : errance, poursuite du joueur, attaque au corps à corps.
# Chaque type d'ennemi (Skeleton, Goblin...) est une scène héritée de Enemy.tscn, avec
# une sous-classe de ce script et ses statistiques réglées dans l'inspecteur.
# Il lui faut des animations idle/move/attack/hurt/dead + Up/Down/Left/Right.

@export_group("Déplacement")
@export var speed := 100.0           # Vitesse en errance
@export var chase_speed := 100.0     # Vitesse en poursuite
@export var wander_time := 2.0       # Durée d'une phase d'errance
@export var idle_time := 1.5         # Pause entre deux errances
@export_group("Combat")
@export var attack_range := 33.0     # Distance à partir de laquelle il attaque
@export var attack_cooldown := 1.0   # Temps entre deux attaques
@export var coin_drop_chance := 0.4  # Chance de lâcher une pièce à la mort
@export var flee_range := 0.0        # Il s'éloigne si le joueur est plus près, le temps de recharger son attaque (0 = jamais)
@export_group("")

const PATH_UPDATE_INTERVAL = 0.5
const COIN_SCENE := preload("res://Scenes/objects/Coins/coin.tscn")

var speed_multiplier := 1.0  # Fixé par le DungeonGenerator (difficulté progressive)

enum AI_STATE {
	WANDER,
	CHASE,
	ATTACK,
	FLEE
}

var current_ai_state: AI_STATE = AI_STATE.WANDER
var target: Character = null
var wander_timer: float = 0.0
var wander_direction: Vector2 = Vector2.ZERO
var idle_timer: float = 0.0
var is_wandering: bool = false
var path_update_timer: float = 0.0
var attack_cooldown_timer: float = 0.0

@onready var detection_area: Area2D = $DetectionArea
@onready var attack_area: Area2D = $AttackArea
@onready var navigation_agent: NavigationAgent2D = $NavigationAgent2D

func _ready() -> void:
	super()  # Actor._ready() : duplique le material pour que chaque ennemi ait le sien
	add_to_group("Enemies")
	
	if navigation_agent:
		navigation_agent.path_desired_distance = 4.0
		navigation_agent.target_desired_distance = 4.0
		navigation_agent.avoidance_enabled = true
		navigation_agent.radius = 16.0
	
	if animated_sprite:
		animated_sprite.animation_finished.connect(_on_animation_finished)
		animated_sprite.frame_changed.connect(_on_frame_changed)
	
	if detection_area:
		detection_area.body_entered.connect(_on_detection_area_body_entered)
		detection_area.body_exited.connect(_on_detection_area_body_exited)
	
	call_deferred("_start_wander")

func _physics_process(delta: float) -> void:
	# Mort : plus d'IA ni d'animation, sinon l'animation "dead" est écrasée
	# par move/idle et l'ennemi "revit" jusqu'à sa prochaine attaque
	if current_state == STATE.DEAD:
		return
	if get_hp() <= 0:
		die()
		return
	
	# Gerer les timers
	if parry_window_timer > 0:
		parry_window_timer -= delta
	if stun_timer > 0:
		stun_timer -= delta
		if stun_timer <= 0:
			current_state = STATE.IDLE
	
	# Si stunned, ne rien faire
	if current_state == STATE.STUNNED:
		moving_direction = Vector2.ZERO
		velocity = Vector2.ZERO
		return
	
	if attack_cooldown_timer > 0:
		attack_cooldown_timer -= delta
	
	current_ai_state = _choose_ai_state()
	# Attaque interrompue (joueur sorti de portée) : on ne reste pas bloqué en STATE.ATTACK
	if current_state == STATE.ATTACK and current_ai_state != AI_STATE.ATTACK:
		current_state = STATE.IDLE
	
	match current_ai_state:
		AI_STATE.WANDER:
			_ai_wander(delta)
		AI_STATE.CHASE:
			_ai_chase()
		AI_STATE.ATTACK:
			_ai_attack()
		AI_STATE.FLEE:
			_ai_flee()
	
	if moving_direction != Vector2.ZERO:
		facing_direction = moving_direction.normalized()
		facing_direction = _get_cardinal_direction(facing_direction)
	_update_attack_hitbox_position()

	var dir_name = _find_dir_name(facing_direction)
	
	if current_state == STATE.HURT or current_state == STATE.PARRY:
		return
	
	if dir_name != "":
		match current_ai_state:
			AI_STATE.WANDER:
				if is_wandering:
					_set_animation("move" + dir_name)
				else:
					_set_animation("idle" + dir_name)
			AI_STATE.CHASE, AI_STATE.FLEE:
				_set_animation("move" + dir_name)
			AI_STATE.ATTACK:
				var attack_anim_name = "attack" + dir_name
				if target:
					facing_direction = _get_cardinal_direction((target.global_position - global_position).normalized())
					dir_name = _find_dir_name(facing_direction)
					attack_anim_name = "attack" + dir_name
				
				if attack_cooldown_timer <= 0 and (not animated_sprite.is_playing() or animated_sprite.get_animation() != attack_anim_name):
					current_state = STATE.ATTACK
					has_attacked = false
					_set_animation(attack_anim_name)
					attack_cooldown_timer = attack_cooldown
				elif current_state == STATE.IDLE:
					# En attendant de pouvoir attaquer, il reste tourné vers le joueur
					_set_animation("idle" + dir_name)

func _choose_ai_state() -> AI_STATE:
	if not target:
		return AI_STATE.WANDER
	var distance = global_position.distance_to(target.global_position)
	if distance < flee_range and attack_cooldown_timer > 0 and current_state != STATE.ATTACK:
		return AI_STATE.FLEE
	if distance <= attack_range:
		return AI_STATE.ATTACK
	return AI_STATE.CHASE

func _ai_wander(delta: float) -> void:
	if is_wandering:
		wander_timer -= delta
		if wander_timer <= 0:
			is_wandering = false
			idle_timer = idle_time
			moving_direction = Vector2.ZERO
			velocity = Vector2.ZERO
		else:
			if navigation_agent.is_navigation_finished():
				_start_wander()
			else:
				var next_position = navigation_agent.get_next_path_position()
				var direction = (next_position - global_position).normalized()
				moving_direction = direction
				velocity = direction * speed * speed_multiplier
				move_and_slide()
	else:
		idle_timer -= delta
		if idle_timer <= 0:
			_start_wander()
		moving_direction = Vector2.ZERO
		velocity = Vector2.ZERO

func _start_wander() -> void:
	is_wandering = true
	wander_timer = wander_time
	var angle = randf() * TAU
	var distance = randf_range(100.0, 300.0)
	var target_position = global_position + Vector2(cos(angle), sin(angle)) * distance
	
	if navigation_agent:
		navigation_agent.target_position = target_position
	
	wander_direction = (target_position - global_position).normalized()
	facing_direction = _get_cardinal_direction(wander_direction)

func _get_cardinal_direction(dir: Vector2) -> Vector2:
	if abs(dir.x) > abs(dir.y):
		if dir.x > 0:
			return Vector2.RIGHT
		else:
			return Vector2.LEFT
	else:
		if dir.y > 0:
			return Vector2.DOWN
		else:
			return Vector2.UP

func _ai_chase() -> void:
	if target and navigation_agent:
		path_update_timer -= get_physics_process_delta_time()
		if path_update_timer <= 0:
			navigation_agent.target_position = target.global_position
			path_update_timer = PATH_UPDATE_INTERVAL
		
		if not navigation_agent.is_navigation_finished():
			var next_position = navigation_agent.get_next_path_position()
			var direction = (next_position - global_position).normalized()
			moving_direction = direction
			velocity = direction * chase_speed * speed_multiplier
			move_and_slide()

func _ai_attack() -> void:
	moving_direction = Vector2.ZERO
	velocity = Vector2.ZERO

func _ai_flee() -> void:
	var direction = (global_position - target.global_position).normalized()
	moving_direction = direction
	velocity = direction * chase_speed * speed_multiplier
	move_and_slide()

func _on_detection_area_body_entered(body: Node2D) -> void:
	if body is Character:
		target = body

func _on_detection_area_body_exited(body: Node2D) -> void:
	if body == target:
		target = null

func _on_animation_finished() -> void:
	if current_state == STATE.DEAD:  # Tué en pleine attaque : ne pas le "réveiller", il mourrait deux fois
		return
	if "attack".is_subsequence_of(animated_sprite.get_animation()):
		current_state = STATE.IDLE

func _on_frame_changed() -> void:
	if current_state == STATE.DEAD:  # Tué en pleine attaque : l'animation continue mais ne fait plus rien
		return
	if "attack".is_subsequence_of(animated_sprite.get_animation()):
		if animated_sprite.frame == 2:
			_attack_effect()

func die() -> void:
	if current_state != STATE.DEAD and randf() < coin_drop_chance:
		EVENTS.emit_signal("spawn_special_item", COIN_SCENE, global_position)
	super()

func _hurt() -> void:
	if current_state == STATE.BLOCK or current_state == STATE.DEAD:
		return
	# Étourdi par une parade : il encaisse les coups sans sortir du stun
	if current_state == STATE.STUNNED:
		flash_opacity(0.3, 0.1, 1)
		return
	if current_state != STATE.HURT:
		current_state = STATE.HURT
		attack_cooldown_timer = attack_cooldown
		flash_opacity(0.3, 0.1, 3)
		var dir_name = _find_dir_name(facing_direction)
		if dir_name != "":
			_set_animation("hurt" + dir_name)

# Fait sortir un autre ennemi du sol, autour de lui (nécromancien, roi squelette).
# Renvoie null s'il n'y a pas de place.
func _summon_minion(minion_scene: PackedScene) -> Enemy:
	var pos := _find_minion_position()
	if pos == Vector2.INF:
		return null
	var minion : Enemy = minion_scene.instantiate()
	minion.position = pos
	minion.attack_damage = attack_damage
	minion.speed_multiplier = speed_multiplier
	minion.coin_drop_chance = 0.0  # Sinon on pourrait récolter des pièces à l'infini
	get_parent().add_child(minion)

	# Petite apparition
	minion.animated_sprite.scale = Vector2(1, 0)
	var tween := minion.create_tween()
	tween.tween_property(minion.animated_sprite, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return minion

# Place libre autour de lui, dans la zone jouable du level
func _find_minion_position() -> Vector2:
	var level = get_parent()
	for attempt in range(20):
		var pos = position + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(48.0, 80.0)
		if level.get_play_area().grow(-level.spawn_margin).has_point(pos) and level.is_position_free(pos):
			return pos
	return Vector2.INF  # Aucune place libre trouvée

# Mort des ennemis sans animation "dead" : il bascule sur le côté et s'efface.
# À appeler depuis _on_death_finished.
func _fall_and_fade(fall_time := 0.3) -> void:
	var fall_direction := -1.0 if facing_direction == Vector2.LEFT else 1.0
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(animated_sprite, "rotation_degrees", 90.0 * fall_direction, fall_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(animated_sprite, "modulate:a", 0.0, 0.5).set_delay(fall_time)
	await tween.finished
	queue_free()
