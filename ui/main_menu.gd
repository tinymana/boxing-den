extends Control
## Title screen. Only the entries that work in this build can be chosen; the
## rest are shown greyed out so nobody mistakes them for finished features.

const FIGHT_SCENE := "res://presentation/fight.tscn"
const ENTRIES := [
	["New Career", false], ["Load Career", false], ["Exhibition", true], ["Boxing Universe", false],
	["Hall of Fame", false], ["Settings", false], ["Credits", false], ["Exit", true],
]

var _setup: Control
var _menu: VBoxContainer


func _ready() -> void:
	Music.play("menu")
	var backdrop := ColorRect.new()
	backdrop.color = Color.BLACK
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var art := _texture("res://assets/backgrounds/title_background.png")
	if art != null:
		var picture := TextureRect.new()
		picture.texture = art
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		add_child(picture)
	var shade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0.94))
	gradient.set_color(1, Color(0, 0, 0, 0.0))
	gradient.set_offset(1, 0.62)
	var ramp := GradientTexture2D.new()
	ramp.gradient = gradient
	shade.texture = ramp
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(shade)

	var column := VBoxContainer.new()
	column.position = Vector2(110, 70)
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	var studio := _texture("res://assets/art/tiny_mana_mark.png")
	if studio != null:
		var studio_mark := TextureRect.new()
		studio_mark.texture = studio
		studio_mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		studio_mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		studio_mark.custom_minimum_size = Vector2(300, 78)
		studio_mark.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.add_child(studio_mark)
	else:
		column.add_child(UIKit.label("TINY MANA STUDIOS", 26, UIKit.CANVAS, "label"))
	var logo := _texture("res://assets/art/logo_boxing_den.png")
	if logo != null:
		var mark := TextureRect.new()
		mark.texture = logo
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		mark.custom_minimum_size = Vector2(760, 254)
		column.add_child(mark)
	else:
		column.add_child(UIKit.label("BOXING DEN", 150, Color.WHITE, "display"))

	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 2)
	column.add_child(_menu)
	var first: Button = null
	for entry: Array in ENTRIES:
		var button := _menu_button(str(entry[0]), bool(entry[1]))
		_menu.add_child(button)
		if bool(entry[1]) and first == null:
			first = button
	column.add_child(UIKit.label("Build your gym. Develop fighters.", 30, UIKit.CANVAS, "display_light"))
	column.add_child(UIKit.label("CREATE CHAMPIONS.", 46, UIKit.GOLD, "display"))
	var note := UIKit.label("First playable build. Greyed-out entries are not in this build.", 20, UIKit.MUTE, "body")
	note.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	note.offset_left = 112.0
	note.offset_top = -52.0
	note.offset_right = 900.0
	add_child(note)
	_build_setup()
	if first != null:
		first.grab_focus()
	if Game.arg("open", "") == "exhibition":
		_open_setup()


func _texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


func _menu_button(text: String, enabled: bool) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(520, 0)
	b.add_theme_font_override("font", UIKit.font("label"))
	b.add_theme_font_size_override("font_size", 34)
	var plain := UIKit.box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0)
	plain.content_margin_left = 54
	plain.content_margin_top = 4
	plain.content_margin_bottom = 4
	plain.border_color = Color(UIKit.GOLD, 0.35)
	plain.border_width_bottom = 1
	var hot: StyleBoxFlat = plain.duplicate()
	hot.bg_color = Color(UIKit.GOLD, 0.22)
	hot.border_color = UIKit.GOLD_HI
	hot.border_width_bottom = 2
	hot.border_width_top = 2
	b.add_theme_stylebox_override("normal", plain)
	b.add_theme_stylebox_override("disabled", plain)
	b.add_theme_stylebox_override("hover", hot)
	b.add_theme_stylebox_override("focus", hot)
	b.add_theme_stylebox_override("pressed", hot)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", UIKit.GOLD_HI)
	b.add_theme_color_override("font_focus_color", UIKit.GOLD_HI)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.28))
	if enabled:
		b.pressed.connect(_on_menu.bind(text))
	return b


func _on_menu(entry: String) -> void:
	match entry:
		"Exhibition":
			_open_setup()
		"Exit":
			get_tree().quit()


func _build_setup() -> void:
	_setup = UIKit.panel(Color(0.02, 0.015, 0.015, 0.96), UIKit.GOLD, 2, 40)
	_setup.set_anchors_preset(Control.PRESET_CENTER)
	_setup.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_setup.grow_vertical = Control.GROW_DIRECTION_BOTH
	_setup.visible = false
	add_child(_setup)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	_setup.add_child(column)
	column.add_child(UIKit.label("EXHIBITION: THREE ROUNDS", 60, Color.WHITE, "display"))
	column.add_child(UIKit.label("Whose corner are you working? You never throw a punch. You get sixty seconds between rounds.", 24, UIKit.STEEL, "body"))
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 24)
	column.add_child(cards)
	for n in 2:
		var fighter := FightSetup.load_fighter(Game.fighter_ids[n])
		var card := Button.new()
		card.custom_minimum_size = Vector2(520, 250)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.text = "%s\n\"%s\"\n%s, %s\n%d-%d-%d, %d KO\n%d cm, reach %d cm" % [
			fighter.display_name().to_upper(), fighter.nickname,
			fighter.style.capitalize().replace("_", "-"), fighter.stance,
			int(fighter.record.get("wins", 0)), int(fighter.record.get("losses", 0)), int(fighter.record.get("draws", 0)), int(fighter.record.get("kos", 0)),
			int(fighter.height_cm), int(fighter.reach_cm),
		]
		card.add_theme_font_override("font", UIKit.font("label"))
		card.add_theme_font_size_override("font_size", 32)
		card.add_theme_stylebox_override("normal", UIKit.box(UIKit.PANEL, UIKit.LINE, 2, 24))
		card.add_theme_stylebox_override("hover", UIKit.box(Color("#1c1508"), UIKit.GOLD_HI, 2, 24))
		card.add_theme_stylebox_override("focus", UIKit.box(Color("#1c1508"), UIKit.GOLD_HI, 2, 24))
		card.add_theme_stylebox_override("pressed", UIKit.box(Color("#1c1508"), UIKit.GOLD_HI, 2, 24))
		card.add_theme_color_override("font_hover_color", UIKit.GOLD_HI)
		card.pressed.connect(_start.bind(n))
		cards.add_child(card)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 18)
	column.add_child(buttons)
	var back := UIKit.button("BACK", 26, false)
	back.pressed.connect(func() -> void: _setup.visible = false)
	buttons.add_child(back)
	var fresh := UIKit.button("GENERATE TWO NEW BOXERS", 26, false)
	fresh.pressed.connect(_reroll.bind(true))
	buttons.add_child(fresh)
	var house := UIKit.button("VALE v BRASK", 26, false)
	house.pressed.connect(_reroll.bind(false))
	buttons.add_child(house)


## Swaps the two boxers on offer: a freshly generated pair, or the house pair.
func _reroll(generated: bool) -> void:
	if generated:
		var first := randi() % 900000 + 1
		Game.fighter_ids = ["gen:%d" % first, "gen:%d" % (first + 1 + randi() % 5000)]
	else:
		Game.fighter_ids = ["vale", "brask"]
	_setup.queue_free()
	_build_setup()
	_setup.visible = true


func _open_setup() -> void:
	_setup.visible = true


func _start(player: int) -> void:
	Game.player_index = player
	Game.new_seed()
	Game.goto(FIGHT_SCENE if Game.has_arg("skip-weighin") else "res://presentation/weigh_in.tscn")       # the weigh-in comes first; Enter skips it
