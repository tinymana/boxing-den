class_name Medical
extends RefCounted
## The ringside doctor's report after a fight: what each boxer is carrying out of the ring
## and how long he is medically suspended. Modelled on how athletic commissions really work
## (a knockout loss means a long mandatory lay-off, cuts need weeks to knit, hands break on
## skulls), with invented numbers tuned for the game: it is a game model, not medical advice.
## It uses its own random stream, so it never changes how a fight plays out.

static func report(f: FighterState, stopped: bool, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + 977 * (f.index + 1)
	var found: Array[Dictionary] = []
	var worst_cut := maxf(float(f.cut[0]), float(f.cut[1]))
	var worst_swelling := maxf(float(f.swelling[0]), float(f.swelling[1]))
	var power_landed := float(f.total_stats.get("power_landed", 0.0))

	# Head: the lay-off that protects a boxer from being hit again too soon.
	if stopped and f.knockdowns_total > 0:
		found.append({"injury": "Knocked out: concussion protocol", "detail": "Brain scan before he is cleared. No sparring for 45 days.", "days": 60})
	elif stopped:
		found.append({"injury": "Stopped on his feet: concussion check", "detail": "Mandatory rest and a neurological exam.", "days": 45})
	elif f.knockdowns_total >= 2 or f.head_damage > 70.0:
		found.append({"injury": "Heavy head trauma", "detail": "Put on the floor or badly hurt more than once. Precautionary suspension.", "days": 45})
	elif f.head_damage > 45.0:
		found.append({"injury": "Took sustained punishment to the head", "detail": "Rest before any contact work.", "days": 30})

	if worst_cut > 0.0:
		var stitches := maxi(2, int(roundf(worst_cut / 3.5)))
		found.append({"injury": "Cut over the eye, %d stitches" % stitches, "detail": "Scar tissue there will open more easily next time.", "days": 45 if worst_cut >= 22.0 else 30})
	if worst_swelling > 70.0:
		if rng.randf() < 0.25:
			found.append({"injury": "Orbital fracture", "detail": "The eye socket is broken. Surgery may be needed.", "days": 120})
		else:
			found.append({"injury": "Eye swollen shut", "detail": "Scan to rule out a fracture of the eye socket.", "days": 21})
	elif worst_swelling > 40.0:
		found.append({"injury": "Swelling round the eye", "detail": "Ice and rest.", "days": 10})
	if f.head_damage > 55.0 and rng.randf() < 0.18:
		found.append({"injury": "Broken nose", "detail": "Reset under anaesthetic.", "days": 30})

	# Body.
	if f.body_damage > 88.0 and rng.randf() < 0.4:
		found.append({"injury": "Cracked rib", "detail": "No body work in the gym until it heals.", "days": 42})
	elif f.body_damage > 60.0:
		found.append({"injury": "Bruised ribs", "detail": "Painful to breathe hard for a couple of weeks.", "days": 14})

	# Hands: the more hard shots he landed, the more chances to break one on a skull.
	var hand_risk := clampf(power_landed * 0.0035, 0.0, 0.3)
	var hand_roll := rng.randf()
	if hand_roll < hand_risk * 0.4:
		found.append({"injury": "Broken hand (boxer's fracture)", "detail": "In a cast. He cannot punch for two months.", "days": 70})
	elif hand_roll < hand_risk:
		found.append({"injury": "Bruised knuckles", "detail": "Light bag work only.", "days": 14})

	var days := 7       # everyone rests for a week after a fight
	for item in found:
		days = maxi(days, int(item["days"]))
	return {"injuries": found, "suspension_days": days}
