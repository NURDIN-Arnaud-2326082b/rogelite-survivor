extends Resource
class_name EnvironmentData

# Un environnement (donjon, forêt, catacombes, château...) et les salles qui le composent.
# Pour en ajouter un : créer une ressource dans Resources/Environments puis l'ajouter à la
# liste ENVIRONMENTS de Autoload/Game.gd (les biomes s'enchaînent dans cet ordre).

@export var environment_name : String = ""
# Salles tirées au hasard pour construire le donjon. Seulement leur chemin : elles sont chargées
# quand la partie arrive dans ce biome.
@export_file("*.tscn") var level_scenes : Array[String] = []

@export_group("Boss")
# Dernière salle du biome et boss qui l'occupe. Sans boss, la dernière salle est une salle normale.
@export_file("*.tscn") var boss_level_scene := ""
@export_file("*.tscn") var boss_scene := ""

@export_group("Histoire")
# Répliques "NOM : texte" (voir Autoload/Story.gd). Chaque dialogue n'est joué qu'une fois,
# sauf ending_lines, joué à chaque fois que la partie se termine dans ce biome.
@export var intro_lines : Array[String] = []          # Première arrivée dans le biome
@export var boss_lines : Array[String] = []           # Avant le premier combat contre le boss
@export var boss_defeated_lines : Array[String] = []  # Derniers mots du boss
@export var ending_lines : Array[String] = []         # Le Baron retourne le Sablier : fin de la partie
@export var restart_lines : Array[String] = []        # Au début de la partie suivante
