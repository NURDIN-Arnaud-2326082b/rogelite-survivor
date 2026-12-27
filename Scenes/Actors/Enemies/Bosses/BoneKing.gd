extends "res://Scenes/Actors/Enemies/Bosses/Boss.gd"
class_name BoneKing

# Roi squelette (boss des catacombes) : alterne entre une volée d'os et l'invocation de
# squelettes. Énervé, il lance ses os tout autour de lui.
# Les statistiques sont réglées dans BoneKing.tscn.

const MINION_SCENE := preload("res://Scenes/Actors/Enemies/Skeleton.tscn")
const BONE_SCENE := preload("res://Scenes/objects/Bones/bone.tscn")

@export var max_minions := 2     # Nombre maximum de squelettes en vie en même temps
@export var bone_count := 5
@export var bone_spread := 80.0  # Angle total de la volée d'os

var summon_next := false

func _special_effect() -> void:
	if summon_next:
		_summon_skeletons()
	elif is_enraged:
		_shoot_circle(BONE_SCENE, bone_count * 2)
	else:
		_shoot_fan(BONE_SCENE, bone_count, bone_spread)
	summon_next = not summon_next

func _summon_skeletons() -> void:
	minions = minions.filter(func(minion): return is_instance_valid(minion) and minion.current_state != STATE.DEAD)
	while minions.size() < max_minions:
		var minion := _summon_minion(MINION_SCENE)
		if minion == null:
			return
		minion.target = target
		minions.append(minion)
