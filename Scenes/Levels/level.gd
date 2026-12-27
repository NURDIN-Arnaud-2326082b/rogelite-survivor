extends Node2D

signal room_finished

# Tous les types d'ennemis (Skeleton, Goblin...) héritent de ce script
const ENEMY_SCRIPT := preload("res://Scenes/Actors/Enemies/Enemy.gd")

var cell_position : Vector2
var distance_from_entry : int
var level_order : int  # 0 = entrée, dernier = sortie
var total_levels : int

var previous_level  # Level précédent dans le chemin
var next_level      # Level suivant dans le chemin
var neighbors : Dictionary = {}  # Vector2i(direction) -> level adjacent (rempli par le DungeonGenerator)

var is_room_finished := false

@export var spawn_margin := 24.0  # Distance minimale aux bords (murs) pour faire apparaître quelque chose
@export var spawn_check_radius := 24.0  # Rayon de place libre exigé autour d'un ennemi qui apparaît
@export_flags_2d_physics var spawn_collision_mask := 15  # Calques considérés comme obstacles (murs, joueur, ennemis, objets)
@export var door_clear_radius := 96.0  # Zone gardée libre devant la porte

@onready var _nav_region : NavigationRegion2D = get_node_or_null("NavigationRegion2D")
@onready var _walls : TileMapLayer = $Murs
@onready var _obstacles : Node2D = get_node_or_null("Obstacles")  # Décors solides (colonnes, arbres, tombes...)

# Zone jouable du level (le sol, sans les murs), en coordonnées locales, déduite du
# contour du NavigationRegion2D
func get_play_area() -> Rect2:
	if _nav_region and _nav_region.navigation_polygon and _nav_region.navigation_polygon.get_outline_count() > 0:
		var outline := _nav_region.navigation_polygon.get_outline(0)
		if outline.size() > 0:
			var rect := Rect2(outline[0], Vector2.ZERO)
			for v in outline:
				rect = rect.expand(v)
			rect.position += _nav_region.position
			return rect
	return Rect2(0, 0, 1152, 640)

# Zone que la caméra peut montrer (toute la salle, murs compris), en coordonnées globales
func get_camera_area() -> Rect2:
	var tile_size := Vector2(_walls.tile_set.tile_size)
	var area := Rect2(_walls.get_used_rect())
	return Rect2(_walls.to_global(area.position * tile_size), area.size * tile_size)

func get_center_position() -> Vector2:
	return get_play_area().get_center()

# Retire les décors solides de la zone de navigation pour que les ennemis les contournent.
# Fait au lancement : on peut donc déplacer ou ajouter des décors dans l'éditeur sans rien recalculer.
func _cut_obstacles_from_navigation() -> void:
	if _nav_region == null or _obstacles == null or _obstacles.get_child_count() == 0:
		return
	var source := NavigationMeshSourceGeometryData2D.new()
	for decor in _obstacles.get_children():
		var collision : CollisionShape2D = decor.get_node("CollisionShape2D")
		var rect := collision.shape.get_rect()
		rect.position += decor.position + collision.position - _nav_region.position
		source.add_obstruction_outline(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
				rect.end, Vector2(rect.position.x, rect.end.y)]))
	# Copie : la ressource est partagée par tous les levels qui utilisent la même scène
	var nav_polygon : NavigationPolygon = _nav_region.navigation_polygon.duplicate()
	NavigationServer2D.bake_from_source_geometry_data(nav_polygon, source)
	_nav_region.navigation_polygon = nav_polygon

func _is_on_navmesh(local_pos: Vector2) -> bool:
	if _nav_region == null or _nav_region.navigation_polygon == null:
		return true
	var nav_poly := _nav_region.navigation_polygon
	var p := local_pos - _nav_region.position
	for i in range(nav_poly.get_polygon_count()):
		var polygon := PackedVector2Array()
		for idx in nav_poly.get_polygon(i):
			polygon.append(nav_poly.vertices[idx])
		if Geometry2D.is_point_in_polygon(p, polygon):
			return true
	return false

# Position aléatoire à l'intérieur du level, loin des murs (et optionnellement loin d'un point)
# occupied : positions déjà réservées dans cette frame (objets pas encore enregistrés
# dans le moteur physique), à garder à au moins 2 * spawn_check_radius.
func get_random_spawn_position(avoid_point := Vector2.INF, avoid_radius := 0.0, occupied : Array = []) -> Vector2:
	var area := get_play_area().grow(-spawn_margin)
	if area.size.x <= 0 or area.size.y <= 0:
		return get_center_position()
	var door := get_node_or_null("Door") as Node2D
	for attempt in range(50):
		var pos := Vector2(randf_range(area.position.x, area.end.x), randf_range(area.position.y, area.end.y))
		if avoid_point != Vector2.INF and pos.distance_to(avoid_point) < avoid_radius:
			continue
		# Ne pas bloquer le passage de la porte
		if door and pos.distance_to(door.position) < door_clear_radius:
			continue
		if occupied.any(func(p): return pos.distance_to(p) < spawn_check_radius * 2.0):
			continue
		if _is_on_navmesh(pos) and is_position_free(pos):
			return pos
	return Vector2.INF  # Aucune place libre trouvée

