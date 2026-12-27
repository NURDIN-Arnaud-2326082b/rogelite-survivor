extends Node2D

# Tests automatiques du jeu : combat, ennemis, flèches, caméra et génération du donjon.
#  - dans l'éditeur : ouvrir Tests/tests.tscn puis F6, le résultat s'affiche dans la console
#  - en ligne de commande (beaucoup plus rapide) :
#    godot --headless --fixed-fps 60 res://Tests/tests.tscn
#
# Pour ajouter un test : écrire une fonction _test_xxx() et l'appeler dans _ready().
# Ne jamais tuer le joueur dans un test : sa mort verse les pièces dans la vraie sauvegarde.

const LEVEL_SCENE := preload("res://Scenes/level.tscn")
const PLAYER_SCENE := preload("res://Scenes/Actors/Character/Character.tscn")
const ARROW_SCENE := preload("res://Scenes/objects/Arrows/arrow.tscn")
const ENEMY_PATH := "res://Scenes/Actors/Enemies/%s.tscn"
const ENEMIES := ["Skeleton", "Goblin", "Bat", "Archer", "Ogre", "Knight", "Necromancer"]

var level : Node2D
var player : Character
var nb_success := 0
var nb_failed := 0

func _ready() -> void:
	await _test_melee()
	await _test_block_and_parry()
	await _test_stun_duration()
	await _test_knight_guard()
	await _test_arrow()
	for enemy_name in ENEMIES:
		await _test_enemy(enemy_name)
	await _test_necromancer_minions()
	await _test_killed_while_attacking()
	await _test_camera_limits()
	await _test_obstacle()
	for index in range(GAME.ENVIRONMENTS.size()):
		await _test_environment(GAME.get_environment(index))
	_test_environment_unlock()
	await _test_dungeon()

	print("\n%d tests réussis, %d échoués" % [nb_success, nb_failed])
	get_tree().quit(1 if nb_failed > 0 else 0)

# --- Outils -----------------------------------------------------------------------

func _check(test_name: String, success: bool) -> void:
	if success:
		nb_success += 1
		print("[OK]    ", test_name)
	else:
		nb_failed += 1
		print("[ÉCHEC] ", test_name)

func _wait_frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

# Nouvelle salle vide avec le joueur au centre
func _new_room(level_scene := LEVEL_SCENE) -> void:
	if level:
		level.queue_free()
		await _wait_frames(2)
	level = level_scene.instantiate()
	add_child(level)
	await _wait_frames(3)
	player = PLAYER_SCENE.instantiate()
	player.max_health = 1000
	player.position = level.get_center_position()
	level.add_child(player)
	await _wait_frames(2)

# frozen : l'ennemi ne réfléchit pas et ne bouge pas (tests de combat précis)
func _add_enemy(enemy_name: String, offset: Vector2, frozen := false) -> Enemy:
	var enemy = load(ENEMY_PATH % enemy_name).instantiate()
	enemy.position = player.position + offset
	level.add_child(enemy)
	enemy.set_physics_process(not frozen)
	await _wait_frames(3)
	return enemy

# Fait porter un coup à un acteur dans une direction
func _strike(actor: Actor, direction: Vector2) -> void:
	actor.facing_direction = direction
	actor._update_attack_hitbox_position()
	await _wait_frames(3)
	actor.has_attacked = false
	actor._attack_effect()
	actor.has_attacked = false

func _kill(enemy: Enemy) -> void:
	enemy._deal_damage(enemy.max_health)

# --- Combat -----------------------------------------------------------------------

func _test_melee() -> void:
	await _new_room()
	var skeleton := await _add_enemy("Skeleton", Vector2(30, 0), true)
	var enemy_hp := skeleton.get_hp()
	await _strike(player, Vector2.RIGHT)
	_check("le joueur blesse un ennemi devant lui", skeleton.get_hp() == enemy_hp - player.attack_damage)
	enemy_hp = skeleton.get_hp()
	await _strike(player, Vector2.LEFT)
	_check("le joueur ne touche pas derrière lui", skeleton.get_hp() == enemy_hp)
	var player_hp := player.get_hp()
	await _strike(skeleton, Vector2.LEFT)
	_check("un ennemi blesse le joueur", player.get_hp() == player_hp - skeleton.attack_damage)

func _test_block_and_parry() -> void:
	await _new_room()
	var skeleton := await _add_enemy("Skeleton", Vector2(30, 0), true)
	var hp := player.get_hp()
	player.set_physics_process(false)

	player.current_state = Actor.STATE.BLOCK
	player.facing_direction = Vector2.RIGHT
	await _strike(skeleton, Vector2.LEFT)
	_check("un coup de face est bloqué", player.get_hp() == hp)

	player.parry_window_timer = 0.2
	await _strike(skeleton, Vector2.LEFT)
	_check("une parade étourdit l'attaquant", player.get_hp() == hp and skeleton.current_state == Actor.STATE.STUNNED)

	player.current_state = Actor.STATE.BLOCK
	player.facing_direction = Vector2.LEFT
	await _strike(skeleton, Vector2.LEFT)
	_check("un coup dans le dos n'est pas bloqué", player.get_hp() == hp - skeleton.attack_damage)

func _test_stun_duration() -> void:
	await _new_room()
	var ogre := await _add_enemy("Ogre", Vector2(300, 0))
	ogre._get_stunned(2.0)
	await _wait_frames(60)
	ogre._hurt()
	await _wait_frames(50)
	_check("un ennemi étourdi le reste même s'il est frappé", ogre.current_state == Actor.STATE.STUNNED)
	await _wait_frames(20)
	_check("le stun se termine après 2 s", ogre.current_state != Actor.STATE.STUNNED)

func _test_knight_guard() -> void:
	await _new_room()
	var knight := await _add_enemy("Knight", Vector2(45, 0))
	var hp := knight.get_hp()
	await _strike(player, Vector2.RIGHT)
	_check("le chevalier bloque de face", knight.get_hp() == hp)
	knight.set_physics_process(false)
	knight.position = player.position + Vector2(30, 0)
	knight.current_state = Actor.STATE.BLOCK
	knight.facing_direction = Vector2.RIGHT
	await _strike(player, Vector2.RIGHT)
	_check("le chevalier est vulnérable dans le dos", knight.get_hp() == hp - player.attack_damage)

func _test_arrow() -> void:
	await _new_room()
	player.set_physics_process(false)
	var hp := player.get_hp()
	await _shoot_arrow()
	_check("une flèche blesse le joueur", player.get_hp() == hp - 1)
	await _wait_frames(30)  # Fin de l'animation "hurt"
	hp = player.get_hp()
	player.current_state = Actor.STATE.BLOCK
	player.facing_direction = Vector2.LEFT
	await _shoot_arrow()
	_check("une flèche peut être bloquée", player.get_hp() == hp)

func _shoot_arrow() -> void:
	var arrow = ARROW_SCENE.instantiate()
	arrow.direction = Vector2.RIGHT
	arrow.position = player.position - Vector2(100, 0)
	level.add_child(arrow)
	await _wait_frames(30)

# --- Ennemis ----------------------------------------------------------------------

func _test_enemy(enemy_name: String) -> void:
	await _new_room()
	var enemy := await _add_enemy(enemy_name, Vector2(-150, 0))
	var hp := player.get_hp()
	var frames := 0
	while player.get_hp() == hp and frames < 600:
		await _wait_frames(1)
		frames += 1
	_check("%s : attaque le joueur" % enemy_name, player.get_hp() < hp)

	for other in get_tree().get_nodes_in_group("Enemies"):
		_kill(other)
	await _wait_frames(150)
	_check("%s : meurt et ouvre la porte" % enemy_name, not is_instance_valid(enemy) and level.is_room_finished)

func _test_necromancer_minions() -> void:
	await _new_room()
	var necromancer := await _add_enemy("Necromancer", Vector2(200, 0))
	await _wait_frames(600)
	_check("le nécromancien ne dépasse pas son maximum de squelettes", necromancer._count_minions() == necromancer.max_minions)
	_kill(necromancer)
	await _wait_frames(90)
	_check("la porte reste fermée tant qu'il reste des squelettes", not level.is_room_finished)

func _test_killed_while_attacking() -> void:
	await _new_room()
	player.set_physics_process(false)
	var hp := player.get_hp()
	var archer := await _add_enemy("Archer", Vector2(-150, 0))
	var frames := 0
	while archer.current_state != Actor.STATE.ATTACK and frames < 300:
		await _wait_frames(1)
		frames += 1
	_kill(archer)
	await _wait_frames(60)
	_check("un archer tué en pleine attaque ne tire plus", frames < 300 and player.get_hp() == hp)

# --- Caméra, environnements et donjon ---------------------------------------------

func _test_camera_limits() -> void:
	await _new_room()
	var area : Rect2 = level.get_camera_area()
	player.set_camera_limits(area)
	player.set_physics_process(false)
	var success := true
	for corner in [area.position, area.end, Vector2(area.position.x, area.end.y), Vector2(area.end.x, area.position.y)]:
		player.global_position = corner
		await _wait_frames(2)
		var view_size := get_viewport_rect().size
		var view := Rect2(player.camera.get_screen_center_position() - view_size / 2.0, view_size)
		success = success and area.grow(1.0).encloses(view)
	_check("la caméra ne montre jamais le vide", success)

