extends CanvasLayer
class_name EndScreen

# Écran de fin de partie (mort, victoire...) : s'affiche quand `trigger` est émis,
# met le jeu en pause et propose des boutons. Les changements de scène (avec
# transition) sont gérés par l'autoload GAME.
# Construit en code, exemple :
#   add_child(EndScreen.new("VICTOIRE !", Color.GOLD, Color(0, 0, 0, 0.75), EVENTS.player_won))

const THEME := preload("res://Themes/MainTheme.tres")

var title_text : String
var title_color : Color
var background_color : Color
var trigger : Signal
var show_quit_button : bool
var subtitle_provider : Callable  # Optionnel : renvoie un texte affiché sous le titre

var _root : Control
var _subtitle : Label
var _first_button : Button

func _init(_title: String = "", _title_color: Color = Color.WHITE,
		_background: Color = Color(0, 0, 0, 0.75), _trigger: Signal = Signal(),
		_show_quit: bool = true, _subtitle_provider: Callable = Callable()) -> void:
	title_text = _title
	title_color = _title_color
	background_color = _background
	trigger = _trigger
	show_quit_button = _show_quit
	subtitle_provider = _subtitle_provider

func _ready() -> void:
	layer = 90  # Au-dessus des UIs des levels, sous la transition d'écran
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.hide()
	if not trigger.is_null():
		trigger.connect(open)

func _build() -> void:
	_root = Control.new()
	_root.theme = THEME
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var background := ColorRect.new()
	background.color = background_color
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
	title.text = title_text
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", title_color)
	title.add_theme_color_override("font_shadow_color", Color.BLACK)
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	box.add_child(title)

	_subtitle = Label.new()
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.visible = false
	box.add_child(_subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	box.add_child(spacer)

	_first_button = _add_button(box, "Recommencer", GAME.start_new_game)
	_add_button(box, "Menu principal", GAME.go_to_main_menu)
	if show_quit_button:
		_add_button(box, "Quitter", func(): get_tree().quit())

func _add_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(140, 0)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func open() -> void:
	if _root.visible:
		return
	if subtitle_provider.is_valid():
		_subtitle.text = subtitle_provider.call()
		_subtitle.visible = _subtitle.text != ""
	get_tree().paused = true
	_root.modulate.a = 0.0
	_root.show()
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_root, "modulate:a", 1.0, 0.6)
	_first_button.grab_focus()  # Navigation clavier / manette
