extends Node2D
class_name DungeonGenerator

enum CELL_TYPE {
	EMPTY,
	WALL
}

@export var grid_size := Vector2(10,10)
@export var min_path_length := 6  # Distance minimale entrée -> sortie
@export var max_generation_attempts := 50
@export var entry_tile_source := 1
@export var entry_tile_id := Vector2i(0, 0)
@export var exit_tile_source := 2
@export var exit_tile_id := Vector2i(0, 0)
@export var player_scene : PackedScene  # La scène du player
@export var enemy_scenes : Array[PackedScene] = []  # Les scènes d'ennemis à spawner, du plus simple au plus dangereux
@export var min_enemies_per_level := 1  # Nombre minimum d'ennemis par level
@export var max_enemies_per_level := 5  # Nombre maximum d'ennemis par level
@export var spawn_radius := 200.0  # Pas d'ennemi à moins de ce rayon du point d'apparition du joueur (centre du level)
@export var jar_scene : PackedScene  # Pot cassable (drop aléatoire via son DropperBehavior)
@export var min_jars_per_level := 1
@export var max_jars_per_level := 4
@export var jar_entry_bonus := 0  # Pots en plus dans le level d'entrée
@export var chest_scene : PackedScene  # Coffre de récompense, apparaît quand la dernière salle est vidée
@export var reward_chest_base_coins := 20  # Pièces du coffre : base + par_salle * profondeur + 0..5
@export var reward_chest_coins_per_room := 2
@export var level_spacing := Vector2(1920, 1080)  # Espacement entre chaque level (taille d'un level)
var grid : Array = []
@onready var tile_map : TileMapLayer = $TileMapLayer
@onready var control : Control = $Celldistances

var walker_array : Array = []
var djikstra_map : Array = []  # Array[CellDistance], distance depuis l'entrée
var level_instances : Array = []  # Triés par distance croissante depuis l'entrée

var _dist_from_entry : Dictionary = {}  # Vector2i -> int
var _dist_from_exit : Dictionary = {}   # Vector2i -> int
var _cell_distances : Dictionary = {}   # Vector2i -> CellDistance
var _level_by_cell : Dictionary = {}    # Vector2i -> level

var environment : EnvironmentData  # Environnement de la partie en cours
var level_scenes : Array = []  # Array[PackedScene], les salles de cet environnement
var boss : Boss  # Boss de la dernière salle (null si le biome n'en a pas)
var entry_cell : Vector2
var exit_cell : Vector2

func get_djikstra_map() -> Array:
	return djikstra_map

func get_entry_cell() -> Vector2:
	return entry_cell

func get_exit_cell() -> Vector2:
	return exit_cell

func get_distance_to_entry(cell: Vector2) -> int:
	return _dist_from_entry.get(Vector2i(cell), -1)

func get_distance_to_exit(cell: Vector2) -> int:
	return _dist_from_exit.get(Vector2i(cell), -1)

func get_level_at(cell: Vector2) -> Node2D:
	return _level_by_cell.get(Vector2i(cell), null)

func _ready() -> void:
	control.position = tile_map.position
	control.scale = tile_map.scale
	_apply_dungeon_level()
	_add_end_screens()
	add_child(BossBar.new())
	EVENTS.change_level.connect(_on_EVENTS_change_level)
	EVENTS.boss_defeated.connect(_on_EVENTS_boss_defeated)
	_generate_dungeon()

# Biome où en est la partie et taille du donjon selon le niveau atteint (autoload GAME)
func _apply_dungeon_level() -> void:
	environment = GAME.get_environment(GAME.current_environment)
	grid_size = Vector2.ONE * GAME.get_grid_size()
	min_path_length = GAME.get_min_path_length()
	Utils.debug_log("Dungeon level ", GAME.dungeon_level, " (", environment.environment_name, "): grid ", grid_size, ", min path ", min_path_length)

# Écrans de fin de partie (recommencer / menu principal)
func _add_end_screens() -> void:
	var end_screen_script := preload("res://Scenes/UI/end_screen.gd")
	# Le bilan est lu après que GAME a versé les pièces dans la banque
	# (GAME est un autoload, il est connecté aux signaux avant ces écrans)
	add_child(end_screen_script.new("VOUS ÊTES MORT", Color(0.85, 0.15, 0.15),
			Color(0.1, 0, 0, 0.75), EVENTS.player_died, true, GAME.get_death_summary))
	add_child(end_screen_script.new("LE TEMPS REMONTE !", Color(0.73, 0.55, 0.88),
			Color(0.05, 0.02, 0.09, 0.8), EVENTS.environment_unlocked, false, GAME.get_unlock_summary))
	add_child(end_screen_script.new("PRINCESSE SAUVÉE !", Color(0.95, 0.85, 0.35),
			Color(0.02, 0.02, 0.06, 0.8), EVENTS.player_won, false, GAME.get_victory_summary))

func _generate_dungeon() -> void:
	Utils.debug_log("Starting dungeon generation")
	_clear_levels()

	# On recommence la génération du layout tant que le chemin est trop court
	# (boucle au lieu d'un appel récursif, qui construisait les levels plusieurs fois)
	var attempt := 0
	while true:
		attempt += 1
		_generate_layout()
		var max_distance := _get_max_distance()
		if max_distance >= min_path_length or attempt >= max_generation_attempts:
			if max_distance < min_path_length:
				push_warning("Dungeon: chemin le plus long = %d (< %d) après %d essais" % [max_distance, min_path_length, attempt])
			break

	exit_cell = _find_farthest_cell()
	_dist_from_exit = _compute_distances(exit_cell)

	_update_grid()
	_place_entry_and_exit_cells()
	_display_djikstra_map()
	await _generate_levels()
	Utils.debug_log("Dungeon generation completed in ", attempt, " attempt(s)")
	_spawn_player()

# --- Layout -----------------------------------------------------------------

func _generate_layout() -> void:
	_init_grid()
	var start_cell := _get_rdm_cell()
	_place_walker(start_cell, GAME.get_walker_steps())
	while not walker_array.is_empty():
		# On itère sur une copie : les walkers peuvent être ajoutés/retirés pendant step()
		for walker in walker_array.duplicate():
			if walker in walker_array:
				walker.step(_get_accessible_cells(walker.cell))

	entry_cell = _find_random_empty_cell()
	_dist_from_entry = _compute_distances(entry_cell)
	_build_djikstra_map()

func _init_grid() -> void:
	grid.clear()
	for x in range(grid_size.x):
		grid.append([])
		for y in range(grid_size.y):
			grid[x].append(CELL_TYPE.WALL)

func _update_grid() -> void:
	tile_map.clear()
	for x in range(grid_size.x):
		for y in range(grid_size.y):
			if grid[x][y] == CELL_TYPE.WALL:
				tile_map.set_cell(Vector2i(x, y), 0, Vector2i(0, 0))

func set_cell(cell: Vector2, cell_type: int) -> void:
	grid[int(cell.x)][int(cell.y)] = cell_type

func is_empty_cell(cell: Vector2) -> bool:
	return is_inside_grid(cell) and grid[int(cell.x)][int(cell.y)] == CELL_TYPE.EMPTY

func _place_walker(cell : Vector2, max_steps := 9, nb_sub_walkers := 2) -> void:
	var walker = Walker.new(max_steps, cell, nb_sub_walkers)
	# Le walker émet "moved" dans son _init, avant qu'on soit connecté :
	# on creuse donc sa cellule de départ ici.
	set_cell(cell, CELL_TYPE.EMPTY)
	walker_array.append(walker)
	add_child(walker)
	walker.moved.connect(_on_walker_moved)
	walker.arrived.connect(_on_walker_arrived.bind(walker))
	walker.created_sub_walker.connect(_on_created_sub_walker)

func _get_accessible_cells(cell: Vector2) -> Array:
	var accesibles_cells = []
	for adjacent in Utils.get_adjacents_cells(cell):
		if is_inside_grid(adjacent) and grid[int(adjacent.x)][int(adjacent.y)] == CELL_TYPE.WALL:
			accesibles_cells.append(adjacent)
	return accesibles_cells

