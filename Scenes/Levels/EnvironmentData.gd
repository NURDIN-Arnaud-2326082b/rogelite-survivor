extends Resource
class_name EnvironmentData

# Un environnement (donjon, forêt, catacombes, château...) et les salles qui le composent.
# Pour en ajouter un : créer une ressource dans Resources/Environments puis l'ajouter à la
# liste "Environments" du DungeonGenerator.

@export var environment_name : String = ""
@export var level_scenes : Array[PackedScene] = []  # Salles tirées au hasard pour construire le donjon
