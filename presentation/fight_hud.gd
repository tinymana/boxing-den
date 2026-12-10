class_name FightHud
extends CanvasLayer
## Broadcast-style graphics for the fight: clock, name plates with stamina and
## punch counts, unofficial score, banners, knockdown count and commentary.
## Reads simulation state; never writes to it.

var _clock: Label
var _round: Label
var _plates: Array[Dictionary] = []
var _score: Label
var _banner: Label
var _banner_time := 0.0
var _commentary: Label
var _commentary_time := 0.0
var _speed: Label
var _camera_tag: Label
var _card: PanelContainer
var _reply_text := ""
var _reply_event := ""
var _reply_in := 0.0
var _replay_tag: Label
var _tape: Control
var _root: Control
var _lines: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _last_comment_ms := 0


var _decision: Label

func _ready() -> void:
	layer = 5
	_lines = SimConfig.load_json("res://data/commentary.json")
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Clock, top centre.
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.offset_top = 28.0
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.add_theme_constant_override("separation", 0)
	_root.add_child(top)
	_round = UIKit.label("ROUND 1", 30, Color.WHITE, "display")
	top.add_child(_plate(_round, UIKit.OX))
	_clock = UIKit.label("3:00", 40, UIKit.GOLD_HI, "display")
	_clock.custom_minimum_size = Vector2(110, 0)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_plate(_clock, Color.BLACK))

	_speed = UIKit.label("", 24, UIKit.MUTE, "label")
	_speed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_speed.offset_left = -220.0
	_speed.offset_top = 34.0
	_root.add_child(_speed)
	_camera_tag = UIKit.label("", 22, UIKit.MUTE, "label")
	_camera_tag.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_camera_tag.offset_left = 40.0
	_camera_tag.offset_top = 34.0
	_root.add_child(_camera_tag)
	_replay_tag = UIKit.label("REPLAY", 70, UIKit.GOLD_HI, "metal")
	_replay_tag.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_replay_tag.offset_left = -260.0
	_replay_tag.offset_top = 96.0
	_replay_tag.visible = false
	_root.add_child(_replay_tag)

	# Name plates, bottom corners.
	for side in 2:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		box.custom_minimum_size = Vector2(520, 0)
		if side == 0:
			box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
			box.offset_left = 60.0
			box.offset_right = 580.0
		else:
			box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
			box.offset_left = -580.0
			box.offset_right = -60.0
		box.offset_top = -170.0
		box.offset_bottom = -44.0
		box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_root.add_child(box)
		var name_label := UIKit.label("", 44, Color.WHITE, "display")
		var stats := UIKit.label("", 24, UIKit.STEEL, "label")
		var stamina := UIKit.meter(UIKit.GOLD, 14)
		if side == 1:
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			stamina.fill_mode = ProgressBar.FILL_END_TO_BEGIN
		box.add_child(name_label)
		box.add_child(stamina)
		box.add_child(stats)
		_plates.append({"name": name_label, "stats": stats, "stamina": stamina})

	_score = UIKit.label("", 26, UIKit.GOLD_HI, "label")
	_score.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_score.offset_top = -78.0
	_score.offset_bottom = -44.0
	_score.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_score)

	_commentary = UIKit.label("", 34, Color.WHITE, "display_light")
	_commentary.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_commentary.offset_top = -150.0
	_commentary.offset_bottom = -100.0
	_commentary.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_commentary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_commentary.add_theme_color_override("font_shadow_color", Color.BLACK)
	_commentary.add_theme_constant_override("shadow_offset_y", 3)
	_commentary.add_theme_constant_override("shadow_outline_size", 8)
	_root.add_child(_commentary)

	_banner = UIKit.label("", 150, Color.WHITE, "metal")
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_banner.add_theme_constant_override("shadow_offset_y", 6)
	_banner.add_theme_constant_override("shadow_outline_size", 16)
	_banner.modulate.a = 0.0
	_root.add_child(_banner)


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


