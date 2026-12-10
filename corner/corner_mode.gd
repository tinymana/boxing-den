class_name CornerMode
extends CanvasLayer
## The corner between rounds: a real-time clock, the boxer's own words, his
## condition, and more jobs than there is time for. Every job goes through
## CornerEffects, the same rules the CPU corner and the tests use.

signal finished(towel: bool)

const ACTIONS := [
	["cut", "Work the cut", "Slows the bleeding. The cut stays."],
	["swelling", "Ice the eye", "Eases the swelling for a while."],
	["breathing", "Slow his breathing", "Composure, and a little wind."],
	["hydration", "Water", "A small lift in stamina."],
	["motivation", "Talk to him", "Different men need different words."],
]
const TACTIC_STEPS := 0.5

var sim: FightSim
var me: FighterState
var opp: FighterState
var cfg: SimConfig
## Future manager skill trees multiply these (Cutman, Motivator).
var cutman_skill := 1.0
var motivator_skill := 1.0

var _clock := 60.0
var _open := false
var _done_actions: Dictionary = {}
var _game: CornerMinigame
var _game_kind := ""
var _towel_armed := false

var _root: Control
var _clock_label: Label
var _line: Label
var _meters: Dictionary = {}
var _buttons: Dictionary = {}
var _auto_buttons: Dictionary = {}
var _feedback: Label
var _stage: Control
var _talk_box: VBoxContainer
var _tactics_box: Control
var _towel_button: Button
var _dialogue_data: Dictionary = {}


func _ready() -> void:
	layer = 10
	visible = false


