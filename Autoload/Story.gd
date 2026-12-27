extends CanvasLayer

# Histoire du jeu (autoload STORY) : boîte de dialogue et scène du Sablier.
#
# Le Baron Von Méchant a enlevé la princesse Rosalinde. Dès que Kevin bat le gardien du dernier
# biome débloqué (ou qu'il meurt), le Baron retourne le Sablier du Grand Retour et la journée
# recommence : c'est pour ça que chaque partie repart du donjon. Mais le Sablier est sans effet
# sur le contenu des poches : Kevin garde ses pièces, et la clé du biome suivant.
#
# Les dialogues de chaque biome sont dans Resources/Environments. Une réplique s'écrit
# "NOM : texte", et son portrait est cherché dans PORTRAITS.
#   await STORY.play_once("nom_du_dialogue", ["KEVIN : Bonjour !"])

const THEME := preload("res://Themes/MainTheme.tres")
const GOLD := Color(1, 0.87, 0.55)
const LETTERS_PER_SECOND := 50.0

const PORTRAITS := {
	"KEVIN": preload("res://Scenes/Sprites/Portrait.png"),
	"PRINCESSE": preload("res://Scenes/Sprites/Portrait_Princess.png"),
	"BARON": preload("res://Scenes/Sprites/Portrait_Baron.png"),
	"BÉBERT": preload("res://Scenes/Sprites/Portrait_Executioner.png"),
	"JEAN-TRONC": preload("res://Scenes/Sprites/Portrait_Treant.png"),
	"OSCAR": preload("res://Scenes/Sprites/Portrait_BoneKing.png"),
}

# Une phrase au hasard sur l'écran de mort
const DEATH_LINES := [
	"Le Baron retourne le Sablier : il veut revoir cette chute.",
	"« Coupez ! On la refait ! » dit le Baron en retournant le Sablier.",
	"Le Sablier se retourne. Kevin aussi, dans sa tombe.",
	"Le Baron remonte le temps, juste pour se moquer une deuxième fois.",
	"Le héros ne peut pas mourir avant la fin du film. Sablier !",
]

signal next_line_asked

var is_playing := false
var _skipped := false
var _visible_letters := 0.0

var _dialog_page : Control
var _portrait : TextureRect
var _name_label : Label
var _text_label : Label
var _hourglass_page : Control
var _hourglass : TextureRect

func _ready() -> void:
	layer = 95  # Au-dessus des écrans de fin, sous la transition d'écran
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dialog_page = _build_dialog_page()
	_hourglass_page = _build_hourglass_page()

# --- Dialogues --------------------------------------------------------------------

# Joue un dialogue seulement la première fois (retenu dans la sauvegarde)
func play_once(dialog_name: String, lines: Array) -> void:
	if lines.is_empty() or dialog_name in GAME.seen_dialogs:
		return
	GAME.seen_dialogs.append(dialog_name)
	GAME.save_game()
	await play(lines)

# Affiche les répliques une par une, jeu en pause. À attendre avec `await`.
func play(lines: Array) -> void:
	if lines.is_empty() or is_playing:
		return
	is_playing = true
	_skipped = false
	get_tree().paused = true
	_dialog_page.show()
	for line in lines:
		_show_line(line)
		await next_line_asked
		if _skipped:
			break
	_dialog_page.hide()
	# La touche qui ferme le dialogue ne doit pas aussi faire attaquer Kevin
	await get_tree().physics_frame
	await get_tree().physics_frame
	get_tree().paused = false
	is_playing = false

func _show_line(line: String) -> void:
	var parts := line.split(" : ", true, 1)
	_portrait.texture = PORTRAITS.get(parts[0])
	_portrait.visible = _portrait.texture != null
	_name_label.text = parts[0]
	_text_label.text = parts[1]
	_text_label.visible_characters = 0
	_visible_letters = 0.0

func _is_line_complete() -> bool:
	return _text_label.visible_characters >= _text_label.text.length()

func _process(delta: float) -> void:
	if _dialog_page.visible and not _is_line_complete():
		_visible_letters += LETTERS_PER_SECOND * delta
		_text_label.visible_characters = int(_visible_letters)

func _input(event: InputEvent) -> void:
	if not _dialog_page.visible or TRANSITION.is_transitioning:
		return
	if event.is_action_pressed("ui_cancel"):
		_skipped = true
		next_line_asked.emit()
	elif event.is_action_pressed("ui_accept"):
		if _is_line_complete():
			next_line_asked.emit()
		else:
			_text_label.visible_characters = _text_label.text.length()  # Affiche tout de suite la fin
	get_viewport().set_input_as_handled()

# --- Sablier ----------------------------------------------------------------------

# Le Sablier se retourne et le temps remonte : toutes les parties recommencent au début
func play_hourglass() -> void:
	is_playing = true
	get_tree().paused = true
	_hourglass.rotation = 0.0
	_hourglass_page.modulate.a = 0.0
	_hourglass_page.show()
	var tween := create_tween()
	tween.tween_property(_hourglass_page, "modulate:a", 1.0, 0.4)
	tween.tween_interval(0.3)
	tween.tween_property(_hourglass, "rotation", PI, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN_OUT)
	tween.tween_interval(0.6)
	tween.tween_property(_hourglass_page, "modulate:a", 0.0, 0.4)
	await tween.finished
	_hourglass_page.hide()
	is_playing = false

# --- Interface --------------------------------------------------------------------

func _build_dialog_page() -> Control:
	var page := _new_page(Color(0, 0, 0, 0.45))

	var panel := Panel.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_left = 24
	panel.offset_right = -24
	panel.offset_top = -108
	panel.offset_bottom = -16
	page.add_child(panel)

	_portrait = TextureRect.new()
	_portrait.position = Vector2(12, 12)
	panel.add_child(_portrait)

	_name_label = _make_label(Vector2(76, 8), Vector2(400, 20), GOLD)
	panel.add_child(_name_label)
	_text_label = _make_label(Vector2(76, 28), Vector2(500, 60), Color(0.93, 0.86, 0.75))
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(_text_label)

	var hint := _make_label(Vector2(376, 6), Vector2(204, 16), Color(0.7, 0.62, 0.6))
	hint.text = "Entrée : suite   Échap : passer"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_font_size_override("font_size", 10)
	panel.add_child(hint)
	return page

func _build_hourglass_page() -> Control:
	var page := _new_page(Color(0.05, 0.02, 0.09))
	_hourglass = TextureRect.new()
	_hourglass.texture = preload("res://Scenes/Sprites/Hourglass.png")
	_hourglass.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hourglass.pivot_offset = _hourglass.texture.get_size() / 2.0
	_hourglass.scale = Vector2(2, 2)
	page.add_child(_hourglass)
	return page

func _new_page(color: Color) -> Control:
	var page := ColorRect.new()
	page.color = color
	page.theme = THEME
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.hide()
	add_child(page)
	return page

func _make_label(pos: Vector2, label_size: Vector2, color: Color) -> Label:
	var label := Label.new()
	label.position = pos
	label.size = label_size
	label.add_theme_color_override("font_color", color)
	return label
