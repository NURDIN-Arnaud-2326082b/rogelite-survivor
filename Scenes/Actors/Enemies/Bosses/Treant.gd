extends "res://Scenes/Actors/Enemies/Bosses/Boss.gd"
class_name Treant

# Homme-arbre (boss de la forêt) : lent, mais il fait sortir des racines du sol, dont une
# toujours sous les pieds du joueur. Une fissure prévient où elles vont sortir (voir root.gd).
# Les statistiques sont réglées dans Treant.tscn.

const ROOT_SCENE := preload("res://Scenes/objects/Roots/root.tscn")

@export var root_count := 5          # Doublé quand il est énervé
@export var root_radius := 160.0     # Les racines sortent autour du joueur, dans ce rayon

func _special_effect() -> void:
	if target == null:
		return
	_grow_root(target.position)
	for i in range(root_count * (2 if is_enraged else 1) - 1):
		_grow_root(target.position + Vector2.from_angle(randf() * TAU) * randf_range(50.0, root_radius))

func _grow_root(pos: Vector2) -> void:
	var level = get_parent()
	if not level.get_play_area().has_point(pos):
		return
	var root = ROOT_SCENE.instantiate()
	root.position = pos
	root.attack_damage = attack_damage
	level.add_child(root)
