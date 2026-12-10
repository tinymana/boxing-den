class_name WeighIn
extends RefCounted
## The scales, the day before. Works out each boxer's division limit and what he
## weighs officially. Has its own random numbers (from the fight seed), so it never
## disturbs the fight simulation.
## NOTE: missing weight is shown and recorded but has no consequence in the fight yet.

const DIVISIONS := [[105, "Strawweight"], [108, "Light Flyweight"], [112, "Flyweight"], [115, "Super Flyweight"],
	[118, "Bantamweight"], [122, "Super Bantamweight"], [126, "Featherweight"], [130, "Super Featherweight"],
	[135, "Lightweight"], [140, "Super Lightweight"], [147, "Welterweight"], [154, "Super Welterweight"],
	[160, "Middleweight"], [168, "Super Middleweight"], [175, "Light Heavyweight"], [200, "Cruiserweight"]]
const MISS_CHANCE := 0.06


## The division two men meet in: the lightest one that holds the heavier of them.
static func division_for(a: FighterProfile, b: FighterProfile) -> Dictionary:
	var heavier := maxf(a.weight_kg, b.weight_kg) * 2.20462
	for entry: Array in DIVISIONS:
		if heavier <= float(entry[0]) + 0.5:
			return {"limit": float(entry[0]), "name": str(entry[1])}
	return {"limit": 0.0, "name": "Heavyweight"}        # no limit


## [{pounds, made, over}] for the two boxers.
static func weigh(a: FighterProfile, b: FighterProfile, seed_value: int) -> Dictionary:
	var division := division_for(a, b)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 7
	var readings: Array = []
	for who: FighterProfile in [a, b]:
		var natural := who.weight_kg * 2.20462
		var limit := float(division["limit"])
		var pounds := natural
		var made := true
		if limit > 0.0:
			if rng.randf() < MISS_CHANCE:
				pounds = limit + snappedf(rng.randf_range(0.5, 2.5), 0.25)
				made = false
			else:
				# A professional comes in on the limit or a shade under it.
				pounds = minf(limit, natural) - snappedf(rng.randf_range(0.0, 1.5), 0.25)
		else:
			pounds = snappedf(natural + rng.randf_range(-3.0, 4.0), 0.25)
		readings.append({"pounds": pounds, "made": made, "over": maxf(0.0, pounds - limit) if limit > 0.0 else 0.0})
	return {"division": division, "readings": readings}


static func pounds_text(pounds: float) -> String:
	var whole := int(floor(pounds))
	var part := pounds - float(whole)
	var fraction := "" if part < 0.1 else (" 1/4" if part < 0.4 else (" 1/2" if part < 0.6 else " 3/4"))
	return "%d%s LB" % [whole, fraction]
