extends CanvasLayer
class_name DeathScreen

# Écran de mort : s'affiche sur EVENTS.player_died, met le jeu en pause et propose
# de recommencer (nouveau donjon, inventaire et pièces remis à zéro) ou de quitter.
# Construit en code : il suffit de faire add_child(DeathScreen.new()).

const THEME := preload("res://Themes/MainTheme.tres")

var _root : Control
var _restart_button : Button
var _is_restarting := false

func _ready() -> void:
	layer = 90  # Au-dessus des UIs des levels, sous la transition d'écran
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.hide()
	EVENTS.player_died.connect(_on_EVENTS_player_died)

func _build() -> void:
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var background := ColorRect.new()
	background.color = Color(0.1, 0, 0, 0.75)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)

	var title := Label.new()
	title.text = "VOUS ÊTES MORT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0.85, 0.15, 0.15))
	box.add_child(title)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	box.add_child(spacer)

	_restart_button = _add_button(box, "Recommencer", _on_restart_pressed)
	_add_button(box, "Quitter", _on_quit_pressed)

func _add_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(140, 0)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _on_EVENTS_player_died() -> void:
	get_tree().paused = true
	_root.modulate.a = 0.0
	_root.show()
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_root, "modulate:a", 1.0, 0.6)
	_restart_button.grab_focus()  # Navigation clavier / manette

func _on_restart_pressed() -> void:
	if _is_restarting:
		return
	_is_restarting = true
	# Fondu au noir. L'écran reste noir pendant le rechargement (TRANSITION est un
	# autoload, il survit au changement de scène) ; le DungeonGenerator émet ensuite
	# change_level pour la salle d'entrée, ce qui affiche "Salle 1" et termine le fondu.
	await TRANSITION.fade_out()
	# Nouvelle partie : on vide ce qui persiste entre les scènes (autoloads)
	INVENTORY.clear()
	GAME.reset_coins()
	# La génération du donjon (attente des frames physiques...) a besoin que le jeu tourne
	get_tree().paused = false
	get_tree().reload_current_scene()

func _on_quit_pressed() -> void:
	get_tree().quit()