# Squelette et joueur de part et d'autre d'une table : il doit en faire le tour, pas pousser dedans
func _test_obstacle() -> void:
	await _new_room(load("res://Scenes/Levels/Castle/castle_banquet.tscn"))
	player.set_physics_process(false)
	var table : Node2D = level.get_node("Obstacles").get_child(0)
	player.position = table.position + Vector2(0, 50)
	var skeleton := await _add_enemy("Skeleton", Vector2(0, -100))
	skeleton.target = player
	var frames := 0
	while skeleton.position.distance_to(player.position) > 45.0 and frames < 300:
		await _wait_frames(1)
		frames += 1
	_check("un ennemi contourne une table pour rejoindre le joueur", frames < 300)

# Dans chaque salle, un squelette placé dans chaque coin doit réussir à rejoindre le joueur
func _test_environment(environment: EnvironmentData) -> void:
	for level_path in environment.level_scenes:
		await _new_room(load(level_path))
		player.set_physics_process(false)
		var area : Rect2 = level.get_play_area().grow(-60.0)
		var enemies := []
		for corner in [area.position, area.end, Vector2(area.position.x, area.end.y), Vector2(area.end.x, area.position.y)]:
			var enemy := await _add_enemy("Skeleton", corner - player.position)
			enemy.target = player
			enemies.append(enemy)
		var frames := 0
		while not enemies.is_empty() and frames < 900:
			await _wait_frames(1)
			frames += 1
			enemies = enemies.filter(func(enemy): return is_instance_valid(enemy) \
					and enemy.position.distance_to(player.position) > 80.0)
		var room_name := level.scene_file_path.get_file().get_basename()
		_check("%s : les ennemis rejoignent le joueur dans %s" % [environment.environment_name, room_name], enemies.is_empty())

# On appelle directement la fonction de déblocage : passer par une vraie victoire
# écrirait dans la sauvegarde
func _test_environment_unlock() -> void:
	var saved_unlocked := GAME.unlocked_environments
	GAME.unlocked_environments = 1
	_check("seul le premier biome est débloqué au début", GAME.is_environment_unlocked(0) and not GAME.is_environment_unlocked(1))

	var last : int = GAME.ENVIRONMENTS.size() - 1
	var in_order := true
	for index in range(last):
		GAME.current_environment = index
		GAME._unlock_next_environment()
		in_order = in_order and GAME.unlocked_environments == index + 2 \
				and GAME.last_unlocked == GAME.get_environment(index + 1).environment_name
	_check("réussir un donjon débloque seulement le biome suivant", in_order)

	GAME.current_environment = 0
	GAME._unlock_next_environment()
	_check("refaire un ancien biome ne débloque et ne reverrouille rien", GAME.unlocked_environments == last + 1 and GAME.last_unlocked == "")

	GAME.current_environment = last
	GAME._unlock_next_environment()
	_check("le dernier biome peut être terminé", GAME.is_environment_completed(last) and GAME.last_unlocked == "")

	GAME.unlocked_environments = saved_unlocked
	GAME.current_environment = 0
	GAME.last_unlocked = ""

func _test_dungeon() -> void:
	level.queue_free()
	level = null
	var saved_level := GAME.dungeon_level
	GAME.dungeon_level = 1
	GAME.current_environment = 1
	var dungeon = load(GAME.GAME_SCENE).instantiate()
	add_child(dungeon)
	await _wait_frames(30)
	var rooms := GAME.get_environment(1).level_scenes.map(func(path): return load(path).resource_path)
	_check("le donjon est construit avec les salles du biome choisi", dungeon.level_instances.all(
			func(room): return room.scene_file_path in rooms))
	_check("la sortie est assez loin de l'entrée", dungeon.get_distance_to_entry(dungeon.exit_cell) >= GAME.get_min_path_length())

	var first_room_ok := true
	for child in dungeon.get_level_at(dungeon.entry_cell).get_children():
		if child is Enemy and not (child is Skeleton or child is Goblin):
			first_room_ok = false
	_check("la première salle n'a que des ennemis simples", first_room_ok)

	for i in range(2):  # Deux passes : un nécromancien peut invoquer juste avant de mourir
		for enemy in get_tree().get_nodes_in_group("Enemies"):
			_kill(enemy)
		await _wait_frames(100)
	_check("toutes les salles se terminent", dungeon.level_instances.all(func(room): return room.is_room_finished))
	GAME.dungeon_level = saved_level
	GAME.current_environment = 0
