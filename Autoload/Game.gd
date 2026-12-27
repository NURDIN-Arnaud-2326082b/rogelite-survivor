extends Node

# Autoload GAME : état de la partie en cours + progression entre les parties.
#
# Déroulement d'une partie : on traverse dans l'ordre tous les biomes débloqués (un donjon par
# biome, avec un boss dans la dernière salle), en commençant toujours par le premier.
#  - battre le boss du dernier biome débloqué débloque le suivant et termine la partie : il
#    faut repartir du début pour l'atteindre
#  - battre le dernier boss du jeu sauve la princesse, et la partie suivante est plus difficile
#  - mourir fait aussi repartir du premier biome
#
# Économie (voir aussi DungeonGenerator, chest.gd, jar.gd, Enemy.gd) :
#  - pendant une partie, les pièces ramassées vont dans nb_coins (affiché dans le HUD)
#  - à la fin de chaque biome et de la partie (mort ou victoire), elles sont versées dans
#    la banque (bank_coins), sauvegardée sur disque. La grosse récompense d'un biome est
#    le coffre qui apparaît quand la dernière salle est vidée (DungeonGenerator).
#  - la banque sert à acheter des améliorations permanentes dans le menu principal

const MAIN_MENU_SCENE := "res://Scenes/UI/main_menu.tscn"
const GAME_SCENE := "res://Scenes/DungeonGenerator/dungeon_generator.tscn"
const SAVE_PATH := "user://save.cfg"

# Biomes du jeu, dans l'ordre où on les traverse et où on les débloque
const ENVIRONMENTS := [
	"res://Resources/Environments/Dungeon.tres",
	"res://Resources/Environments/Forest.tres",
	"res://Resources/Environments/Crypt.tres",
	"res://Resources/Environments/Castle.tres",
]

const DEATH_COIN_RATIO := 1.0  # Part des pièces conservées à la mort (1.0 = toutes)

# Améliorations permanentes. costs[i] = prix pour passer du niveau i au niveau i+1.
const UPGRADES := {
	"max_hp": {
		"name": "Vitalité",
		"description": "+2 PV max",
		"costs": [15, 30, 50, 75, 100],
	},
	"damage": {
		"name": "Force",
		"description": "+1 dégât par coup",
		"costs": [40, 90, 150],
	},
	"speed": {
		"name": "Agilité",
		"description": "+8% de vitesse",
		"costs": [20, 40, 65, 95],
	},
	"fortune": {
		"name": "Fortune",
		"description": "+15% de chance qu'une pièce compte double",
		"costs": [30, 70, 120],
	},
}

var dungeon_level: int = 1      # Difficulté de départ : +1 quand la princesse est sauvée (sauvegardé)
var nb_coins: int = 0           # Pièces de la partie en cours
var bank_coins: int = 0         # Pièces conservées entre les parties
var upgrade_levels := {}        # id -> niveau acheté
var last_run_coins := 0         # Bilan de la dernière partie (écran de fin)
var current_environment := 0    # Biome où en est la partie (position dans ENVIRONMENTS)
var unlocked_environments := 1  # Nombre de biomes débloqués (sauvegardé)
var seen_dialogs := []          # Dialogues déjà vus, voir STORY.play_once (sauvegardé)
var _banked_coins := 0          # Pièces de la partie déjà versées dans la banque
var _is_changing_scene := false

signal bank_changed(new_bank: int)
signal upgrade_bought(upgrade_id: String, new_level: int)

func _ready() -> void:
	EVENTS.connect("coin_collected", Callable(self, "_on_EVENTS_coin_collected"))
	EVENTS.player_died.connect(_bank_run)
	load_game()

# --- Changement de scène ---------------------------------------------------------

# Lance une nouvelle partie : fondu au noir, remise à zéro, donjon dans le premier biome.
# Le DungeonGenerator termine la transition ("Salle 1") une fois le joueur placé.
func start_new_game() -> void:
	current_environment = 0
	await _change_scene(GAME_SCENE)

# Porte de la salle du boss franchie : biome suivant s'il est débloqué (le joueur garde ses
# pièces et ses objets, et retrouve toute sa vie), sinon fin de la partie.
func finish_environment() -> void:
	_bank_run()
	if has_next_environment():
		current_environment += 1
		await _change_scene(GAME_SCENE, true)
		return
	# La progression est sauvegardée avant l'histoire, au cas où le joueur quitte pendant
	var princess_saved := not unlock_next_environment()
	if princess_saved:
		dungeon_level += 1
	save_game()
	await STORY.play(get_environment(current_environment).ending_lines)
	await STORY.play_hourglass()
	EVENTS.emit_signal("player_won" if princess_saved else "environment_unlocked")

