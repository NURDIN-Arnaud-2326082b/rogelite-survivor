extends Node

var nb_coins: int = 0

func _ready() -> void:
	EVENTS.connect("coin_collected", Callable(self, "_on_EVENTS_coin_collected"))

const MAIN_MENU_SCENE := "res://Scenes/UI/main_menu.tscn"
const GAME_SCENE := "res://Scenes/DungeonGenerator/dungeon_generator.tscn"

var _is_changing_scene := false

# Lance une nouvelle partie : fondu au noir, remise à zéro, nouveau donjon.
# Le DungeonGenerator termine la transition ("Salle 1") une fois le joueur placé.
func start_new_game() -> void:
	await _change_scene(GAME_SCENE)

# Retour au menu principal (le menu termine lui-même le fondu).
func go_to_main_menu() -> void:
	await _change_scene(MAIN_MENU_SCENE)

func _change_scene(scene_path: String) -> void:
	if _is_changing_scene:
		return
	_is_changing_scene = true
	await TRANSITION.fade_out()
	# Ce qui persiste entre les scènes (autoloads) est remis à zéro
	INVENTORY.clear()
	reset_coins()
	# La nouvelle scène a besoin que le jeu tourne (génération du donjon...)
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)
	_is_changing_scene = false

func get_coins() -> int:
	return nb_coins

func reset_coins() -> void:
	nb_coins = 0
	EVENTS.emit_signal("nb_coins_changed", nb_coins)

func set_nb_coins(count: int) -> void:
	if count != nb_coins:
		nb_coins = count
	EVENTS.emit_signal("nb_coins_changed", nb_coins)

func _on_EVENTS_coin_collected() -> void:
	print("Coin collected!")
	set_nb_coins(nb_coins + 1)
