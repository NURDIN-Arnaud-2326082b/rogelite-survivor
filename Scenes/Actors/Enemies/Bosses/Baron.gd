extends "res://Scenes/Actors/Enemies/Bosses/Boss.gd"
class_name Baron

# Baron Von Méchant (boss du château, dernier boss) : garde ses distances, lance des boules de
# magie et se téléporte. À la moitié de sa vie, il retourne son Sablier et récupère des PV.
# Les statistiques sont réglées dans Baron.tscn.

const ORB_SCENE := preload("res://Scenes/objects/MagicOrbs/magic_orb.tscn")

@export var orb_count := 3
@export var orb_spread := 50.0        # Angle total de l'éventail
@export var circle_orb_count := 10    # Boules lancées tout autour de lui avant de se téléporter
@export var rewind_heal := 0.25       # Part de sa vie récupérée avec le Sablier

var teleport_tween : Tween

# Un décor lui cache le joueur : il se rapproche au lieu de tirer dedans
func _choose_ai_state() -> AI_STATE:
	var ai_state := super()
	if ai_state == AI_STATE.ATTACK and current_state != STATE.ATTACK and not _can_see_target():
		return AI_STATE.CHASE
	return ai_state

# Une boule de magie peut-elle atteindre le joueur sans toucher un mur ou un décor ?
func _can_see_target() -> bool:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = CircleShape2D.new()
	query.shape.radius = 12.0
	query.transform = Transform2D(0.0, global_position)
	query.motion = target.global_position - global_position
	query.collision_mask = 1  # Calque "Murs"
	return get_world_2d().direct_space_state.cast_motion(query)[0] == 1.0

# Au lieu de frapper avec sa hitbox, il lance des boules de magie
func _attack_effect() -> void:
	if has_attacked:
		return
	has_attacked = true
	_shoot_fan(ORB_SCENE, orb_count, orb_spread)

func _special_effect() -> void:
	_shoot_circle(ORB_SCENE, circle_orb_count)
	_teleport()

func _teleport() -> void:
	var pos : Vector2 = get_parent().get_random_spawn_position(target.position if target else Vector2.INF, 220.0)
	if pos == Vector2.INF:
		return
	attack_cooldown_timer = attack_cooldown  # Laisse au joueur le temps de le rejoindre
	teleport_tween = create_tween()
	teleport_tween.tween_property(animated_sprite, "modulate:a", 0.0, 0.15)
	teleport_tween.tween_callback(func(): position = pos)
	teleport_tween.tween_property(animated_sprite, "modulate:a", 1.0, 0.15)

func _on_enraged() -> void:
	super()
	set_hp(current_health + int(max_health * rewind_heal))
	EVENTS.emit_signal("boss_hp_changed", current_health)

func die() -> void:
	if teleport_tween:
		teleport_tween.kill()
	super()
