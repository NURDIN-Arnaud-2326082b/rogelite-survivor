extends TextureRect

@onready var coin_counter: Label = $CoinCounter
@onready var hp_bar: ProgressBar = $HP_Bar
@onready var mp_bar: ProgressBar = $MP_Bar

func _ready() -> void:
	EVENTS.connect("nb_coins_changed", Callable(self, "_on_EVENTS_nb_coins_changed"))
	EVENTS.connect("character_hp_changed", Callable(self, "_on_EVENTS_character_hp_changed"))
	EVENTS.connect("character_mp_changed", Callable(self, "_on_EVENTS_character_mp_changed"))
	EVENTS.connect("character_max_hp_changed", Callable(self, "_on_EVENTS_character_max_hp_changed"))
	# Pièces déjà ramassées dans les biomes précédents
	_on_EVENTS_nb_coins_changed(GAME.get_coins())

func _on_EVENTS_nb_coins_changed(new_count: int) -> void:
	coin_counter.text = str(new_count)

func _on_EVENTS_character_hp_changed(new_hp: int) -> void:
	hp_bar.value = new_hp

func _on_EVENTS_character_max_hp_changed(new_max_hp: int) -> void:
	hp_bar.max_value = new_max_hp

func _on_EVENTS_character_mp_changed(new_mp: int) -> void:
	mp_bar.value = new_mp