func has_next_environment() -> bool:
	return current_environment + 1 < unlocked_environments

# Renvoie false si tous les biomes étaient déjà débloqués
func unlock_next_environment() -> bool:
	if unlocked_environments >= ENVIRONMENTS.size():
		return false
	unlocked_environments += 1
	return true

# Dernier biome dont le boss a mis fin à une partie (null si aucun)
func get_last_beaten_environment() -> EnvironmentData:
	if unlocked_environments == ENVIRONMENTS.size() and dungeon_level > 1:
		return get_environment(ENVIRONMENTS.size() - 1)
	return get_environment(unlocked_environments - 2) if unlocked_environments > 1 else null

func get_environment(index: int) -> EnvironmentData:
	return load(ENVIRONMENTS[index])

# Retour au menu principal (le menu termine lui-même le fondu).
func go_to_main_menu() -> void:
	await _change_scene(MAIN_MENU_SCENE)

# keep_run : la partie continue dans la nouvelle scène (biome suivant)
func _change_scene(scene_path: String, keep_run := false) -> void:
	if _is_changing_scene:
		return
	_is_changing_scene = true
	await TRANSITION.fade_out()
	# Partie abandonnée en cours de route : on garde quand même ses pièces
	if scene_path == MAIN_MENU_SCENE:
		_bank_run()
	# Ce qui persiste entre les scènes (autoloads) est remis à zéro
	if not keep_run:
		INVENTORY.clear()
		reset_coins()
		_banked_coins = 0
		last_run_coins = 0
	# La nouvelle scène a besoin que le jeu tourne (génération du donjon...)
	get_tree().paused = false
	get_tree().change_scene_to_file(scene_path)
	_is_changing_scene = false

# --- Pièces de la partie ---------------------------------------------------------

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
	var amount := 1
	if randf() < get_fortune_chance():
		amount = 2
	set_nb_coins(nb_coins + amount)

# Verse dans la banque les pièces de la partie qui n'y sont pas encore
# (DEATH_COIN_RATIO ne s'applique qu'à la mort : une victoire garde toujours tout)
func _bank_run() -> void:
	var coins := nb_coins - _banked_coins
	if coins <= 0:
		return
	_banked_coins = nb_coins
	var died := get_tree().get_nodes_in_group("Player").any(
			func(node): return node is Actor and node.current_state == Actor.STATE.DEAD)
	coins = int(coins * (DEATH_COIN_RATIO if died else 1.0))
	last_run_coins += coins
	add_bank_coins(coins)
	Utils.debug_log("Run banked: ", coins, " -> bank ", bank_coins)

func get_run_summary() -> String:
	return "Pièces gagnées : %d\nTotal en banque : %d" % [last_run_coins, bank_coins]

func get_death_summary() -> String:
	return STORY.DEATH_LINES.pick_random() + "\n\n" + get_run_summary()

func get_unlock_summary() -> String:
	var environment := get_environment(unlocked_environments - 1)
	return "Nouveau biome débloqué : %s\n" % environment.environment_name + get_run_summary()

func get_victory_summary() -> String:
	return get_run_summary() + "\nProchaine partie : difficulté %d" % dungeon_level

# --- Difficulté progressive ------------------------------------------------------
# t = difficulté (celle de départ + 1 par biome traversé), d = profondeur de la salle
# (distance à l'entrée). Les améliorations du joueur (jusqu'à 20 PV, 4 dégâts, +32% vitesse)
# sont compensées par la difficulté ; les récompenses augmentent aussi pour garder la
# boutique utile.

const MAX_SCALING_LEVEL := 10  # Au-delà, la difficulté n'augmente plus

func _tier() -> int:
	return clampi(dungeon_level + current_environment, 1, MAX_SCALING_LEVEL) - 1  # 0 au début

# Taille du donjon : chemin entrée -> sortie plus long, grille et walkers plus grands
# (le walker doit être nettement plus long que le chemin voulu : l'entrée est
#  tirée au hasard sur le tracé, la sortie est la case la plus éloignée)
func get_min_path_length() -> int:
	return 6 + int(_tier() * 2 / 3.0)   # 6 -> 12 salles à traverser