func open(fight: FightSim, player_index: int) -> void:
	sim = fight
	cfg = fight.cfg
	me = fight.fighters[player_index]
	opp = fight.fighters[1 - player_index]
	_clock = cfg.f("fight", "break_seconds", 60.0)
	_done_actions.clear()
	_towel_armed = false
	_dialogue_data = SimConfig.load_json(FighterDialogue.DATA_PATH)
	if _root != null:
		_root.queue_free()
	_build()
	visible = true
	_open = true
	_refresh()
	_speak()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Clock, top left.
	var clock_row := HBoxContainer.new()
	clock_row.position = Vector2(48, 36)
	clock_row.add_theme_constant_override("separation", 0)
	_root.add_child(clock_row)
	clock_row.add_child(_plate(UIKit.label("CORNER", 30, Color.WHITE, "display"), UIKit.OX))
	_clock_label = UIKit.label("60", 52, UIKit.GOLD_HI, "display")
	_clock_label.custom_minimum_size = Vector2(90, 0)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_row.add_child(_plate(_clock_label, Color.BLACK))

	# What the boxer says, bottom left.
	_line = UIKit.label("", 54, Color.WHITE, "display_light")
	_line.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_line.offset_left = 56.0
	_line.offset_right = 1180.0
	_line.offset_top = -210.0
	_line.offset_bottom = -90.0
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_line.add_theme_color_override("font_shadow_color", Color.BLACK)
	_line.add_theme_constant_override("shadow_outline_size", 10)
	_root.add_child(_line)
	var who := UIKit.label("%s, after round %d of %d" % [me.profile.full_name(), sim.round_number, sim.total_rounds], 24, UIKit.GOLD, "label")
	who.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	who.offset_left = 58.0
	who.offset_top = -84.0
	who.offset_bottom = -52.0
	who.offset_right = 1100.0
	_root.add_child(who)

	# Minigame stage, centre-left.
	_stage = Control.new()
	_stage.position = Vector2(200, 190)
	_stage.size = Vector2(760, 520)
	_root.add_child(_stage)

	# Work panel, right.
	var panel := UIKit.panel(Color(0, 0, 0, 0.86), UIKit.LINE, 1, 26)
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -640.0
	panel.offset_right = -36.0
	panel.offset_top = 36.0
	panel.offset_bottom = -36.0
	_root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	for row: Array in [["cut", "Cut"], ["swelling", "Swelling"], ["stamina", "Stamina"], ["composure", "Composure"], ["trust", "Trust in you"]]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		var name_label := UIKit.label(str(row[1]), 22, UIKit.CANVAS, "body")
		name_label.custom_minimum_size = Vector2(190, 0)
		var meter := UIKit.meter(UIKit.GOLD, 14)
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(name_label)
		line.add_child(meter)
		column.add_child(line)
		_meters[row[0]] = {"meter": meter, "label": name_label}
	column.add_child(UIKit.label("If the cut or the swelling is too bad at the bell, the doctor stops the fight.", 18, UIKit.MUTE, "body"))

	var seconds: Dictionary = cfg.section("corner").get("action_seconds", {})
	for action: Array in ACTIONS:
		var id := str(action[0])
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		var button := Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text = "%s   %ds\n%s" % [str(action[1]).to_upper(), int(seconds.get(id, 8)), action[2]]
		_style_action(button)
		button.pressed.connect(_start_action.bind(id, false))
		line.add_child(button)
		_buttons[id] = button
		if id != "motivation":
			var auto := Button.new()
			auto.text = "AUTO"
			auto.tooltip_text = "Let the cutman do it: a solid result, never a perfect one."
			_style_action(auto)
			auto.pressed.connect(_start_action.bind(id, true))
			line.add_child(auto)
			_auto_buttons[id] = auto
		column.add_child(line)

	_talk_box = VBoxContainer.new()
	_talk_box.visible = false
	column.add_child(_talk_box)
	var talk_lines: Dictionary = _dialogue_data.get("motivation", {})
	for approach: String in ["fire_up", "reassure", "technical"]:
		var say := Button.new()
		say.text = "\"%s\"" % str((talk_lines.get(approach, {}) as Dictionary).get("text", approach))
		say.alignment = HORIZONTAL_ALIGNMENT_LEFT
		say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_action(say)
		say.pressed.connect(_motivate.bind(approach))
		_talk_box.add_child(say)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 14)
	column.add_child(row2)
	var tactics := UIKit.button("TACTICS", 26, false)
	tactics.pressed.connect(_toggle_tactics)
	row2.add_child(tactics)
	_towel_button = UIKit.button("THROW IN THE TOWEL", 26, false)
	_towel_button.pressed.connect(_towel)
	row2.add_child(_towel_button)

	_feedback = UIKit.label("", 22, UIKit.GOLD_HI, "body")
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.custom_minimum_size = Vector2(0, 58)
	column.add_child(_feedback)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var out := UIKit.button("SECONDS OUT", 34, true)
	out.pressed.connect(_finish.bind(false))
	column.add_child(out)

	_build_tactics()


