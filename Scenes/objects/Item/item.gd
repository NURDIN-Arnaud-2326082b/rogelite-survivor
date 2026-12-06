extends Node2D
class_name Item

@export var item_data : ItemData = null:
	set(value):
		item_data = value
		if is_node_ready():
			_update_sprite()

func _ready():
	_update_sprite()

func _update_sprite():
	var sprite = get_node_or_null("Sprite2D")
	if sprite != null and item_data != null and item_data.world_texture != null:
		sprite.texture = item_data.world_texture

# Appelé par CollectableBehavior quand le joueur ramasse l'objet.
# L'ajout à l'inventaire est fait juste après par CollectableBehavior
# via EVENTS.object_collected (écouté par InventoryDataManager).
func _on_collected():
	hide()
	queue_free()