func set_names(a: FighterProfile, b: FighterProfile) -> void:
	(_plates[0]["name"] as Label).text = a.last_name.to_upper()
	(_plates[1]["name"] as Label).text = b.last_name.to_upper()


func set_hud_visible(show_it: bool) -> void:
	_root.visible = show_it


func update_from(sim: FightSim, speed: float) -> void:
	var left := int(ceil(sim.round_seconds_left()))
	_clock.text = "%d:%02d" % [left / 60, left % 60]
	_round.text = "ROUND %d OF %d" % [maxi(sim.round_number, 1), sim.total_rounds]
	_speed.text = "" if is_equal_approx(speed, 1.0) else "SPEED x%s" % str(speed)
	for side in 2:
		var f := sim.fighters[side]
		var plate: Dictionary = _plates[side]
		var meter: ProgressBar = plate["stamina"]
		meter.value = f.stamina
		UIKit.set_meter_color(meter, UIKit.BLOOD if f.stamina < 35.0 else UIKit.GOLD)
		(plate["stats"] as Label).text = "LANDED %d OF %d   POWER %d" % [int(f.total_stats["landed"]), int(f.total_stats["thrown"]), int(f.total_stats["power_landed"])]
	var card := sim.unofficial_judge()
	if card != null and not card.cards.is_empty():
		_score.text = "BROADCAST CARD  %d - %d" % [card.total(0), card.total(1)]
	else:
		_score.text = ""


## Shows which camera the player has taken; empty when the director has it.
func camera_tag(text: String) -> void:
	_camera_tag.text = text if text == "" else text + "   (0: DIRECTOR)"


# --- Broadcast presentation package ------------------------------------------------