func _plate(content: Control, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var style := UIKit.box(color, Color.BLACK, 1, 0, 0.2)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 6
	style.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", style)
	p.add_child(content)
	return p


func _style_action(b: Button) -> void:
	b.add_theme_font_override("font", UIKit.font("body_bold"))
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_stylebox_override("normal", UIKit.box(UIKit.PANEL, UIKit.LINE, 1, 12))
	b.add_theme_stylebox_override("hover", UIKit.box(UIKit.PANEL, UIKit.GOLD, 1, 12))
	b.add_theme_stylebox_override("pressed", UIKit.box(Color("#1c1508"), UIKit.GOLD_HI, 1, 12))
	b.add_theme_stylebox_override("focus", UIKit.box(Color.TRANSPARENT, UIKit.GOLD_HI, 1, 12))
	b.add_theme_stylebox_override("disabled", UIKit.box(Color("#0c0a09"), Color("#1d1815"), 1, 12))
	b.add_theme_color_override("font_color", UIKit.CANVAS)
	b.add_theme_color_override("font_hover_color", UIKit.GOLD_HI)
	b.add_theme_color_override("font_disabled_color", Color("#5d564e"))


func _build_tactics() -> void:
	_tactics_box = UIKit.panel(Color(0.02, 0.015, 0.015, 0.94), UIKit.GOLD, 2, 28)
	_tactics_box.position = Vector2(120, 150)
	_tactics_box.custom_minimum_size = Vector2(1040, 0)
	_tactics_box.visible = false
	_root.add_child(_tactics_box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_tactics_box.add_child(column)
	column.add_child(UIKit.label("TACTICS FOR THE NEXT ROUND", 44, Color.WHITE, "display"))
	var follow := UIKit.label("", 22, UIKit.STEEL, "body")
	follow.name = "Follow"
	column.add_child(follow)
	for key: String in Tactics.KEYS:
		var labels: Array = Tactics.LABELS[key]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 16)
		var low := UIKit.label(str(labels[1]), 22, UIKit.CANVAS, "body")
		low.custom_minimum_size = Vector2(210, 0)
		low.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var slider := HSlider.new()
		slider.min_value = -1.0
		slider.max_value = 1.0
		slider.step = TACTIC_STEPS
		slider.value = me.tactics.get_value(key)
		slider.custom_minimum_size = Vector2(300, 28)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_set_tactic.bind(key))
		var high := UIKit.label(str(labels[2]), 22, UIKit.CANVAS, "body")
		high.custom_minimum_size = Vector2(210, 0)
		var title := UIKit.label(str(labels[0]).to_upper(), 24, UIKit.GOLD, "label")
		title.custom_minimum_size = Vector2(230, 0)
		line.add_child(title)
		line.add_child(low)
		line.add_child(slider)
		line.add_child(high)
		column.add_child(line)
	var close := UIKit.button("DONE", 26, true)
	close.pressed.connect(_toggle_tactics)
	close.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(close)


func _set_tactic(value: float, key: String) -> void:
	me.tactics.set_value(key, value)


func _toggle_tactics() -> void:
	if _game != null:
		return
	_tactics_box.visible = not _tactics_box.visible
	if _tactics_box.visible:
		var follow: Label = _tactics_box.find_child("Follow", true, false)
		follow.text = "Right now he will carry out about %d%% of what you ask. Discipline, trust, fatigue and being hurt all change that." % int(round(me.compliance() * 100.0))


func _process(delta: float) -> void:
	if not _open:
		return
	_clock -= delta
	_clock_label.text = str(int(ceil(maxf(_clock, 0.0))))
	_clock_label.add_theme_color_override("font_color", UIKit.BLOOD if _clock <= 10.0 else UIKit.GOLD_HI)
	if _clock <= 0.0:
		_finish(false)


func _start_action(id: String, auto: bool) -> void:
	if _game != null or _done_actions.has(id) or not _open:
		return
	_tactics_box.visible = false
	if id == "motivation":
		_talk_box.visible = not _talk_box.visible
		return
	_talk_box.visible = false
	var seconds: Dictionary = cfg.section("corner").get("action_seconds", {})
	_game = CornerMinigame.new()
	_game.kind = id
	_game.duration = float(seconds.get(id, 8))
	_game.auto = auto
	_game.auto_quality = CornerEffects.auto_quality(cfg)
	_game_kind = id
	_game.done.connect(_action_done)
	_stage.add_child(_game)
	_game.size = _stage.size
	_done_actions[id] = true
	_refresh()


func _action_done(quality: float) -> void:
	var id := _game_kind
	if _game != null:
		_game.queue_free()
		_game = null
	var text := ""
	match id:
		"cut":
			var side := me.worst_cut_side()
			var r := CornerEffects.treat_cut(me, side, quality, cfg, cutman_skill)
			text = "Bleeding %d → %d." % [int(r["bleed_before"]), int(r["bleed_after"])]
		"swelling":
			var side := me.worst_swelling_side()
			var r := CornerEffects.treat_swelling(me, side, quality, cfg, cutman_skill)
			text = "Swelling eased by %d%% for now." % int(float(r["relief"]) * 100.0)
		"hydration":
			var r := CornerEffects.hydrate(me, quality, cfg, cutman_skill)
			text = "Stamina +%.1f." % float(r["stamina_gain"])
		"breathing":
			var r := CornerEffects.breathe(me, quality, cfg, cutman_skill)
			text = "Composure +%.0f, stamina +%.1f." % [float(r["composure_gain"]), float(r["stamina_gain"])]
	_feedback.text = "%s  (%d%% job)" % [text, int(round(quality * 100.0))]
	AudioEvents.sfx("corner." + id, quality)
	_refresh()
	_speak()


