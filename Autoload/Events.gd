extends Node

# Bus de signaux global : les signaux sont émis depuis d'autres scripts
# (EVENTS.emit_signal(...)), on désactive donc l'avertissement "unused_signal".
@warning_ignore_start("unused_signal")
signal coin_collected()
signal nb_coins_changed(new_count: int)
signal character_hp_changed(new_hp: int)
signal room_finished()
signal actor_died(actor: Node)
signal spawn_item(item_data: Resource, position: Vector2)
signal spawn_special_item(item_scene: PackedScene, position: Vector2)
signal object_collected(item_data: ItemData)
signal item_used(item_data: ItemData)  # Un item de l'inventaire a été consommé
signal character_mp_changed(new_mp: int)
signal character_max_hp_changed(new_max_hp: int)
signal change_level(new_level: Node2D)
signal boss_fight_started(boss: Boss)
signal boss_hp_changed(new_hp: int)
signal boss_defeated(boss: Boss)
signal player_died()  # Le joueur est mort (animation de mort terminée)
signal environment_unlocked()  # Fin de la partie : le boss du dernier biome débloqué est vaincu
signal player_won()  # Fin de la partie : le dernier boss du jeu est vaincu, la princesse est sauvée
