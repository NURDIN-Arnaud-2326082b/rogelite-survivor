extends CanvasLayer

# Transition entre les levels (autoload TRANSITION).
#   1. level.gd appelle `await TRANSITION.fade_out()` avant de téléporter le joueur
#   2. le joueur est téléporté, level.gd émet EVENTS.change_level
#   3. on reçoit change_level : on affiche le nom de la salle et on refait apparaître l'image
# Le jeu est en pause pendant toute la transition (le joueur ne bouge pas, les ennemis non plus).

@export var fade_out_duration := 0.3
@export var fade_in_duration := 0.4
@export var title_duration := 0.8  # Temps d'affichage du nom de la salle

const THEME := preload("res://Themes/MainTheme.tres")  # Même police que le reste du jeu

var _rect : ColorRect
var _label : Label
var _tween : Tween
var is_transitioning := false

signal finished  # L'image est entièrement revenue

func _ready() -> void:
	layer = 100  # Au-dessus de toutes les UIs des levels
	process_mode = Node.PROCESS_MODE_ALWAYS

	_rect = ColorRect.new()
	_rect.color = Color.BLACK
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.modulate.a = 0.0
	_rect.theme = THEME  # Hérité par le Label
	add_child(_rect)

	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 32)
	_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	_label.add_theme_constant_override("shadow_offset_x", 2)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.modulate.a = 0.0
	_rect.add_child(_label)

	EVENTS.change_level.connect(_on_EVENTS_change_level)

# Assombrit l'écran et met le jeu en pause. À attendre avec `await`.
func fade_out() -> void:
	is_transitioning = true
	get_tree().paused = true
	_label.text = ""
	_label.modulate.a = 0.0
	_tween = _new_tween()
	_tween.tween_property(_rect, "modulate:a", 1.0, fade_out_duration)
	await _tween.finished

# Refait apparaître l'image et relance le jeu.
func fade_in() -> void:
	_tween = _new_tween()
	if _label.text != "":
		_tween.tween_property(_label, "modulate:a", 1.0, 0.2)
		_tween.tween_interval(title_duration)
		_tween.tween_property(_label, "modulate:a", 0.0, 0.2)
	_tween.tween_property(_rect, "modulate:a", 0.0, fade_in_duration)
	# Le jeu reprend dès que l'image commence à réapparaître
	_tween.parallel().tween_callback(func(): get_tree().paused = false)
	await _tween.finished
	is_transitioning = false
	finished.emit()

func _on_EVENTS_change_level(new_level: Node2D) -> void:
	_label.text = _get_level_title(new_level)
	fade_in()

func _get_level_title(level: Node2D) -> String:
	if not "level_order" in level:
		return ""
	if level.has_method("is_exit_level") and level.is_exit_level():
		return "Salle du boss" if GAME.get_environment(GAME.current_environment).boss_scene != "" else "Sortie"
	if "distance_from_entry" in level and level.distance_from_entry == 0:
		# Première salle : on annonce le biome
		return "%s\nSalle 1" % GAME.get_environment(GAME.current_environment).environment_name
	if "distance_from_entry" in level:
		return "Salle %d" % (level.distance_from_entry + 1)
	return "Salle %d" % (level.level_order + 1)

func _new_tween() -> Tween:
	if _tween and _tween.is_valid():
		_tween.kill()
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.set_trans(Tween.TRANS_SINE)
	return tween
