extends Node

# Autoload GAME : état de la partie en cours + progression entre les parties.
#
# Économie (voir aussi DungeonGenerator, chest.gd, jar.gd, Enemy.gd) :
#  - pendant une partie, les pièces ramassées vont dans nb_coins (affiché dans le HUD)
#  - à la fin de la partie (mort ou victoire), elles sont versées dans la banque
#    (bank_coins), sauvegardée sur disque. La grosse récompense d'une victoire est
#    le coffre qui apparaît quand la dernière salle est vidée (DungeonGenerator).
#  - la banque sert à acheter des améliorations permanentes dans le menu principal

const MAIN_MENU_SCENE := "res://Scenes/UI/main_menu.tscn"
const GAME_SCENE := "res://Scenes/DungeonGenerator/dungeon_generator.tscn"
const SAVE_PATH := "user://save.cfg"

# Biomes du jeu, dans l'ordre de déblocage : réussir un donjon dans un biome débloque le suivant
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

var dungeon_level: int = 1      # Niveau du donjon : +1 à chaque victoire (sauvegardé)
var nb_coins: int = 0           # Pièces de la partie en cours
var bank_coins: int = 0         # Pièces conservées entre les parties
var upgrade_levels := {}        # id -> niveau acheté
var last_run_coins := 0         # Bilan de la dernière partie (écran de fin)
var current_environment := 0    # Biome de la partie, choisi dans le menu (position dans ENVIRONMENTS)
var unlocked_environments := 1  # Nombre de biomes débloqués (sauvegardé)
var last_unlocked := ""         # Biome débloqué par la dernière victoire (écran de fin), "" si aucun
var _run_banked := false
var _is_changing_scene := false

signal bank_changed(new_bank: int)
signal upgrade_bought(upgrade_id: String, new_level: int)

func _ready() -> void:
	EVENTS.connect("coin_collected", Callable(self, "_on_EVENTS_coin_collected"))
	EVENTS.player_died.connect(_bank_run)
	EVENTS.player_won.connect(_bank_run)
	EVENTS.player_won.connect(_on_victory)
	load_game()

# --- Changement de scène ---------------------------------------------------------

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
	# Partie abandonnée en cours de route : on garde quand même ses pièces
	if scene_path == MAIN_MENU_SCENE and nb_coins > 0 and not _run_banked:
		_bank_run()
	# Ce qui persiste entre les scènes (autoloads) est remis à zéro
	INVENTORY.clear()
	reset_coins()
	_run_banked = false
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

# Verse les pièces de la partie dans la banque (une seule fois par partie)
# (DEATH_COIN_RATIO ne s'applique qu'à la mort : une victoire garde toujours tout)
func _bank_run() -> void:
	if _run_banked:
		return
	_run_banked = true
	var died := get_tree().get_nodes_in_group("Player").any(
			func(node): return node is Actor and node.current_state == Actor.STATE.DEAD)
	last_run_coins = int(nb_coins * (DEATH_COIN_RATIO if died else 1.0))
	add_bank_coins(last_run_coins)
	Utils.debug_log("Run banked: ", last_run_coins, " -> bank ", bank_coins)

func get_run_summary() -> String:
	return "Pièces gagnées : %d\nTotal en banque : %d" % [last_run_coins, bank_coins]

func get_victory_summary() -> String:
	var summary := get_run_summary() + "\nProchain donjon : niveau %d" % dungeon_level
	if last_unlocked != "":
		summary += "\n\nNouveau biome débloqué : %s !" % last_unlocked
	return summary

func _on_victory() -> void:
	dungeon_level += 1
	_unlock_next_environment()
	save_game()

# --- Biomes ----------------------------------------------------------------------

func get_environment(index: int) -> EnvironmentData:
	return load(ENVIRONMENTS[index])

func is_environment_unlocked(index: int) -> bool:
	return index < unlocked_environments

# Un biome est terminé quand il a permis de débloquer le suivant
func is_environment_completed(index: int) -> bool:
	return index + 1 < unlocked_environments

# Un donjon vient d'être réussi dans le biome en cours : on débloque le suivant.
# Pour le dernier biome le compteur avance aussi : il est marqué comme terminé, et un
# biome ajouté plus tard à la fin de la liste sera déjà débloqué.
func _unlock_next_environment() -> void:
	last_unlocked = ""
	if is_environment_completed(current_environment):
		return
	unlocked_environments = current_environment + 2
	if current_environment + 1 < ENVIRONMENTS.size():
		last_unlocked = get_environment(current_environment + 1).environment_name

# --- Difficulté progressive ------------------------------------------------------
# t = niveau du donjon (1, 2, 3...), d = profondeur de la salle (distance à l'entrée).
# Les améliorations du joueur (jusqu'à 20 PV, 4 dégâts, +32% vitesse) sont compensées
# par le niveau du donjon ; les récompenses augmentent aussi pour garder la boutique utile.

const MAX_SCALING_LEVEL := 10  # Au-delà, la difficulté n'augmente plus

func _tier() -> int:
	return clampi(dungeon_level, 1, MAX_SCALING_LEVEL) - 1  # 0 au premier niveau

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

# Remet toute la progression à zéro (utile pour tester l'équilibrage)
func reset_progression() -> void:
	bank_coins = 0
	upgrade_levels = {}
	dungeon_level = 1
	unlocked_environments = 1
	current_environment = 0
	save_game()
	bank_changed.emit(bank_coins)
