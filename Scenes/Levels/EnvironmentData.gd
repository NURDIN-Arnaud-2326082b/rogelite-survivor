extends Resource
class_name EnvironmentData

# Un environnement (donjon, forêt, catacombes, château...) et les salles qui le composent.
# Pour en ajouter un : créer une ressource dans Resources/Environments puis l'ajouter à la
# liste ENVIRONMENTS de Autoload/Game.gd (dans l'ordre de déblocage).

@export var environment_name : String = ""
@export var preview : Texture2D = null  # Vignette affichée dans le choix du biome
# Salles tirées au hasard pour construire le donjon. Seulement leur chemin : elles sont chargées
# au début de la partie, le menu n'a besoin que du nom et de la vignette.
@export_file("*.tscn") var level_scenes : Array[String] = []
