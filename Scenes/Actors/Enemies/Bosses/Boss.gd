extends "res://Scenes/Actors/Enemies/Enemy.gd"
class_name Boss

# Boss générique, dans la dernière salle de chaque biome : il attend le début du combat
# (start_fight), puis se bat comme les autres ennemis (voir Enemy.gd) en lançant
# régulièrement une attaque spéciale (_special_effect, à redéfinir pour chaque boss).
# À la moitié de sa vie il s'énerve : plus rapide, attaques spéciales plus fréquentes.
#
# Chaque boss est une scène héritée de Boss.tscn, avec une sous-classe de ce script et ses
# statistiques réglées dans l'inspecteur. En plus des animations des ennemis, il lui faut
# une animation "special" : l'attaque spéciale part à la troisième image.

@export_group("Boss")
@export var boss_name := ""
@export var enraged_text := ""       # Réplique lancée quand il s'énerve
@export var special_cooldown := 5.0  # Temps entre deux attaques spéciales
@export_group("")

const THEME := preload("res://Themes/MainTheme.tres")
const ENRAGED_COLOR := Color(1.0, 0.72, 0.72)

var is_fighting := false
var is_enraged := false
var is_casting := false  # Attaque spéciale en cours
var special_timer := 0.0
var minions : Array = []  # Ennemis qu'il a invoqués

func _ready() -> void:
	super()
	navigation_agent.path_desired_distance = 24.0  # Trop large pour suivre le chemin au pixel près
	special_timer = special_cooldown * 0.6

func start_fight(player: Character) -> void:
	if is_fighting:
		return
	is_fighting = true
	target = player
	EVENTS.emit_signal("boss_fight_started", self)

func _physics_process(delta: float) -> void:
	if not is_fighting and get_hp() > 0:
		_set_animation("idleDown")
		return
	if target and target.current_state == STATE.DEAD:
		target = null
	if is_casting and get_hp() > 0 and not current_state in [STATE.STUNNED, STATE.DEAD]:
		_process_special(delta)
		return
	super(delta)

	if target == null or current_state in [STATE.STUNNED, STATE.DEAD]:
		return
	special_timer -= delta
	if special_timer <= 0 and current_state != STATE.ATTACK:
		_start_special()

# Le boss connaît la position du joueur dès le début du combat et ne le perd jamais de vue
func _on_detection_area_body_entered(_body: Node2D) -> void:
	pass

func _on_detection_area_body_exited(_body: Node2D) -> void:
	pass

# --- Attaque spéciale -------------------------------------------------------------

func _start_special() -> void:
	is_casting = true
	special_timer = special_cooldown
	moving_direction = Vector2.ZERO
	velocity = Vector2.ZERO
	_set_animation("special")

# Effet de l'attaque spéciale : à redéfinir selon le boss
func _special_effect() -> void:
	pass

# Appelée à chaque frame pendant l'attaque spéciale (charge du bourreau...)
func _process_special(_delta: float) -> void:
	pass

func _end_special() -> void:
	is_casting = false
	current_state = STATE.IDLE

func _on_frame_changed() -> void:
	super()
	if is_casting and animated_sprite.animation == "special" and animated_sprite.frame == 2:
		_special_effect()

func _on_animation_finished() -> void:
	super()
	if is_casting and animated_sprite.animation == "special":
		_end_special()

# --- Projectiles ------------------------------------------------------------------

func _shoot(projectile_scene: PackedScene, direction: Vector2) -> void:
	var projectile = projectile_scene.instantiate()
	projectile.direction = direction
	projectile.attack_damage = attack_damage
	projectile.position = position + direction * 30.0
	get_parent().add_child(projectile)

# Éventail dirigé vers le joueur (spread : angle total en degrés)
func _shoot_fan(projectile_scene: PackedScene, count: int, spread: float) -> void:
	if target == null:
		return
	var aim := (target.global_position - global_position).angle()
	for i in range(count):
		var angle := lerpf(-spread / 2.0, spread / 2.0, i / float(count - 1))
		_shoot(projectile_scene, Vector2.from_angle(aim + deg_to_rad(angle)))

# Tout autour de lui, dont un projectile droit sur le joueur (il ne suffit pas de rester immobile)
func _shoot_circle(projectile_scene: PackedScene, count: int) -> void:
	if target == null:
		return
	var aim := (target.global_position - global_position).angle()
	for i in range(count):
		_shoot(projectile_scene, Vector2.from_angle(aim + TAU * i / count))

# --- Dégâts et mort ---------------------------------------------------------------

func _deal_damage(damage: int) -> void:
	super(damage)
	EVENTS.emit_signal("boss_hp_changed", current_health)
	if not is_enraged and current_health > 0 and current_health <= max_health / 2.0:
		is_enraged = true
		_on_enraged()

func _on_enraged() -> void:
	speed_multiplier *= 1.2
	special_cooldown *= 0.7
	animated_sprite.self_modulate = ENRAGED_COLOR
	_say(enraged_text)

# Trop massif pour être interrompu : il clignote mais continue son attaque
func _hurt() -> void:
	if current_state != STATE.DEAD:
		flash_opacity(0.3, 0.1, 1)

func _get_stunned(duration: float) -> void:
	is_casting = false
	super(duration)

func die() -> void:
	if current_state == STATE.DEAD:
		return
	super()
	# Ses invocations disparaissent avec lui, sinon la porte resterait fermée
	for minion in minions:
		if is_instance_valid(minion):
			minion._deal_damage(minion.max_health)
	EVENTS.emit_signal("boss_defeated", self)

# Pas d'animation "dead" : il s'écroule lourdement sur le côté
func _on_death_finished() -> void:
	_fall_and_fade(0.8)

# Petite réplique qui flotte au-dessus de sa tête
func _say(text: String) -> void:
	var label := Label.new()
	label.theme = THEME
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color", Color(0.29, 0.09, 0.13))
	label.add_theme_constant_override("outline_size", 4)
	label.size = Vector2(300, 20)
	label.position = Vector2(-150, -96)
	label.z_index = 10
	add_child(label)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", -112.0, 1.6)
	tween.tween_property(label, "modulate:a", 0.0, 0.4)
	tween.tween_callback(label.queue_free)
