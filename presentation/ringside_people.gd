class_name RingsidePeople
extends Node3D
## Everyone on the floor who is not a boxer or the referee: ring-card girls, each boxer's
## entourage, officials, security, a standing front row, photographers and camera crews.
## The walking people are PersonRig bodies; photographers and camera operators are the
## supplied posed models and do not move. Presentation only.

const FLOOR := -1.17
const RING_GIRLS := ["crimson_t", "lady_stroll", "hikj"]
const ENTOURAGE := [["trainer", "man_tracksuit", "tuxedo"], ["man_red_tracksuit", "man_blue_tee", "t_upper"]]
const OFFICIALS := [["woman_arms_a", Vector3(-6.3, 0, 1.4)], ["woman_arms_b", Vector3(3.7, 0, 6.2)], ["poise_pro", Vector3(6.4, 0, -2.2)],
	["security", Vector3(-2.9, 0, -6.6)], ["police", Vector3(2.9, 0, -6.6)]]
const FRONT_ROW := [["man_t", Vector3(-6.6, 0, 5.2)], ["man_tank", Vector3(-5.6, 0, 6.5)], ["pro_t", Vector3(6.6, 0, 5.4)], ["elegant_t", Vector3(5.5, 0, 6.6)],
	["studio_t", Vector3(-6.7, 0, -4.6)], ["woman_t", Vector3(6.7, 0, -4.8)], ["poised", Vector3(-4.4, 0, 6.8)], ["selfie", Vector3(4.6, 0, -6.6)]]
## Posed models: [name, where, height in metres].
const PHOTOGRAPHERS := [["photog_crouch", Vector3(-2.2, 0, 4.3), 1.25], ["photog_focus", Vector3(4.3, 0, -2.4), 1.75], ["photog_motion", Vector3(-4.3, 0, 2.2), 1.75], ["photog_duo", Vector3(3.0, 0, -4.3), 1.78]]
const OTHERS := [["phone_man", Vector3(6.2, 0, 2.6), 1.3], ["corporate", Vector3(-6.2, 0, -2.6), 1.8], ["gaffer", Vector3(-2.8, 0, -8.6), 1.78], ["bodyguard", Vector3(2.7, 0, -8.6), 1.85]]

var _girls: Array[PersonRig] = []
var _teams: Array = [[], []]              # the three people behind each boxer
var _crowd: Array[PersonRig] = []         # front row and officials
var _flashes: Array[OmniLight3D] = []
var _flash_time := 0.0
var _card_girl: PersonRig
var _cheering := false
var _scuffle := 0.0
var _scuffle_home: Array = []          # [person, where he stood, which way he faced]


func setup() -> void:
	for n in RING_GIRLS.size():
		var girl := _person(str(RING_GIRLS[n]), 1.72)
		if girl != null:
			girl.stand_at(_girl_spot(n), Vector3(1, 0, -0.4))
			_girls.append(girl)
	for side in 2:
		for n in 3:
			var member := _person(str(ENTOURAGE[side][n]), 1.78 if n > 0 else 1.74)
			if member != null:
				member.visible = false
				(_teams[side] as Array).append(member)
	for entry: Array in OFFICIALS + FRONT_ROW:
		var who := _person(str(entry[0]), 1.7 + 0.08 * float(entry[0].hash() % 3))
		if who != null:
			var at: Vector3 = entry[1]
			who.stand_at(Vector3(at.x, FLOOR, at.z), -at)
			if entry in FRONT_ROW:
				_crowd.append(who)
	for entry: Array in PHOTOGRAPHERS + OTHERS:
		var at: Vector3 = entry[1]
		RingBuilder._prop(self, str(entry[0]), Vector3(at.x, FLOOR, at.z), float(entry[2]), -at)
		if entry in PHOTOGRAPHERS:
			var flash := OmniLight3D.new()
			flash.position = Vector3(at.x, FLOOR + float(entry[2]) * 0.85, at.z) - at.normalized() * 0.3
			flash.omni_range = 9.0
			flash.light_energy = 0.0
			flash.light_color = Color(0.9, 0.95, 1.0)
			flash.shadow_enabled = false
			add_child(flash)
			_flashes.append(flash)
	# Camera crews on their platforms in the stands.
	for crew: Array in [["cam_op_large", Vector3(1.5, 1.0, 12.9), 1.85], ["cam_op_tv", Vector3(-12.6, 1.0, 1.4), 1.85], ["cine_camera", Vector3(12.6, 1.0, 1.4), 1.6]]:
		var stand: Vector3 = crew[1]
		var deck := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(2.4, 2.2, 2.0)
		deck.mesh = box
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.03, 0.03, 0.035)
		deck.material_override = dark
		deck.position = Vector3(stand.x, stand.y - 1.1, stand.z)
		add_child(deck)
		RingBuilder._prop(self, str(crew[0]), stand, float(crew[2]), -stand)


func _person(id: String, height: float) -> PersonRig:
	var person := PersonRig.new()
	add_child(person)
	if not person.setup(id, height):
		person.queue_free()
		return null
	return person


func _girl_spot(n: int) -> Vector3:
	return Vector3(-6.3, FLOOR, 2.9 + 0.9 * float(n))