func _motivate(approach: String) -> void:
	if _done_actions.has("motivation") or _game != null:
		return
	_done_actions["motivation"] = true
	_talk_box.visible = false
	var seconds: Dictionary = cfg.section("corner").get("action_seconds", {})
	_clock -= float(seconds.get("motivation", 8))
	var said: Dictionary = (_dialogue_data.get("motivation", {}) as Dictionary).get(approach, {})
	AudioEvents.voice(str(said.get("voice_event", "coach." + approach)), "coach", str(said.get("text", "")))
	var r := CornerEffects.motivate(me, approach, cfg, motivator_skill)
	_feedback.text = "Confidence %+d, composure %+d, trust %+d." % [int(r["confidence"]), int(r["composure"]), int(r["trust"])]
	_refresh()


func _towel() -> void:
	if not _towel_armed:
		_towel_armed = true
		_towel_button.text = "PRESS AGAIN TO STOP THE FIGHT"
		return
	_finish(true)


func _finish(towel: bool) -> void:
	if not _open:
		return
	_open = false
	if _game != null:
		# The bell goes mid-job: whatever was done so far still counts.
		_game.finish()
	visible = false
	finished.emit(towel)


func _refresh() -> void:
	var cut_side := me.worst_cut_side()
	var swell_side := me.worst_swelling_side()
	var concern := 0.5 * float(me.cut[cut_side]) + 0.5 * float(me.bleed[cut_side])
	_set_meter("cut", "Cut, %s eye" % ("left" if cut_side == 0 else "right") if concern > 0.5 else "No cut", concern / cfg.f("referee", "doctor_cut_concern", 80.0) * 100.0, true)
	var swell := me.effective_swelling(swell_side)
	_set_meter("swelling", "Swelling, %s eye" % ("left" if swell_side == 0 else "right"), swell / cfg.f("referee", "doctor_swelling", 90.0) * 100.0, true)
	_set_meter("stamina", "Stamina", me.stamina, false)
	_set_meter("composure", "Composure", me.composure, false)
	_set_meter("trust", "Trust in you", me.trust, false)
	var seconds: Dictionary = cfg.section("corner").get("action_seconds", {})
	for id: String in _buttons:
		var blocked := _done_actions.has(id) or _game != null or float(seconds.get(id, 8)) > _clock + 0.5
		(_buttons[id] as Button).disabled = blocked
		if _auto_buttons.has(id):
			(_auto_buttons[id] as Button).disabled = blocked


## danger = true: the bar fills toward the doctor's limit and turns red near it.
func _set_meter(key: String, text: String, value: float, danger: bool) -> void:
	var entry: Dictionary = _meters[key]
	(entry["label"] as Label).text = text
	var meter: ProgressBar = entry["meter"]
	meter.value = clampf(value, 0.0, 100.0)
	if danger:
		UIKit.set_meter_color(meter, UIKit.BLOOD if value >= 75.0 else UIKit.GOLD)
	else:
		UIKit.set_meter_color(meter, UIKit.BLOOD if value < 35.0 else UIKit.GOLD)


func _speak() -> void:
	var lines := FighterDialogue.lines(me, opp, 1)
	if lines.is_empty():
		return
	var said: Dictionary = lines[0]
	_line.text = "“%s”" % str(said["text"])
	AudioEvents.voice(str(said["voice_event"]), me.profile.id, str(said["text"]), me.condition())