# Vérifie avec le moteur physique qu'aucun corps (murs du TileMap, porte, autres ennemis...)
# n'occupe un cercle de rayon spawn_check_radius autour de la position (coordonnées locales).
# Les collisions du TileMap n'existent qu'après une frame physique : appeler après
# `await get_tree().physics_frame`.
func is_position_free(local_pos: Vector2, radius := spawn_check_radius) -> bool:
	var space := get_world_2d().direct_space_state
	var shape := CircleShape2D.new()
	shape.radius = radius
	var params := PhysicsShapeQueryParameters2D.new()
	params.shape = shape
	params.transform = Transform2D(0.0, to_global(local_pos))
	params.collision_mask = spawn_collision_mask
	params.collide_with_bodies = true
	params.collide_with_areas = false
	return space.intersect_shape(params, 1).is_empty()

# Chaque level contient sa propre UI : seule celle du level où se trouve le joueur
# est affichée et réagit aux touches (inventaire...). Les autres restent synchronisées
# via les signaux EVENTS mais sont cachées.
func set_active(active: bool) -> void:
	var ui_root := get_node_or_null("UI/UI") as CanvasItem
	if ui_root:
		ui_root.visible = active

func set_cell_data(cell: Vector2, distance: int, order: int, total: int) -> void:
	cell_position = cell
	distance_from_entry = distance
	level_order = order
	total_levels = total
	Utils.debug_log("Level #", order, "/", total, " - Distance: ", distance)

func set_navigation(prev, next, order: int) -> void:
	previous_level = prev
	next_level = next
	level_order = order

var _is_teleporting := false

# Le level de sortie est le seul sans level suivant
func is_exit_level() -> bool:
	return next_level == null and previous_level != null

func go_to_next_level():
	if is_exit_level():
		# Porte de la dernière salle franchie : biome suivant ou fin de la partie
		if not _is_teleporting:
			_is_teleporting = true
			Utils.debug_log("Dungeon cleared!")
			GAME.finish_environment()
		return
	_request_teleport(next_level)

func go_to_previous_level():
	_request_teleport(previous_level)

# Appelé depuis un callback physique (body_entered de la porte) : on ne peut pas
# retirer/ajouter un corps physique pendant le traitement des collisions, donc
# la téléportation est différée à la fin de la frame. Le verrou évite que les
# body_entered répétés de la même frame déclenchent plusieurs téléportations.
func _request_teleport(target_level: Node2D) -> void:
	if target_level == null or _is_teleporting:
		return
	_is_teleporting = true
	Utils.debug_log("Teleporting to level: ", target_level.level_order)
	# Fondu au noir (jeu en pause), puis téléportation ; le retour à l'image
	# est déclenché par EVENTS.change_level (voir Autoload/ScreenTransition.gd)
	await TRANSITION.fade_out()
	_teleport_player_to_level.call_deferred(target_level)

func _teleport_player_to_level(target_level: Node2D) -> void:
	_is_teleporting = false
	# Trouver le joueur dans ce level
	var player = null
	for child in get_children():
		if child.is_in_group("Player"):
			player = child
			break
	
	if player == null:
		push_warning("Aucun joueur trouvé dans le level actuel")
		TRANSITION.fade_in()  # Ne pas laisser l'écran noir / le jeu en pause
		return
	
	# Retirer le joueur de ce level
	remove_child(player)
	
	# Ajouter le joueur au level suivant
	target_level.add_child(player)
	set_active(false)
	target_level.set_active(true)
	
	# Positionner le joueur au centre du nouveau level
	player.position = target_level.get_center_position()
	player.set_camera_limits(target_level.get_camera_area())
	
	Utils.debug_log("Player teleported to level ", target_level.level_order)
	EVENTS.emit_signal("change_level", target_level)

func _ready() -> void:
	EVENTS.connect("actor_died", Callable(self, "_on_actor_died"))
	_cut_obstacles_from_navigation()
	# Compter les ennemis au démarrage
	await get_tree().process_frame
	_count_enemies()

func _count_enemies() -> void:
	var count = 0
	for child in get_children():
		if child is ENEMY_SCRIPT:
			count += 1
	Utils.debug_log("Level ", level_order, " has ", count, " enemies")
	
func _on_actor_died(actor: Actor) -> void:
	if not (actor is ENEMY_SCRIPT):
		return
	
	# Vérifier si cet acteur est dans CE level
	if not is_ancestor_of(actor):
		return
	
	Utils.debug_log("Enemy died in level ", level_order)
	check_room_finished()

# Ouvre la room (signal room_finished) s'il ne reste plus aucun ennemi vivant.
# Appelée à chaque mort d'ennemi, et par le DungeonGenerator après le spawn
# (au cas où une salle n'aurait aucun ennemi).
func check_room_finished() -> void:
	# Compter les ennemis encore vivants dans CE level uniquement.
	# Un ennemi qui vient de mourir est en STATE.DEAD mais reste dans l'arbre
	# le temps de son animation de mort : il ne doit pas être compté.
	var enemies_count = 0
	for child in get_children():
		if child is ENEMY_SCRIPT and is_instance_valid(child) and not child.is_queued_for_deletion() \
				and child.current_state != Actor.STATE.DEAD:
			enemies_count += 1

	Utils.debug_log("Enemies remaining in level ", level_order, ": ", enemies_count)

	# Si plus aucun ennemi vivant dans ce level, la room est terminée
	if enemies_count == 0 and not is_room_finished:
		is_room_finished = true
		Utils.debug_log("Room ", level_order, " finished! All enemies defeated.")
		room_finished.emit()  # Signal local du level
		EVENTS.emit_signal("room_finished")  # Signal global pour autres systèmes si besoin
