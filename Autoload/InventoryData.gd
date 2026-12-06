extends Node

# Inventaire du joueur, unique et persistant (autoload INVENTORY).
# Il survit aux changements de level et aux régénérations du donjon :
# appeler INVENTORY.clear() pour le vider (nouvelle partie...).
# Les UIs (InventoryDataManager dans chaque level) ne font qu'afficher son contenu.

var item_list: Array = []  # Array[ItemAmount]

signal item_added(item_amount: ItemAmount)
signal item_removed(item_amount: ItemAmount)

func _ready() -> void:
	EVENTS.connect("object_collected", Callable(self, "_on_EVENTS_object_collected"))
	EVENTS.connect("item_used", Callable(self, "_on_EVENTS_item_used"))

func get_items() -> Array:
	return item_list

func get_amount(item_data: ItemData) -> int:
	var idx := _find_item_idx(item_data)
	return item_list[idx].amount if idx != -1 else 0

func add_item(item_data: ItemData, amount: int = 1) -> void:
	var item_idx := _find_item_idx(item_data)
	var item_amount : ItemAmount
	if item_idx == -1:
		item_amount = ItemAmount.new(amount, item_data)
		item_list.append(item_amount)
	else:
		item_amount = item_list[item_idx]
		item_amount.amount += amount
	item_added.emit(item_amount)

func remove_item(item_data: ItemData, amount: int = 1) -> void:
	var item_idx := _find_item_idx(item_data)
	if item_idx == -1:
		return
	var item_amount : ItemAmount = item_list[item_idx]
	item_amount.amount -= amount
	if item_amount.amount <= 0:
		item_list.remove_at(item_idx)
	item_removed.emit(item_amount)

func clear() -> void:
	for item_amount in item_list.duplicate():
		item_amount.amount = 0
		item_list.erase(item_amount)
		item_removed.emit(item_amount)

func _find_item_idx(item_data: ItemData) -> int:
	for i in range(item_list.size()):
		if item_list[i].item_data == item_data:
			return i
	return -1

func print_inventory() -> void:
	for item_amount in item_list:
		print("Item: %s, Amount: %d" % [item_amount.item_data.item_name, item_amount.amount])

func _on_EVENTS_object_collected(item_data: ItemData) -> void:
	add_item(item_data)

func _on_EVENTS_item_used(item_data: ItemData) -> void:
	remove_item(item_data)