## A boxer leaves the tunnel: his people fall in behind him and walk him to the ring.
func walk_out(boxer: int, start: Vector3, end: Vector3, seconds: float) -> void:
	var team: Array = _teams[boxer]
	var along := (end - start).normalized()
	var side := Vector3(along.z, 0, -along.x)
	for n in team.size():
		var member := team[n] as PersonRig
		var offset := -along * (1.3 + 0.9 * float(n)) + side * (0.55 if n % 2 == 0 else -0.55)
		member.visible = true
		member.walk_speed = start.distance_to(end) / maxf(seconds, 0.5)
		member.stand_at(start + offset, along)
		member.walk_path([end + offset * 0.8 + Vector3(0, 0, 0.0)] as Array[Vector3])


## The boxer is in the ring: his people go round to the floor below his corner.
func settle(boxer: int, corner: Vector3) -> void:
	var team: Array = _teams[boxer]
	var out := Vector3(signf(corner.x), 0, signf(corner.z))
	for n in team.size():
		var member := team[n] as PersonRig
		member.walk_speed = 1.5
		var spot := Vector3(corner.x + out.x * (1.9 + 0.5 * float(n % 2)), FLOOR, corner.z + out.z * (1.3 + 0.8 * float(n)))
		spot.x = clampf(spot.x, -6.8, 6.8)
		spot.z = clampf(spot.z, -6.8, 6.8)
		# round the outside of the ring, not through it
		var via := Vector3(signf(corner.x) * 5.2, FLOOR, -5.4)
		member.walk_path([via, spot] as Array[Vector3])


## Between rounds: one of the ring-card girls walks a lap of the ring with the next round's number.
func round_card(next_round: int, scheduled_rounds: int) -> void:
	if _girls.is_empty() or next_round > scheduled_rounds:
		return
	_card_girl = _girls[next_round % _girls.size()]
	_card_girl.show_card(next_round, scheduled_rounds)
	_card_girl.walk_speed = 1.0
	var lap: Array[Vector3] = [Vector3(-1.9, 0, 1.9), Vector3(1.9, 0, 1.9), Vector3(1.9, 0, -1.9), Vector3(-1.9, 0, -1.9)]
	_card_girl.stand_at(lap[3], Vector3(0, 0, 1))
	_card_girl.walk_path(lap, true)


func clear_card() -> void:
	if _card_girl == null:
		return
	_card_girl.show_card(0)
	_card_girl.stand_at(_girl_spot(_girls.find(_card_girl)), Vector3(1, 0, -0.4))
	_card_girl = null


## The standing front row cheers when the house is up.
func excite(level: float) -> void:
	var cheer := level > 0.75
	if cheer == _cheering:
		return
	_cheering = cheer
	var cheers := ["stand_cheer", "clap", "fist_pump", "cheer_2"]
	for n in _crowd.size():
		_crowd[n].stand_at(_crowd[n]._pos, _crowd[n]._facing, str(cheers[n % cheers.size()]) if cheer else "idle")
	if _scuffle <= 0.0:
		for team: Array in _teams:
			for n in team.size():
				var member := team[n] as PersonRig
				if member.visible and not member.is_walking():
					member.stand_at(member._pos, member._facing, ("clap" if n % 2 == 0 else "fist_pump") if cheer else "idle")


## A close fight: the two camps meet on the floor in front of the ring and have words
## (shouting and pointing; nobody throws anything). After `seconds` they go back.
func scuffle(seconds: float) -> void:
	_scuffle = seconds
	for side in 2:
		var team: Array = _teams[side]
		var sx := -1.0 if side == 0 else 1.0
		for n in team.size():
			var member := team[n] as PersonRig
			if not member.visible:
				continue
			_scuffle_home.append([member, member._pos, member._facing])
			member.walk_speed = 2.2
			member.walk_path([Vector3(sx * 5.0, FLOOR, 5.3), Vector3(sx * (0.55 + 0.7 * float(n)), FLOOR, 5.3 + 0.5 * float(n % 2))] as Array[Vector3])


## Photographers' flashes, for a few seconds after a big moment.
func flash(seconds: float) -> void:
	_flash_time = maxf(_flash_time, seconds)


func _process(delta: float) -> void:
	if _scuffle > 0.0:
		_scuffle -= delta
		for entry: Array in _scuffle_home:
			var member := entry[0] as PersonRig
			if not member.is_walking():
				# Face the other camp and let them have it.
				member.stand_at(member._pos, Vector3(-signf(member._pos.x), 0, 0), "rally" if int(member._pos.z * 10.0) % 2 == 0 else "fist_pump")
		if _scuffle <= 0.0:
			for entry: Array in _scuffle_home:
				var member := entry[0] as PersonRig
				member._still_clip = "idle"
				member.walk_speed = 1.4
				member.walk_path([Vector3(signf((entry[1] as Vector3).x) * 5.0, FLOOR, 5.3), entry[1]] as Array[Vector3])
			_scuffle_home.clear()
	_flash_time = maxf(0.0, _flash_time - delta)
	for light in _flashes:
		light.light_energy = maxf(0.0, light.light_energy - delta * 60.0)
		if _flash_time > 0.0 and randf() < delta * 3.0:
			light.light_energy = 9.0
