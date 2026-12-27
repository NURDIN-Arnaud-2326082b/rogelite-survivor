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
