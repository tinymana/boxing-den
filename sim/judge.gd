class_name Judge
extends RefCounted
## One ringside judge. Each judge has its own random stream, its own idea of
## what matters, and misses some punches, so the three official cards are
## scored independently and can disagree.

var judge_name := ""
var official := true
var perception := 0.9
var weights: Dictionary = {}
var rng := RandomNumberGenerator.new()

## What this judge personally saw this round: [fighter 0, fighter 1].
var seen_clean := [0.0, 0.0]
var seen_damage := [0.0, 0.0]

## One [score_a, score_b] pair per completed round.
var cards: Array = []


func setup(source: Dictionary, seed_value: int) -> void:
	judge_name = str(source.get("name", "Judge"))
	official = bool(source.get("official", true))
	perception = float(source.get("perception", 0.9))
	weights = source.get("weights", {})
	rng.seed = seed_value


func notice_punch(attacker: int, is_power: bool, damage: float) -> void:
	if rng.randf() > perception:
		return
	seen_clean[attacker] += 1.0 if is_power else 0.6
	seen_damage[attacker] += damage


func _share(a: float, b: float) -> float:
	var total := a + b
	if total <= 0.0:
		return 0.5
	return a / total


## Scores the round under the 10-point must system and stores the card.
func score_round(stats_a: Dictionary, stats_b: Dictionary, downs_a: int, downs_b: int, cfg: SimConfig) -> Array:
	var shares := {
		"clean": _share(seen_clean[0], seen_clean[1]),
		"damage": _share(seen_damage[0], seen_damage[1]),
		"aggression": _share(
			float(stats_a["thrown"]) + float(stats_a["pressure_ticks"]) / 20.0,
			float(stats_b["thrown"]) + float(stats_b["pressure_ticks"]) / 20.0),
		"ring": _share(float(stats_a["centre_ticks"]), float(stats_b["centre_ticks"])),
		"defense": _share(
			float(stats_a["evaded"]) + float(stats_a["blocked"]),
			float(stats_b["evaded"]) + float(stats_b["blocked"])),
	}
	var edge := 0.0  # positive favours fighter A
	for key: String in shares:
		edge += float(weights.get(key, 0.0)) * (float(shares[key]) * 2.0 - 1.0)

	var a := 10
	var b := 10
	var even := cfg.flag("scoring", "allow_even_rounds", true) and absf(edge) < cfg.f("scoring", "even_threshold", 0.02)
	if not even:
		var dominant := cfg.flag("scoring", "allow_10_8_without_knockdown", true) and absf(edge) >= cfg.f("scoring", "dominant_threshold", 0.3)
		var margin := 2 if dominant else 1
		if edge >= 0.0:
			b -= margin
		else:
			a -= margin
	# Knockdowns: each one costs the fighter who went down a point.
	a -= downs_a
	b -= downs_b
	# 10-point must: the round winner always gets 10.
	var top := maxi(a, b)
	a += 10 - top
	b += 10 - top
	var floor_score := cfg.i("scoring", "min_round_score", 6)
	a = maxi(a, floor_score)
	b = maxi(b, floor_score)

	var card := [a, b]
	cards.append(card)
	seen_clean = [0.0, 0.0]
	seen_damage = [0.0, 0.0]
	return card


func total(fighter: int) -> int:
	var sum := 0
	for card: Array in cards:
		sum += int(card[fighter])
	return sum
