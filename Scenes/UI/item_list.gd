extends ItemList
class_name inventory_item_list

func update_item_diplay(item_amount: ItemAmount) -> void:
	var item_id = _find_item_in_list(item_amount.item_data)
	var item_text = "%s x%d" % [item_amount.item_data.item_name, item_amount.amount]
	
	if item_amount.amount <= 0:
		if item_id != -1:
			remove_item(item_id)
			if get_item_count() > 0:
				select(mini(item_id, get_item_count() - 1))
	elif item_id == -1:
		item_id = add_item(item_text, item_amount.item_data.icon_texture)
		set_item_metadata(item_id, item_amount.item_data)
	else:
		set_item_text(item_id, item_text)

func _find_item_in_list(item_data: ItemData) -> int:
	for i in range(get_item_count()):
		if get_item_metadata(i) == item_data:
			return i
	return -1

func get_selected_item_data() -> ItemData:
	var selected = get_selected_items()
	if selected.is_empty():
		return null
	return get_item_metadata(selected[0])

func _on_inventory_data_manager_item_added(item_amount : ItemAmount) -> void:
	update_item_diplay(item_amount)

func _on_inventory_data_manager_item_removed(item_amount : ItemAmount) -> void:
	update_item_diplay(item_amount)
