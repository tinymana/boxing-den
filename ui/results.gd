extends Control
## Fight result: winner and method, every judge's card round by round, and
## the punch statistics.

func _ready() -> void:
	Music.play("result")
	var result := Game.last_result
	var names := Game.last_names
	var backdrop := ColorRect.new()
	backdrop.color = Color.BLACK
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 110.0
	column.offset_right = -110.0
	column.offset_top = 60.0
	column.offset_bottom = -50.0
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	if result.is_empty() or names.size() < 2:
		column.add_child(UIKit.label("NO FIGHT TO SHOW", 80, Color.WHITE, "display"))
		_buttons(column)
		return

	var winner := int(result["winner"])
	var method := str(result["method"])
	var detail := str(result["detail"])
	var headline := "DRAW" if winner < 0 else "%s WINS" % str(names[winner]).to_upper()
	column.add_child(UIKit.label("OFFICIAL RESULT", 28, UIKit.GOLD, "label"))
	column.add_child(UIKit.label(headline, 120, Color.WHITE, "display"))
	column.add_child(UIKit.label(_method_text(method, detail, int(result["round"]), float(result["time"])), 40, UIKit.GOLD_HI, "display_light"))

	var tables := HBoxContainer.new()
	tables.add_theme_constant_override("separation", 80)
	column.add_child(tables)

	# Scorecards.
	var cards := VBoxContainer.new()
	cards.add_theme_constant_override("separation", 6)
	tables.add_child(cards)
	cards.add_child(UIKit.label("SCORECARDS", 34, Color.WHITE, "display"))
	cards.add_child(UIKit.label("%s  –  %s" % [str(names[0]), str(names[1])], 22, UIKit.MUTE, "body"))
	for card: Dictionary in result["scorecards"]:
		var rounds: Array = card["rounds"]
		var parts: Array[String] = []
		for round_card: Array in rounds:
			parts.append("%d-%d" % [int(round_card[0]), int(round_card[1])])
		var totals: Array = card["totals"]
		var line := "%s:   %s" % [str(card["judge"]), "   ".join(parts) if not parts.is_empty() else "no completed rounds"]
		if not parts.is_empty():
			line += "     TOTAL %d-%d" % [int(totals[0]), int(totals[1])]
		if not bool(card["official"]):
			line += "   (unofficial)"
		cards.add_child(UIKit.label(line, 28, UIKit.CANVAS if bool(card["official"]) else UIKit.MUTE, "label"))
	if method in ["KO", "TKO"]:
		cards.add_child(UIKit.label("Cards show completed rounds only; the fight did not go the distance.", 20, UIKit.MUTE, "body"))

	# Punch statistics.
	var stats := GridContainer.new()
	stats.columns = 3
	stats.add_theme_constant_override("h_separation", 40)
	stats.add_theme_constant_override("v_separation", 4)
	tables.add_child(stats)
	var a: Dictionary = result["stats"][0]
	var b: Dictionary = result["stats"][1]
	var downs: Array = result["knockdowns_suffered"]
	var rows := [
		[str(names[0]).to_upper(), "PUNCH STATS", str(names[1]).to_upper()],
		[_pair(a, "landed", "thrown"), "Total punches", _pair(b, "landed", "thrown")],
		[_pair(a, "jabs_landed", "jabs_thrown"), "Jabs", _pair(b, "jabs_landed", "jabs_thrown")],
		[_pair(a, "power_landed", "power_thrown"), "Power punches", _pair(b, "power_landed", "power_thrown")],
		[str(int(a["body_landed"])), "Body punches landed", str(int(b["body_landed"]))],
		[str(int(downs[1])), "Knockdowns scored", str(int(downs[0]))],
	]
	for n in rows.size():
		var row: Array = rows[n]
		var head := n == 0
		var left := UIKit.label(str(row[0]), 30 if head else 28, Color.WHITE, "display_light" if head else "label")
		var mid := UIKit.label(str(row[1]), 22, UIKit.GOLD, "label")
		var right := UIKit.label(str(row[2]), 30 if head else 28, Color.WHITE, "display_light" if head else "label")
		mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stats.add_child(left)
		stats.add_child(mid)
		stats.add_child(right)

	# The doctor's report: what each boxer takes home, and how long he is suspended.
	var medical: Array = result.get("medical", [])
	if medical.size() == 2:
		var reports := HBoxContainer.new()
		reports.add_theme_constant_override("separation", 70)
		column.add_child(reports)
		for side in 2:
			var report: Dictionary = medical[side]
			var block := VBoxContainer.new()
			block.add_theme_constant_override("separation", 2)
			block.custom_minimum_size = Vector2(760, 0)
			reports.add_child(block)
			block.add_child(UIKit.label("MEDICAL: %s" % str(names[side]).to_upper(), 28, Color.WHITE, "display_light"))
			var injuries: Array = report["injuries"]
			if injuries.is_empty():
				block.add_child(UIKit.label("Nothing beyond bumps and bruises.", 22, UIKit.CANVAS, "body"))
			for item: Dictionary in injuries:
				block.add_child(UIKit.label("%s  (%d days)" % [str(item["injury"]), int(item["days"])], 24, UIKit.GOLD_HI, "label"))
				block.add_child(UIKit.label(str(item["detail"]), 19, UIKit.MUTE, "body"))
			block.add_child(UIKit.label("Medical suspension: %d days" % int(report["suspension_days"]), 24, Color.WHITE, "label"))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	column.add_child(UIKit.label("Fight seed %d. The same seed and the same corner work replay the same fight." % int(result["seed"]), 20, UIKit.MUTE, "body"))
	_buttons(column)


func _pair(stats: Dictionary, landed: String, thrown: String) -> String:
	var l := int(stats[landed])
	var t := int(stats[thrown])
	return "%d of %d (%d%%)" % [l, t, int(round(100.0 * float(l) / maxf(float(t), 1.0)))]


func _method_text(method: String, detail: String, round_number: int, time: float) -> String:
	var clock := "%d:%02d" % [int(time) / 60, int(time) % 60]
	match method:
		"KO":
			return "Knockout, round %d, %s" % [round_number, clock]
		"TKO":
			var why := {"doctor": "doctor's stoppage", "corner": "corner retirement", "referee": "referee's stoppage"}
			var at := "between rounds" if time <= 0.05 or (detail == "doctor" and time >= 179.9) else clock
			return "Technical knockout (%s), round %d, %s" % [str(why.get(detail, detail)), round_number, at]
		"UD":
			return "Unanimous decision"
		"SD":
			return "Split decision"
		"MD":
			return "Majority decision"
	return "The judges could not separate them"


func _buttons(column: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	column.add_child(row)
	var again := UIKit.button("FIGHT AGAIN", 30, true)
	again.pressed.connect(func() -> void:
		Game.new_seed()
		Game.goto("res://presentation/fight.tscn"))
	row.add_child(again)
	var menu := UIKit.button("MAIN MENU", 30, false)
	menu.pressed.connect(func() -> void: Game.goto("res://ui/main_menu.tscn"))
	row.add_child(menu)
	again.grab_focus()