## Opening titles: black, the studio mark, the game's logo slamming in, "FIGHT NIGHT".
func opening_titles(seconds: float) -> void:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(layer)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(black)
	var stack := VBoxContainer.new()
	stack.set_anchors_preset(Control.PRESET_CENTER)
	stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	stack.grow_vertical = Control.GROW_DIRECTION_BOTH
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 10)
	layer.add_child(stack)
	var presents := _picture("res://assets/art/tiny_mana_mark.png", Vector2(420, 110))
	stack.add_child(presents)
	var small := UIKit.label("PRESENTS", 26, UIKit.GOLD, "label")
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(small)
	var logo := _picture("res://assets/art/logo_boxing_den.png", Vector2(1100, 367))
	stack.add_child(logo)
	var night := UIKit.label("FIGHT NIGHT", 120, Color.WHITE, "metal")
	night.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(night)
	logo.modulate.a = 0.0
	night.modulate.a = 0.0
	logo.pivot_offset = Vector2(550, 183)
	logo.scale = Vector2(1.7, 1.7)
	var tween := create_tween()
	tween.tween_interval(0.5)
	tween.tween_property(logo, "modulate:a", 1.0, 0.18)
	tween.parallel().tween_property(logo, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(night, "modulate:a", 1.0, 0.25)
	tween.parallel().tween_property(black, "color:a", 0.55, 1.2)
	tween.tween_interval(maxf(seconds - 2.9, 0.2))
	tween.tween_property(layer, "modulate:a", 0.0, 0.5)
	tween.tween_callback(layer.queue_free)
	wipe(seconds - 0.35)


## The matchup card: each boxer slides in from his side with his record, "VS" between.
func matchup_card(a: FighterProfile, b: FighterProfile, seconds: float) -> void:
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(layer)
	var tween := create_tween()
	for side in 2:
		var who := a if side == 0 else b
		var panel := UIKit.panel(Color(0.03, 0.02, 0.02, 0.9), UIKit.BLOOD if side == 1 else Color("#1b3a8c"), 3, 34)
		panel.custom_minimum_size = Vector2(760, 0)
		panel.position = Vector2(-800 if side == 0 else 1960, 330)
		layer.add_child(panel)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		panel.add_child(box)
		var align := HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		for row: Array in [[who.first_name.to_upper(), 40, Color.WHITE, "label"], [who.last_name.to_upper(), 130, Color.WHITE, "metal"], ["\"%s\"" % who.nickname, 34, UIKit.GOLD_HI, "display_light"],
				["%d-%d-%d   %d KO" % [int(who.record.get("wins", 0)), int(who.record.get("losses", 0)), int(who.record.get("draws", 0)), int(who.record.get("kos", 0))], 44, Color.WHITE, "label"],
				["%s   %d cm   reach %d cm" % [who.style.capitalize().replace("_", "-"), int(who.height_cm), int(who.reach_cm)], 26, UIKit.MUTE, "label"]]:
			var line := UIKit.label(str(row[0]), int(row[1]), row[2], str(row[3]))
			line.horizontal_alignment = align
			box.add_child(line)
		tween.parallel().tween_property(panel, "position:x", 110.0 if side == 0 else 1050.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var versus := UIKit.label("VS", 170, Color.WHITE, "metal")
	versus.position = Vector2(868, 420)
	versus.modulate.a = 0.0
	layer.add_child(versus)
	tween.tween_property(versus, "modulate:a", 1.0, 0.2)
	tween.tween_interval(maxf(seconds - 1.2, 0.2))
	tween.tween_property(layer, "modulate:a", 0.0, 0.35)
	tween.tween_callback(layer.queue_free)


## Name strap in the lower third of the screen, for a boxer's walk to the ring.
func lower_third(who: FighterProfile, corner: Color, seconds: float) -> void:
	var strap := UIKit.panel(Color(0.03, 0.02, 0.02, 0.92), corner, 3, 22)
	strap.position = Vector2(-900, 700)
	strap.custom_minimum_size = Vector2(780, 0)
	_root.add_child(strap)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	strap.add_child(box)
	box.add_child(UIKit.label(who.display_name().to_upper(), 84, Color.WHITE, "metal"))
	box.add_child(UIKit.label("\"%s\"    %d-%d-%d, %d KO    %s" % [who.nickname, int(who.record.get("wins", 0)), int(who.record.get("losses", 0)), int(who.record.get("draws", 0)), int(who.record.get("kos", 0)), who.nationality.replace("Fictional — ", "")], 28, UIKit.GOLD_HI, "label"))
	var tween := create_tween()
	tween.tween_property(strap, "position:x", 60.0, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_interval(maxf(seconds - 0.9, 0.2))
	tween.tween_property(strap, "position:x", -900.0, 0.35)
	tween.tween_callback(strap.queue_free)


## A gold bar sweeping across the screen: the cut in and out of replays and titles.
func wipe(delay: float = 0.0) -> void:
	var bar := ColorRect.new()
	bar.color = UIKit.GOLD_HI
	bar.size = Vector2(520, 1700)
	bar.rotation = 0.35
	bar.position = Vector2(-900, -300)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar)
	var dark := ColorRect.new()
	dark.color = Color(0.05, 0.03, 0.02)
	dark.size = Vector2(160, 1700)
	dark.position = Vector2(-170, 0)
	bar.add_child(dark)
	var tween := create_tween()
	tween.tween_interval(maxf(delay, 0.0))
	tween.tween_property(bar, "position:x", 2500.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(bar.queue_free)


func _picture(path: String, size: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = load(path) as Texture2D if ResourceLoader.exists(path) else null
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = size
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return picture


func replay_tag(show_it: bool) -> void:
	_replay_tag.visible = show_it


## The official scorecards, read out one at a time before the decision. Pass [] to clear.
func decision_lines(lines: Array) -> void:
	if _decision == null:
		_decision = UIKit.label("", 40, Color.WHITE, "display")
		_decision.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_decision.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_decision.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_decision.offset_bottom = -170.0
		_decision.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_decision.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		_decision.add_theme_constant_override("shadow_outline_size", 12)
		_root.add_child(_decision)
	_decision.text = "\n".join(PackedStringArray(lines))


func banner(text: String, seconds: float = 1.6, color: Color = Color.WHITE) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.modulate.a = 1.0
	_banner_time = seconds


## Picks a commentary line for an event, shows it and reports it to the audio bus.
func comment(event_id: String, attacker: String = "", defender: String = "", number: int = 0, force: bool = false) -> void:
	var now := Time.get_ticks_msec()
	if not force and now - _last_comment_ms < 2600:
		return
	var text := _pick_line(event_id, attacker, defender, number)
	if text == "":
		return
	_last_comment_ms = now
	_say(event_id, text, force)
	# The analyst often answers the call.
	var reply_id := "result_reply" if event_id.begins_with("result_") else event_id + "_reply"
	_reply_text = _pick_line(reply_id, attacker, defender, number) if _rng.randf() < 0.65 else ""
	_reply_event = reply_id
	_reply_in = 2.4


## Says a line straight away, or after `delay` seconds. `values` fills {full}, {nick} and the like.
func announce(event_id: String, values: Dictionary, delay: float = 0.0) -> void:
	var options: Array = _lines.get(event_id, [])
	if options.is_empty():
		return
	var text := str(options[_rng.randi() % options.size()]).format(values)
	if delay <= 0.0:
		_last_comment_ms = Time.get_ticks_msec()
		_say(event_id, text, true)
		_reply_text = ""
	else:
		_reply_text = text
		_reply_event = event_id
		_reply_in = delay


## Seconds since anything was last said (for filler lines in quiet spells).
func quiet_for() -> float:
	return float(Time.get_ticks_msec() - _last_comment_ms) / 1000.0


func _pick_line(event_id: String, attacker: String, defender: String, number: int) -> String:
	var options: Array = _lines.get(event_id, [])
	if options.is_empty():
		return ""
	return str(options[_rng.randi() % options.size()]).format({"a": attacker, "d": defender, "w": attacker, "n": number})


func _say(event_id: String, line: String, urgent: bool) -> void:
	var analyst := line.begins_with("A|")
	var ring := line.begins_with("R|")
	var text := line.substr(2) if analyst or ring else line
	_commentary.text = text
	_commentary.modulate = Color(0.78, 0.82, 0.9, 1.0) if analyst else (UIKit.GOLD_HI if ring else Color.WHITE)
	_commentary_time = 6.0 if ring else 3.2
	AudioEvents.commentary("commentary." + event_id + (".urgent" if urgent else ""), text)


func show_tale_of_the_tape(a: FighterProfile, b: FighterProfile, rounds: int) -> void:
	_tape = UIKit.panel(Color(0.03, 0.02, 0.02, 0.92), UIKit.GOLD, 2, 36)
	_tape.set_anchors_preset(Control.PRESET_CENTER)
	_tape.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tape.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(_tape)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 60)
	grid.add_theme_constant_override("v_separation", 6)
	_tape.add_child(grid)
	var rows := [
		[a.last_name.to_upper(), "%d ROUNDS" % rounds, b.last_name.to_upper()],
		["\"%s\"" % a.nickname, "", "\"%s\"" % b.nickname],
		["%d-%d-%d" % [int(a.record.get("wins", 0)), int(a.record.get("losses", 0)), int(a.record.get("draws", 0))], "RECORD", "%d-%d-%d" % [int(b.record.get("wins", 0)), int(b.record.get("losses", 0)), int(b.record.get("draws", 0))]],
		[str(a.age), "AGE", str(b.age)],
		["%d cm" % int(a.height_cm), "HEIGHT", "%d cm" % int(b.height_cm)],
		["%d cm" % int(a.reach_cm), "REACH", "%d cm" % int(b.reach_cm)],
		[a.stance.capitalize(), "STANCE", b.stance.capitalize()],
		[a.style.capitalize().replace("_", "-"), "STYLE", b.style.capitalize().replace("_", "-")],
	]
	for n in rows.size():
		var row: Array = rows[n]
		var big := n == 0
		var l := UIKit.label(str(row[0]), 64 if big else 34, Color.WHITE, "display" if big else "label")
		var m := UIKit.label(str(row[1]), 24, UIKit.GOLD, "label")
		var r := UIKit.label(str(row[2]), 64 if big else 34, Color.WHITE, "display" if big else "label")
		m.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.custom_minimum_size = Vector2(360, 0)
		r.custom_minimum_size = Vector2(360, 0)
		m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(l)
		grid.add_child(m)
		grid.add_child(r)


## The scorecards after a round: every judge's score for each round so far, and the totals.
func show_scorecard(a: FighterProfile, b: FighterProfile, judges: Array[Judge], round_number: int) -> void:
	hide_scorecard()
	_card = UIKit.panel(Color(0.03, 0.02, 0.02, 0.94), UIKit.GOLD, 2, 30)
	_card.set_anchors_preset(Control.PRESET_CENTER)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(_card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	_card.add_child(box)
	var title := UIKit.label("SCORECARDS AFTER ROUND %d" % round_number, 40, UIKit.GOLD_HI, "display")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var matchup := UIKit.label("%s   v   %s" % [a.last_name.to_upper(), b.last_name.to_upper()], 26, Color.WHITE, "label")
	matchup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(matchup)
	var grid := GridContainer.new()
	grid.columns = round_number + 2
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 8)
	box.add_child(grid)
	grid.add_child(UIKit.label("", 22, UIKit.MUTE, "label"))
	for n in round_number:
		var head := UIKit.label("R%d" % (n + 1), 22, UIKit.GOLD, "label")
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		grid.add_child(head)
	grid.add_child(UIKit.label("TOTAL", 22, UIKit.GOLD, "label"))
	for judge in judges:
		var who := judge.judge_name.to_upper() + ("" if judge.official else "  (unofficial)")
		grid.add_child(UIKit.label(who, 26, Color.WHITE if judge.official else UIKit.MUTE, "label"))
		var total_a := 0
		var total_b := 0
		for n in round_number:
			var text := "-"
			if n < judge.cards.size():
				var card: Array = judge.cards[n]
				total_a += int(card[0])
				total_b += int(card[1])
				text = "%d-%d" % [int(card[0]), int(card[1])]
			var cell := UIKit.label(text, 28, Color.WHITE, "label")
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			grid.add_child(cell)
		var lead := Color.WHITE if total_a == total_b else UIKit.GOLD_HI
		grid.add_child(UIKit.label("%d-%d" % [total_a, total_b], 30, lead, "label"))
	var hint := UIKit.label("Scores read %s - %s.   ENTER to go to the corner" % [a.last_name, b.last_name], 20, UIKit.MUTE, "label")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)


func hide_scorecard() -> void:
	if _card != null:
		_card.queue_free()
		_card = null


func hide_tale_of_the_tape() -> void:
	if _tape != null:
		_tape.queue_free()
		_tape = null


func _process(delta: float) -> void:
	if _reply_text != "":
		_reply_in -= delta
		if _reply_in <= 0.0:
			_say(_reply_event, _reply_text, false)
			_reply_text = ""
			_last_comment_ms = Time.get_ticks_msec()
	if _banner_time > 0.0:
		_banner_time -= delta
		if _banner_time <= 0.4:
			_banner.modulate.a = clampf(_banner_time / 0.4, 0.0, 1.0)
	if _commentary_time > 0.0:
		_commentary_time -= delta
		if _commentary_time <= 0.5:
			_commentary.modulate.a = clampf(_commentary_time / 0.5, 0.0, 1.0)
