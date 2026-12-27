extends CanvasLayer
class_name BossBar

# Nom et barre de vie du boss, en bas de l'écran pendant le combat.
# Construite en code, ajoutée par le DungeonGenerator.

const THEME := preload("res://Themes/MainTheme.tres")
const BAR_SIZE := Vector2(320, 12)

var _root : VBoxContainer
var _name_label : Label
var _bar : ProgressBar
var _tween : Tween

func _ready() -> void:
	_build()
	_root.hide()
	EVENTS.boss_fight_started.connect(_on_EVENTS_boss_fight_started)
	EVENTS.boss_hp_changed.connect(_on_EVENTS_boss_hp_changed)
	EVENTS.boss_defeated.connect(func(_boss): _root.hide())

func _build() -> void:
	_root = VBoxContainer.new()
	_root.theme = THEME
	_root.add_theme_constant_override("separation", 2)
	_root.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 12)
	_root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_root)

	# Mêmes couleurs que le compteur de pièces et la barre de vie du joueur (ui.tscn)
	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_color_override("font_color", Color(1, 0.87, 0.55))
	_name_label.add_theme_color_override("font_outline_color", Color(0.29, 0.09, 0.13))
	_name_label.add_theme_constant_override("outline_size", 4)
	_root.add_child(_name_label)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = BAR_SIZE
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", _make_style(Color(0.16, 0.1, 0.15, 0.9), Color(0.89, 0.62, 0.25)))
	_bar.add_theme_stylebox_override("fill", _make_style(Color(0.86, 0.16, 0.16), Color(0.89, 0.62, 0.25)))
	_root.add_child(_bar)

func _make_style(color: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(2)
	style.anti_aliasing = false
	return style

func _on_EVENTS_boss_fight_started(boss: Boss) -> void:
	_name_label.text = boss.boss_name
	_bar.max_value = boss.max_health
	_bar.step = 0.01
	_bar.value = boss.get_hp()
	_root.show()

func _on_EVENTS_boss_hp_changed(new_hp: int) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_bar, "value", new_hp, 0.2)