func is_inside_grid(cell: Vector2) -> bool:
	return cell.x >= 0 and cell.x < grid_size.x and cell.y >= 0 and cell.y < grid_size.y

func _get_rdm_cell() -> Vector2:
	return Vector2(randi() % int(grid_size.x), randi() % int(grid_size.y))

func _find_random_empty_cell() -> Vector2:
	var empty_cells = []
	for x in range(grid_size.x):
		for y in range(grid_size.y):
			if grid[x][y] == CELL_TYPE.EMPTY:
				empty_cells.append(Vector2(x, y))

	if empty_cells.size() > 0:
		return empty_cells[randi() % empty_cells.size()]
	return Vector2(0, 0)

# --- Djikstra map -------------------------------------------------------------

# BFS depuis une cellule (toutes les arêtes valent 1, donc BFS == Dijkstra)
func _compute_distances(origin: Vector2) -> Dictionary:
	var distances := {}
	var start := Vector2i(origin)
	distances[start] = 0
	var queue : Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var current : Vector2i = queue[head]
		head += 1
		for adjacent in Utils.get_adjacents_cells(Vector2(current)):
			var adj := Vector2i(adjacent)
			if distances.has(adj) or not is_empty_cell(adjacent):
				continue
			distances[adj] = distances[current] + 1
			queue.append(adj)
	return distances

func _build_djikstra_map() -> void:
	djikstra_map.clear()
	_cell_distances.clear()
	for cell in _dist_from_entry:
		var cell_distance := CellDistance.new(Vector2(cell), _dist_from_entry[cell])
		djikstra_map.append(cell_distance)
		_cell_distances[cell] = cell_distance
	djikstra_map.sort_custom(func(a, b): return a.distance < b.distance)

func compute_cell_distance(cell : Vector2, _distance : int = 0) -> void:
	entry_cell = cell
	_dist_from_entry = _compute_distances(cell)
	_build_djikstra_map()

func get_djikstra_cell_dist(cell : Vector2) -> CellDistance:
	return _cell_distances.get(Vector2i(cell), null)

func _get_max_distance() -> int:
	var max_distance := 0
	for cell_distance in djikstra_map:
		max_distance = maxi(max_distance, cell_distance.distance)
	return max_distance

func _find_farthest_cell() -> Vector2:
	if djikstra_map.is_empty():
		return entry_cell
	var max_distance := _get_max_distance()
	var farthest_cells = []
	for cell_distance in djikstra_map:
		if cell_distance.distance == max_distance:
			farthest_cells.append(cell_distance.cell)
	return farthest_cells[randi() % farthest_cells.size()]

# Voisin vers lequel la distance (entrée ou sortie) diminue => chemin le plus court
func _get_downhill_neighbor(cell: Vector2, distances: Dictionary) -> Variant:
	var key := Vector2i(cell)
	if not distances.has(key) or distances[key] == 0:
		return null
	for adjacent in Utils.get_adjacents_cells(cell):
		var adj := Vector2i(adjacent)
		if distances.has(adj) and distances[adj] == distances[key] - 1:
			return adjacent
	return null

func get_neighbor_cells(cell: Vector2) -> Array:
	var neighbors = []
	for adjacent in Utils.get_adjacents_cells(cell):
		if is_empty_cell(adjacent):
			neighbors.append(adjacent)
	return neighbors

# Chemin principal entrée -> sortie, déduit de la djikstra map
func get_main_path() -> Array:
	var path = [exit_cell]
	var current = exit_cell
	while true:
		var previous = _get_downhill_neighbor(current, _dist_from_entry)
		if previous == null:
			break
		path.push_front(previous)
		current = previous
	return path

func _display_djikstra_map() -> void:
	for child in control.get_children():
		child.queue_free()
	var tile_size = Vector2(tile_map.tile_set.tile_size)
	for cell_distance in djikstra_map:
		var label = Label.new()
		label.text = str(cell_distance.distance)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var local_pos = tile_map.map_to_local(Vector2i(cell_distance.cell))
		label.position = local_pos - tile_size / 2
		label.size = tile_size
		label.add_theme_font_size_override("font_size", 64)
		control.add_child(label)