func get_grid_size() -> int:
	return 10 + _tier()                 # 10x10 -> 19x19

func get_walker_steps() -> int:
	return 9 + 2 * _tier()              # 9 -> 27 pas

# Ennemis
func get_enemy_max_health(base_hp: int, depth: int) -> int:
	return int(base_hp * (1.0 + 0.25 * _tier())) + int(depth / 5.0)

func get_enemy_damage(base_damage: int, _depth: int) -> int:
	return base_damage + int(_tier() / 3.0)  # +1 aux niveaux 4, 7, 10

func get_enemy_speed_multiplier(depth: int) -> float:
	return minf(1.0 + 0.05 * _tier() + 0.02 * depth, 1.6)

func get_enemy_count_bonus() -> int:
	return int(_tier() / 2.0)

# Nombre de types d'ennemis disponibles (enemy_scenes du DungeonGenerator, du plus
# simple au plus dangereux) : un nouveau type par salle de profondeur
func get_enemy_type_count(depth: int) -> int:
	return 2 + depth + _tier()          # squelette + gobelin dans la première salle

# Récompenses
func get_reward_multiplier() -> float:
	return 1.0 + 0.25 * _tier()

# --- Banque et améliorations -----------------------------------------------------

func add_bank_coins(amount: int) -> void:
	bank_coins += amount
	bank_changed.emit(bank_coins)
	save_game()

func get_upgrade_level(upgrade_id: String) -> int:
	return upgrade_levels.get(upgrade_id, 0)

func get_upgrade_max_level(upgrade_id: String) -> int:
	return UPGRADES[upgrade_id].costs.size()

# Prix du prochain niveau, -1 si l'amélioration est au maximum
func get_upgrade_cost(upgrade_id: String) -> int:
	var level := get_upgrade_level(upgrade_id)
	var costs : Array = UPGRADES[upgrade_id].costs
	return costs[level] if level < costs.size() else -1

func can_buy_upgrade(upgrade_id: String) -> bool:
	var cost := get_upgrade_cost(upgrade_id)
	return cost != -1 and bank_coins >= cost

func buy_upgrade(upgrade_id: String) -> bool:
	if not can_buy_upgrade(upgrade_id):
		return false
	bank_coins -= get_upgrade_cost(upgrade_id)
	upgrade_levels[upgrade_id] = get_upgrade_level(upgrade_id) + 1
	save_game()
	bank_changed.emit(bank_coins)
	upgrade_bought.emit(upgrade_id, upgrade_levels[upgrade_id])
	return true

# Effets des améliorations (lus par Character au début de chaque partie)
func get_bonus_max_hp() -> int:
	return get_upgrade_level("max_hp") * 2

func get_bonus_damage() -> int:
	return get_upgrade_level("damage")

func get_speed_multiplier() -> float:
	return 1.0 + 0.08 * get_upgrade_level("speed")

func get_fortune_chance() -> float:
	return 0.15 * get_upgrade_level("fortune")

# --- Sauvegarde ------------------------------------------------------------------

func save_game() -> void:
	var config := ConfigFile.new()
	config.set_value("progression", "bank_coins", bank_coins)
	config.set_value("progression", "upgrades", upgrade_levels)
	config.set_value("progression", "dungeon_level", dungeon_level)
	config.set_value("progression", "unlocked_environments", unlocked_environments)
	config.set_value("progression", "seen_dialogs", seen_dialogs)
	var err := config.save(SAVE_PATH)
	if err != OK:
		push_error("Impossible de sauvegarder la progression (%s)" % error_string(err))

func load_game() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return  # Première partie : pas encore de sauvegarde
	bank_coins = config.get_value("progression", "bank_coins", 0)
	upgrade_levels = config.get_value("progression", "upgrades", {})
	dungeon_level = config.get_value("progression", "dungeon_level", 1)
	unlocked_environments = config.get_value("progression", "unlocked_environments", 1)
	seen_dialogs = config.get_value("progression", "seen_dialogs", [])

# Remet toute la progression à zéro (utile pour tester l'équilibrage)
func reset_progression() -> void:
	bank_coins = 0
	upgrade_levels = {}
	dungeon_level = 1
	unlocked_environments = 1
	seen_dialogs = []
	save_game()
	bank_changed.emit(bank_coins)
