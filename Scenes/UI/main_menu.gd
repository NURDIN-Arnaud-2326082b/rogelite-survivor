extends Control

# Menu principal (scène de démarrage du jeu).
# L'interface est construite en code, avec le thème du jeu.

const THEME := preload("res://Themes/MainTheme.tres")

var _new_game_button : Button

func _ready() -> void:
	theme = THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	_new_game_button.grab_focus()  # Navigation clavier / manette

	# On arrive depuis le jeu (écran noir) : on termine la transition
	if TRANSITION.is_transitioning:
		TRANSITION.fade_in()

func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.07, 0.06, 0.09)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var title := Label.new()
	title.text = ProjectSettings.get_setting("application/config/name", "Rogelite-survivor")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	title.add_theme_color_override("font_shadow_color", Color.BLACK)
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	box.add_child(title)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 24)
	box.add_child(spacer)

	_new_game_button = _add_button(box, "Nouvelle partie", GAME.start_new_game)
	_add_button(box, "Quitter", func(): get_tree().quit())

func _add_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(160, 0)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button