# --- Levels -----------------------------------------------------------------

func _generate_levels() -> void:
	level_scenes = environment.level_scenes.map(func(path): return load(path))
	if level_scenes.is_empty():
		push_warning("No level scene assigned!")
		return

	level_instances.clear()
	_level_by_cell.clear()

	# djikstra_map est déjà triée par distance croissante (entrée -> sortie)
	Utils.debug_log("Generating ", djikstra_map.size(), " levels from djikstra map")

	for i in range(djikstra_map.size()):
		var cell_distance : CellDistance = djikstra_map[i]
		var level_instance = _pick_level_scene(cell_distance.cell).instantiate()
		level_instance.name = "Level_%d_%d" % [int(cell_distance.cell.x), int(cell_distance.cell.y)]
		level_instance.position = cell_distance.cell * level_spacing

		if level_instance.has_method("set_cell_data"):
			level_instance.set_cell_data(cell_distance.cell, cell_distance.distance, i, djikstra_map.size())

		add_child(level_instance)
		if level_instance.has_method("set_active"):
			level_instance.set_active(cell_distance.distance == 0)  # UI visible seulement dans l'entrée
		level_instances.append(level_instance)
		_level_by_cell[Vector2i(cell_distance.cell)] = level_instance

	# Navigation selon la djikstra map :
	#  - next     = voisin qui rapproche de la sortie
	#  - previous = voisin qui rapproche de l'entrée
	for i in range(level_instances.size()):
		var cell : Vector2 = djikstra_map[i].cell
		var level = level_instances[i]
		var next_cell = _get_downhill_neighbor(cell, _dist_from_exit)
		var prev_cell = _get_downhill_neighbor(cell, _dist_from_entry)
		var next_level = get_level_at(next_cell) if next_cell != null else null
		var prev_level = get_level_at(prev_cell) if prev_cell != null else null
		if level.has_method("set_navigation"):
			level.set_navigation(prev_level, next_level, i)
		if "neighbors" in level:
			var neighbors := {}
			for neighbor_cell in get_neighbor_cells(cell):
				neighbors[Vector2i(neighbor_cell - cell)] = get_level_at(neighbor_cell)
			level.neighbors = neighbors

	# Spawner les objets APRES que tous les levels soient prêts :
	# on attend que les collisions des TileMap soient créées et enregistrées
	# dans le moteur physique, sinon le test "place libre" ne voit pas les murs.
	await get_tree().process_frame
	await _wait_physics()

	# 1) Les pots d'abord...
	# (la salle du boss est laissée vide : une arène où on peut bouger)
	var boss_level = get_level_at(exit_cell) if environment.boss_scene != "" else null
	for i in range(level_instances.size()):
		if level_instances[i] != boss_level:
			_spawn_jars_in_level(level_instances[i], djikstra_map[i].distance)

	# 2) ...on laisse le moteur physique les enregistrer, pour que les ennemis
	#    n'apparaissent pas dedans
	await _wait_physics()

	for i in range(level_instances.size()):
		if level_instances[i] == boss_level:
			_spawn_boss(boss_level, djikstra_map[i].distance)
		else:
			_spawn_enemies_in_level(level_instances[i], djikstra_map[i].distance)

	# Récompense de fin : le coffre apparaît quand la dernière salle est vidée
	var exit_level = get_level_at(exit_cell)
	if exit_level and exit_level.has_signal("room_finished"):
		exit_level.room_finished.connect(_spawn_reward_chest.bind(exit_level), CONNECT_ONE_SHOT)

	# Une salle sans ennemi (aucune place trouvée...) doit quand même ouvrir sa porte
	await _wait_physics()
	for level in level_instances:
		if level.has_method("check_room_finished"):
			level.check_room_finished()

	Utils.debug_log("Created ", level_instances.size(), " level instances, main path: ", get_main_path())

# Salle au hasard dans l'environnement, différente des salles voisines déjà placées
func _pick_level_scene(cell: Vector2) -> PackedScene:
	if cell == exit_cell and environment.boss_level_scene != "":
		return load(environment.boss_level_scene)
	var choices := level_scenes.duplicate()
	for neighbor_cell in get_neighbor_cells(cell):
		var neighbor = get_level_at(neighbor_cell)
		if neighbor and choices.size() > 1:
			choices = choices.filter(func(scene): return scene.resource_path != neighbor.scene_file_path)
	return choices.pick_random()

func _spawn_player() -> void:
	if player_scene == null:
		push_warning("No player scene assigned!")
		return

	var first_level = get_level_at(entry_cell)
	if first_level == null:
		push_warning("No levels generated!")
		return

	var player = player_scene.instantiate()
	player.position = _get_level_center(first_level)
	first_level.add_child(player)
	player.set_camera_limits(first_level.get_camera_area())

	Utils.debug_log("Player spawned in entry level ", entry_cell)

	# Si l'écran est noir (on vient de "Recommencer"), on termine la transition :
	# change_level affiche "Salle 1" puis refait apparaître l'image
	if TRANSITION.is_transitioning:
		get_tree().paused = true
		EVENTS.emit_signal("change_level", first_level)

func _spawn_enemies_in_level(level_instance: Node2D, distance: int) -> void:
	if enemy_scenes.is_empty():
		return

	# Plus loin de l'entrée = plus d'ennemis
	var base_count = randi_range(min_enemies_per_level, max_enemies_per_level)
	var distance_bonus = int(distance / 3.0)  # +1 ennemi tous les 3 tiles de distance
	var enemy_count = min(base_count + distance_bonus + GAME.get_enemy_count_bonus(),
			max_enemies_per_level * 2)
	# Les types d'ennemis se débloquent avec la profondeur
	var type_count = mini(GAME.get_enemy_type_count(distance), enemy_scenes.size())

	# Position aléatoire dans la zone jouable du level, loin des murs
	# et loin du centre (où le joueur arrive)
	var center := _get_level_center(level_instance)
	var occupied := []
	var spawned := 0

	for i in range(enemy_count):
		var pos := _find_spawn_position(level_instance, center, spawn_radius, occupied)
		if pos == Vector2.INF:
			continue
		occupied.append(pos)
		var enemy = enemy_scenes[randi() % type_count].instantiate()
		_scale_enemy(enemy, distance)
		enemy.position = pos
		level_instance.add_child(enemy)
		spawned += 1

	Utils.debug_log("Spawned ", spawned, " enemies in level at distance ", distance)

# Le boss attend entre le joueur (qui arrive au centre) et la porte
func _spawn_boss(boss_level: Node2D, distance: int) -> void:
	boss = load(environment.boss_scene).instantiate()
	_scale_enemy(boss, distance)
	boss.position = _get_level_center(boss_level) - Vector2(0, 95)
	boss_level.add_child(boss)

# Dialogues de l'histoire (voir Autoload/Story.gd) et début du combat, une fois la salle affichée
func _on_EVENTS_change_level(new_level: Node2D) -> void:
	await TRANSITION.finished
	if new_level == get_level_at(entry_cell):
		await _play_entry_story()
	elif boss and new_level == boss.get_parent():
		await STORY.play_once("boss_" + environment.environment_name, environment.boss_lines)
		boss.start_fight(get_tree().get_first_node_in_group("Player"))

func _play_entry_story() -> void:
	await STORY.play_once("intro_" + environment.environment_name, environment.intro_lines)
	# Le Sablier a ramené Kevin au début
	var last_beaten := GAME.get_last_beaten_environment()
	if GAME.current_environment == 0 and last_beaten:
		await STORY.play_once("restart_" + last_beaten.environment_name, last_beaten.restart_lines)

func _on_EVENTS_boss_defeated(_boss: Boss) -> void:
	STORY.play_once("defeated_" + environment.environment_name, environment.boss_defeated_lines)

