extends Node
class_name InventoryDataManager

# Relais entre l'inventaire global (autoload INVENTORY) et l'affichage de cette UI.
# Les données ne sont plus stockées ici : elles persistent d'un level à l'autre.

signal item_added(item_amount)
signal item_removed(item_amount)

var item_list: Array:
	get:
		return INVENTORY.get_items()

func _ready() -> void:
	INVENTORY.item_added.connect(func(item_amount): item_added.emit(item_amount))
	INVENTORY.item_removed.connect(func(item_amount): item_removed.emit(item_amount))
	# Afficher ce qui est déjà dans l'inventaire (UI créée après des ramassages)
	_refresh.call_deferred()

func _refresh() -> void:
	for item_amount in INVENTORY.get_items():
		item_added.emit(item_amount)

func _input(event: InputEvent) -> void:
	# Une UI par level : seule celle du level actif (visible) affiche le debug
	var ui_root = get_parent().get_parent()
	if ui_root is CanvasItem and not ui_root.visible:
		return
	if event.is_action_pressed("ui_inventory"):
		INVENTORY.print_inventory()
