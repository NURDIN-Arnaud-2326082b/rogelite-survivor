extends Control

# Menu principal (scène de démarrage du jeu) avec la boutique d'améliorations.
# L'interface est construite en code, avec le thème du jeu.

const THEME := preload("res://Themes/MainTheme.tres")
const GOLD := Color(0.95, 0.85, 0.35)

var _main_page : Control
var _shop_page : Control
var _characters : Control  # Kevin et la princesse, autour du titre
var _new_game_button : Button
var _shop_button : Button
var _bank_labels : Array[Label] = []
var _upgrade_rows := {}  # upgrade_id -> { "level": Label, "button": Button }

func _ready() -> void:
	theme = THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var background := ColorRect.new()
	background.color = Color(0.07, 0.06, 0.09)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	_characters = Control.new()
	_characters.set_anchors_preset(Control.PRESET_CENTER)
	add_child(_characters)
	_main_page = _build_main_page()
	_shop_page = _build_shop_page()
	_show_page(_main_page)

	GAME.bank_changed.connect(func(_bank): _refresh())
	_refresh()

	# On arrive depuis le jeu (écran noir) : on termine la transition
	if TRANSITION.is_transitioning:
		TRANSITION.fade_in()

# --- Pages ------------------------------------------------------------------------

func _build_main_page() -> Control:
	var box := _new_page()

	_add_character(preload("res://Scenes/Actors/Character/character_sprites.tres"), "moveDown", Vector2(-215, -104))
	_add_character(preload("res://Scenes/objects/Cage/princess_sprite_frames.tres"), "help", Vector2(215, -104))
	box.add_child(_make_title("KEVIN", 56))
	box.add_child(_make_title("MUST SAVE THE PRINCESS", 26))

	box.add_child(_make_bank_label())
	box.add_child(_make_label("Biomes débloqués : %d/%d   Difficulté %d" % [GAME.unlocked_environments,
			GAME.ENVIRONMENTS.size(), GAME.dungeon_level], 14, Color(0.93, 0.86, 0.75)))
	box.add_child(_spacer(16))

	_new_game_button = _make_button("Nouvelle partie", GAME.start_new_game)
	box.add_child(_new_game_button)
	_shop_button = _make_button("Améliorations", func(): _show_page(_shop_page))
	box.add_child(_shop_button)
	box.add_child(_make_button("Quitter", func(): get_tree().quit()))
	return box.get_parent()

func _build_shop_page() -> Control:
	var box := _new_page()
	box.add_child(_make_label("AMÉLIORATIONS", 28, GOLD))
	box.add_child(_make_bank_label())
	box.add_child(_spacer(8))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)

	for upgrade_id in GAME.UPGRADES:
		var data : Dictionary = GAME.UPGRADES[upgrade_id]

		var info := VBoxContainer.new()
		info.add_theme_constant_override("separation", 0)
		info.add_child(_make_label(data.name, 16, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
		info.add_child(_make_label(data.description, 10, Color(0.7, 0.7, 0.7), HORIZONTAL_ALIGNMENT_LEFT))
		grid.add_child(info)

		var level_label := _make_label("", 14, Color.WHITE)
		level_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(level_label)

		var button := _make_button("", func(): _on_buy_pressed(upgrade_id))
		button.custom_minimum_size = Vector2(110, 0)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(button)

		_upgrade_rows[upgrade_id] = {"level": level_label, "button": button}

	box.add_child(_spacer(8))
	box.add_child(_make_button("Retour", func(): _show_page(_main_page, _shop_button)))
	return box.get_parent()

# focus : bouton à sélectionner (navigation clavier / manette), sinon le premier de la page
func _show_page(page: Control, focus: Button = null) -> void:
	_main_page.visible = page == _main_page
	_shop_page.visible = page == _shop_page
	_characters.visible = page == _main_page
	if focus == null:
		if page == _main_page:
			focus = _new_game_button
		else:
			focus = _upgrade_rows[GAME.UPGRADES.keys()[0]].button
	focus.grab_focus()

# --- Boutique ---------------------------------------------------------------------

func _on_buy_pressed(upgrade_id: String) -> void:
	if GAME.buy_upgrade(upgrade_id):
		_refresh()

func _refresh() -> void:
	for label in _bank_labels:
		label.text = "Pièces : %d" % GAME.bank_coins
	for upgrade_id in _upgrade_rows:
		var row : Dictionary = _upgrade_rows[upgrade_id]
		var level := GAME.get_upgrade_level(upgrade_id)
		var max_level := GAME.get_upgrade_max_level(upgrade_id)
		var cost := GAME.get_upgrade_cost(upgrade_id)
		row.level.text = "Niv. %d/%d" % [level, max_level]
		if cost == -1:
			row.button.text = "MAX"
			row.button.disabled = true
		else:
			row.button.text = "Acheter (%d)" % cost
			row.button.disabled = not GAME.can_buy_upgrade(upgrade_id)

# --- Helpers ----------------------------------------------------------------------

func _new_page() -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	return box

func _make_bank_label() -> Label:
	var label := _make_label("", 16, GOLD)
	_bank_labels.append(label)
	return label

func _make_label(text: String, font_size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

# Personnage animé à côté du titre (offset depuis le centre de l'écran)
func _add_character(sprite_frames: SpriteFrames, animation: String, offset: Vector2) -> void:
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = sprite_frames
	sprite.position = offset
	sprite.scale = Vector2(2, 2)
	_characters.add_child(sprite)
	sprite.play(animation)

func _make_title(text: String, font_size: int) -> Label:
	var title := _make_label(text, font_size, GOLD)
	title.add_theme_color_override("font_shadow_color", Color.BLACK)
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	return title

func _make_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(160, 0)
	button.pressed.connect(callback)
	return button

func _spacer(height: int) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer
