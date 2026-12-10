class_name FighterGenerator
extends RefCounted
## Makes a new boxer from a seed: name, record, the 20 attributes, style, and a look built
## from one of the bodies plus skin tone, kit colours and build. The same seed always gives
## the same boxer. A fighter id of "gen:<seed>" loads one of these instead of a JSON file.

const FIRST := ["Dario", "Kofi", "Mateo", "Ilya", "Jun", "Andre", "Tomas", "Rafael", "Emeka", "Viktor", "Hiro", "Luca", "Samir", "Dmitri", "Kwame", "Joaquin", "Nikolai", "Tariq", "Enzo", "Malik", "Soren", "Diego", "Anton", "Ezra", "Bao", "Cyrus", "Idris", "Marek", "Otis", "Renzo"]
const LAST := ["Okafor", "Varga", "Castellan", "Marsh", "Tanabe", "Rourke", "Santoro", "Adeyemi", "Kovalenko", "Draper", "Halloran", "Mbeki", "Reyes", "Lindqvist", "Sato", "Whitlock", "Zamora", "Petrenko", "Achebe", "Doyle", "Moreau", "Ibarra", "Stone", "Nakata", "Brandt", "Okoro", "Salazar", "Thorne", "Vasko", "Qureshi"]
const NICK := ["Iron", "The Hammer", "Night Train", "Quicksilver", "The Butcher", "Stone Hands", "The Professor", "Wildfire", "Kid Thunder", "The Ghost", "Bad News", "The Viper", "Sugar", "The Anvil", "Lights Out", "El Toro", "The Machine", "Razor", "The Matador", "Big Country", "Hurricane", "The Technician", "Smoke", "The Hawk"]
const HOMES := ["Port Calder", "Ironhaven", "Saint Marrow", "Redwater", "Cinder Bay", "Halloway", "Brixmoor", "Puerto Sol", "Kessel", "Northgate"]
const KIT := ["#16161a", "#6e1414", "#0e2a6b", "#e8e2d0", "#0f4a2a", "#b08d3c", "#4a1466", "#c2410c", "#1f6f78", "#7a7a80", "#a11d5a", "#102a43"]
const DIAMOND_CHANCE := 0.04
const GIFTS := ["punch_power", "hand_speed", "chin", "reflexes", "heart", "stamina"]
const ATTRIBUTES := ["punch_power", "hand_speed", "accuracy", "combination", "footwork", "balance", "reflexes", "defense", "chin", "body_durability", "stamina", "recovery", "ring_intelligence", "discipline", "aggression", "composure", "confidence", "heart", "coachability", "adaptability"]
## What each style leans on (added to the base rating).
const LEAN := {
	"out_boxer": {"footwork": 10, "accuracy": 8, "reflexes": 8, "defense": 8, "ring_intelligence": 8, "discipline": 6, "punch_power": -8, "aggression": -12, "chin": -4},
	"swarmer": {"aggression": 14, "stamina": 10, "punch_power": 6, "combination": 8, "chin": 8, "heart": 8, "body_durability": 6, "defense": -8, "footwork": -4, "discipline": -6},
}


static func make(seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 13
	var bodies: Dictionary = SimConfig.load_json("res://data/boxer_models.json")
	var body_ids := bodies.keys()
	body_ids.sort()
	var body_id: String = body_ids[rng.randi() % body_ids.size()]
	var body: Dictionary = bodies[body_id]
	var styles := LEAN.keys()
	var style: String = styles[rng.randi() % styles.size()]

	var base := rng.randf_range(54.0, 78.0)          # overall level of the boxer
	# Rarity. Most boxers are what they look like. About one in twenty-five is a diamond
	# in the rough: raw and unproven today, with one gift already there and a ceiling far
	# above his record. A career scout has to spot him; the numbers alone undersell him.
	var roll := rng.randf()
	var rarity := "journeyman"
	var potential := clampf(base + rng.randf_range(2.0, 12.0), 50.0, 90.0)
	var gift := ""
	if roll < DIAMOND_CHANCE:
		rarity = "diamond"
		base = rng.randf_range(48.0, 57.0)
		potential = rng.randf_range(90.0, 97.0)
		gift = GIFTS[rng.randi() % GIFTS.size()]
	elif roll < DIAMOND_CHANCE + 0.14:
		rarity = "prospect"
		potential = clampf(base + rng.randf_range(12.0, 20.0), 70.0, 92.0)
	var attributes := {}
	for key: String in ATTRIBUTES:
		var value := base + rng.randfn(0.0, 6.0) + float((LEAN[style] as Dictionary).get(key, 0))
		attributes[key] = int(clampf(roundf(value), 35.0, 96.0))
	if gift != "":
		attributes[gift] = rng.randi_range(88, 95)
		attributes["coachability"] = maxi(int(attributes["coachability"]), rng.randi_range(72, 90))

	var height := rng.randf_range(168.0, 193.0)
	var fights := rng.randi_range(6, 32) if rarity != "diamond" else rng.randi_range(2, 9)
	var win_rate := clampf(0.45 + (base - 54.0) / 60.0 + rng.randf_range(-0.08, 0.08), 0.35, 0.97)
	var wins := int(roundf(float(fights) * win_rate))
	var draws := rng.randi_range(0, 2) if fights - wins > 2 else 0
	var power := float(attributes["punch_power"])

	# The look: a body, its skin tone pushed lighter or darker, two kit colours, a build.
	var tone := Color(str(body.get("skin", "#b98562")))
	var shift := rng.randf_range(0.72, 1.18)
	tone = Color(clampf(tone.r * shift, 0.0, 1.0), clampf(tone.g * shift, 0.0, 1.0), clampf(tone.b * shift, 0.0, 1.0))
	var trunks: String = KIT[rng.randi() % KIT.size()]
	var gloves: String = KIT[rng.randi() % KIT.size()]
	var boots: String = [trunks, "#16161a", "#e8e2d0"][rng.randi() % 3]

	return {
		"id": "gen:%d" % seed_value,
		"first_name": FIRST[rng.randi() % FIRST.size()],
		"last_name": LAST[rng.randi() % LAST.size()],
		"nickname": NICK[rng.randi() % NICK.size()],
		"nationality": "Fictional — " + HOMES[rng.randi() % HOMES.size()],
		"age": rng.randi_range(20, 36),
		"height_cm": roundf(height),
		"weight_kg": 72.5,
		"reach_cm": roundf(height + rng.randf_range(-4.0, 9.0)),
		"stance": "orthodox",
		"style": style,
		"personality": "fiery" if rng.randf() < 0.5 else "calm",
		"record": {"wins": wins, "losses": fights - wins - draws, "draws": draws, "kos": int(roundf(float(wins) * clampf((power - 35.0) / 70.0, 0.15, 0.9)))},
		"appearance": {"model": body_id, "skin": "#" + tone.to_html(false), "trunks": trunks, "gloves": gloves, "boots": boots, "build": snappedf(rng.randf_range(0.94, 1.08), 0.01), "scars": InjuryRecord.veteran_scars(fights, seed_value)},
		"attributes": attributes,
		# For the career mode: how good he can become (0-100) and how rare he is. `gift` is
		# the one attribute a diamond already has at an elite level.
		"potential": int(roundf(potential)),
		"rarity": rarity,
		"gift": gift,
	}