# Coffre de récompense de la dernière salle. Sa valeur grandit avec la longueur
# du donjon (environ 32 à 43 pièces pour une sortie à 6-9 salles de l'entrée).
func _spawn_reward_chest(exit_level: Node2D) -> void:
	if chest_scene == null:
		return
	var distance := get_distance_to_entry(exit_cell)
	var coins := reward_chest_base_coins + reward_chest_coins_per_room * distance + randi_range(0, 5)
	coins = int(coins * GAME.get_reward_multiplier())

	# Au centre de la salle si la place est libre et que le joueur n'y est pas, sinon ailleurs
	var player_pos := Vector2.INF
	for child in exit_level.get_children():
		if child is Character:
			player_pos = child.position
	var pos := _get_level_center(exit_level)
	var center_blocked := player_pos != Vector2.INF and pos.distance_to(player_pos) < 64.0
	if center_blocked or not exit_level.is_position_free(pos, 32.0):
		pos = exit_level.get_random_spawn_position(player_pos, 64.0)
	if pos == Vector2.INF:
		pos = _get_level_center(exit_level)

	var chest = chest_scene.instantiate()
	chest.coin_count = coins
	chest.position = pos
	exit_level.add_child(chest)

	# Petite apparition
	chest.scale = Vector2.ZERO
	var tween := chest.create_tween()
	tween.tween_property(chest, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Utils.debug_log("Reward chest with ", coins, " coins")

func _spawn_jars_in_level(level_instance: Node2D, distance: int) -> void:
	if jar_scene == null:
		return

	var jar_count := randi_range(min_jars_per_level, max_jars_per_level)
	if distance == 0:
		jar_count += jar_entry_bonus

	# Les pots ne doivent pas apparaître sur le joueur (centre) : on garde un petit rayon libre
	var center := _get_level_center(level_instance)
	var occupied := []

	for i in range(jar_count):
		var pos := _find_spawn_position(level_instance, center, 64.0, occupied)
		if pos == Vector2.INF:
			continue
		occupied.append(pos)
		var jar = jar_scene.instantiate()
		jar.position = pos
		level_instance.add_child(jar)

	Utils.debug_log("Spawned ", occupied.size(), " jars in level at distance ", distance)

func _find_spawn_position(level_instance: Node2D, avoid_point: Vector2, avoid_radius: float, occupied: Array) -> Vector2:
	if level_instance.has_method("get_random_spawn_position"):
		return level_instance.get_random_spawn_position(avoid_point, avoid_radius, occupied)
	return Vector2.INF

func _wait_physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame

# Ennemis plus forts selon le niveau du donjon et la profondeur de la salle.
# Appelé avant add_child : current_health est initialisé à max_health dans _ready.
func _scale_enemy(enemy: Node, depth: int) -> void:
	if "max_health" in enemy:
		enemy.max_health = GAME.get_enemy_max_health(enemy.max_health, depth)
	if "attack_damage" in enemy:
		enemy.attack_damage = GAME.get_enemy_damage(enemy.attack_damage, depth)
	if "speed_multiplier" in enemy:
		enemy.speed_multiplier = GAME.get_enemy_speed_multiplier(depth)

func _get_level_center(level_instance: Node2D) -> Vector2:
	if level_instance.has_method("get_center_position"):
		return level_instance.get_center_position()
	return level_spacing / 2

func _clear_levels() -> void:
	for level_instance in level_instances:
		if is_instance_valid(level_instance):
			level_instance.queue_free()
	level_instances.clear()
	_level_by_cell.clear()

func _place_entry_and_exit_cells() -> void:
	tile_map.set_cell(Vector2i(entry_cell), entry_tile_source, entry_tile_id)
	tile_map.set_cell(Vector2i(exit_cell), exit_tile_source, exit_tile_id)

# --- Walker callbacks -----------------------------------------------------------

func _on_walker_moved(new_cell: Vector2) -> void:
	set_cell(new_cell, CELL_TYPE.EMPTY)

func _on_walker_arrived(walker: Walker) -> void:
	walker_array.erase(walker)
	walker.queue_free()

func _on_created_sub_walker(cell: Vector2, max_steps: int, nb_sub_walkers: int) -> void:
	_place_walker(cell, max_steps, nb_sub_walkers)

class CellDistance :
	var cell := Vector2.INF
	var distance : int = -1

	func _init(_cell : Vector2, _distance : int) -> void:
		cell = _cell
		distance = _distance
