extends Node3D
## The 3D fight. Owns a FightSim and shows what it decides: it steps the
## simulation at playback speed, turns events into rig animation, camera cuts,
## HUD and commentary, and hands control to the corner between rounds.
## Nothing here changes a fight except through the corner API.

enum State { INTRO, FIGHT, BELL, CORNER, FINISH, REPLAY }

const RESULTS_SCENE := "res://ui/results.tscn"

var sim: FightSim
var rigs: Array[FighterRig] = []
var hud: FightHud
var camera: BroadcastCamera
var corner: CornerMode
var referee: RefereeRig
var state: State = State.INTRO
var speed := 1.0

var _accumulator := 0.0
var _timer := 0.0
var _slow_motion := 0.0
var _stools: Array[Node3D] = []
var _stool_spots: Array[Vector3] = []
var _condition_timer := 0.0
var _player := 0
var _dev_camera := false
var _dev_time := 0.0
var _dev_stage := 0
# Slow-motion replay of the last knockdown.
const REPLAY_BEFORE := 2.2
const REPLAY_AFTER := 1.5
const REPLAY_SPEED := 0.4
var _clock := 0.0
const SCORECARD_SECONDS := 7.0    # how long the cards stay up after a round
const INTRO_TITLES := 3.8         # opening titles
const INTRO_TAPE := 8.2           # matchup card until here, then the tale of the tape
const INTRO_FIRST := 12.5          # close-up of the first boxer
const INTRO_SECOND := 18.0
const AISLE_START := Vector3(0, -1.17, -11.6)     # tunnel mouth
const AISLE_END := Vector3(0, -1.17, -5.4)        # foot of the ring steps
const INTRO_WALK := 23.5           # both leave their corners
var _intro_time := 0.0
var _crowd: ShaderMaterial
var _sfx: SfxPlayer
var _announcer: Node3D
var people: RingsidePeople
var _crowd_heat := 0.0            # 0..1, how worked up the house is
var _knock_time := -1.0           # when the knockdown waiting to be replayed happened
var _replay_due := false
var _replay_at := 0.0
var _replay_end := 0.0
var _after_replay := State.FIGHT
const BLOOD_SPURT := "res://addons/blood_vfx/effects/stab_spurt.tscn"


var _arriving: Array = []       # per boxer: unhealed marks from earlier fights
var _scars: Array = []          # per boxer: permanent scars
var _recorded := false
var _bell_time := 0.0
var _stains: Array = []
var _stain_texture: ImageTexture
var _stain_material: StandardMaterial3D
var _drip_wait: Array[float] = [0.5, 0.5]
var _ceremony := 0.0            # seconds since the fight ended
var _announce_at := 14.0
var _reveal_at := 19.0
var _revealed := false
var _scuffle_due := false

func _ready() -> void:
	_player = Game.player_index
	if Game.fight_seed == 0:
		Game.new_seed()
	sim = FightSetup.create(Game.fighter_ids[0], Game.fighter_ids[1], Game.fight_seed, Game.rounds)
	speed = float(Game.arg("speed", "1"))

	var half := sim.cfg.f("fight", "ring_half_size", 2.9)
	var ring := RingBuilder.build(self, half, Game.has_arg("lowfx"))
	var seat := half - 0.55
	_stool_spots = [Vector3(-seat, 0, -seat), Vector3(seat, 0, seat)]
	for n in 2:
		var stool := RingBuilder.stool(self, _stool_spots[n])
		stool.visible = false
		_stools.append(stool)
		var rig := FighterRig.new()
		add_child(rig)
		rig.setup(sim.fighters[n].profile)
		rig.set_injury_look(Game.fight_seed * 2 + n, hash(str(Game.fighter_ids[n])))
		var past := BoxerHistory.arriving(str(Game.fighter_ids[n]))
		_arriving.append(past)
		var scars: Dictionary = (sim.fighters[n].profile.appearance.get("scars", {}) as Dictionary).duplicate()
		for place: String in (past.get("scars", {}) as Dictionary):
			scars[place] = maxi(int(scars.get(place, 0)), int(past["scars"][place]))
		_scars.append(scars)
		rigs.append(rig)
	rigs[0].opponent = rigs[1]
	rigs[1].opponent = rigs[0]
	var offset := sim.cfg.f("fight", "start_offset", 1.3)
	rigs[0].snap_to(Vector3(-offset, 0, 0), Vector3(offset, 0, 0))
	rigs[1].snap_to(Vector3(offset, 0, 0), Vector3(-offset, 0, 0))

	referee = RefereeRig.new()
	referee.ring_half = half
	add_child(referee)
	referee.boxers = rigs

	camera = BroadcastCamera.new()
	add_child(camera)
	camera.subjects = rigs
	camera.current = true
	camera.rope_at = float(ring["rope_at"])
	camera.cut_to(BroadcastCamera.Shot.MAIN)
	if Game.has_arg("shot"):
		# Developer view: lock one broadcast camera (0 main, 1 ringside, 2 high, 3 overhead, 4 post, 5 close-up).
		camera.select(int(Game.arg("shot")))
		_dev_camera = true
	if Game.has_arg("cam"):
		# Developer view: a fixed camera for checking the rigs.
		camera.director = false
		var parts := Game.arg("cam").split(",")
		if parts.size() >= 6:
			camera.fixed_view(Vector3(float(parts[0]), float(parts[1]), float(parts[2])), Vector3(float(parts[3]), float(parts[4]), float(parts[5])), 40.0)
		else:
			camera.ringside_radius = float(parts[0])
			camera.cut_to(BroadcastCamera.Shot.ORBIT, 99999.0)
		_dev_camera = true

	hud = FightHud.new()
	add_child(hud)
	hud.set_names(sim.fighters[0].profile, sim.fighters[1].profile)
	add_child(CommentaryVoice.new())
	_sfx = SfxPlayer.new()
	add_child(_sfx)
	corner = CornerMode.new()
	add_child(corner)
	corner.finished.connect(_on_corner_finished)

	Game.last_names = [sim.fighters[0].profile.display_name(), sim.fighters[1].profile.display_name()]

	# Developer shortcuts: jump straight to a corner break or to the result.
	var phase := Game.arg("phase", "")
	if phase == "corner" or phase == "result":
		sim.keep_events = false
		sim.start_fight()
		while not sim.is_finished():
			if sim.phase == FightSim.Phase.BREAK:
				if phase == "corner":
					break
				for f in sim.fighters:
					CornerEffects.cpu_corner(f, sim.fighters[1 - f.index], sim.cfg)
				sim.start_next_round()
			else:
				sim.step()
		sim.keep_events = true
		hud.update_from(sim, speed)
		if sim.is_finished():
			_finish_fight()
		else:
			_enter_corner()
		return

	_crowd = ring.get("crowd_material") as ShaderMaterial
	_announcer = ring.get("announcer") as Node3D
	if not Game.has_arg("nopeople"):
		people = RingsidePeople.new()
		add_child(people)
		people.setup()
	if Game.has_arg("skip-intro"):
		_intro_time = INTRO_WALK - 0.001
	else:
		# The boxers are still in the tunnel while the tale of the tape is shown.
		for n in 2:
			rigs[n].snap_to(_stool_spots[n] * 0.9, Vector3.ZERO)
			rigs[n].visible = false
		camera.director = false
		camera.cut_to(BroadcastCamera.Shot.HIGH, 99999.0)
		_crowd_heat = 0.7
		hud.comment("intro", "", "", 0, true)
		hud.opening_titles(INTRO_TITLES)
		Music.play("intro")
		referee.park_at = Vector3(0, 0, -1.2)


func _process(delta: float) -> void:
	_clock += delta
	if _announcer != null:
		_announcer.visible = state == State.FINISH or (state == State.INTRO and _intro_time < INTRO_WALK)
	_crowd_heat = maxf(0.0, _crowd_heat - delta * 0.12)
	if Game.has_arg("heat"):
		_crowd_heat = float(Game.arg("heat"))          # developer check: hold the crowd at one level
	if _crowd != null:
		_crowd.set_shader_parameter("excite", clampf(_crowd_heat, 0.0, 1.0))
		for other: ShaderMaterial in _crowd.get_meta("others", []):
			other.set_shader_parameter("excite", clampf(_crowd_heat, 0.0, 1.0))
	if _sfx != null:
		_sfx.crowd_level = _crowd_heat
	if people != null:
		people.excite(_crowd_heat)
	for rig in rigs:
		rig.clock = _clock
		rig.recording = state == State.FIGHT
	referee.clock = _clock
	referee.view_from = camera.global_position
	referee.recording = state == State.FIGHT
	match state:
		State.REPLAY:
			_replay_at += delta * REPLAY_SPEED
			for rig in rigs:
				rig.show_replay(_replay_at)
			referee.show_replay(_replay_at)
			if _replay_at >= _replay_end or Input.is_action_just_pressed("ui_accept"):
				_end_replay()
		State.INTRO:
			_run_intro(delta)
		State.FIGHT:
			_run_fight(delta)
		State.BELL:
			var before_card := _timer
			_timer -= delta
			# The bell: the referee steps in between them, and each man turns and walks
			# back to his own corner.
			referee.park_at = (rigs[0].target_pos + rigs[1].target_pos) * 0.5 if _bell_time < 1.6 else null
			_bell_time += delta
			for n in 2:
				var rig := rigs[n]
				if _bell_time < 0.9 or rig.mode == FighterRig.Mode.DOWN:
					continue
				var home := _stool_spots[n] * 0.86
				var to_home := home - rig.target_pos
				if to_home.length() > 0.08:
					if rig.mode != FighterRig.Mode.SHOW or rig._show_clip != "walk":
						rig.perform("walk")
					var step := to_home.limit_length(1.15 * delta)
					rig.snap_to(rig.target_pos + step, rig.target_pos + step * 40.0)
				elif rig._show_clip != "stand":
					rig.perform("stand")
					rig.snap_to(home, Vector3.ZERO)
			if before_card > SCORECARD_SECONDS and _timer <= SCORECARD_SECONDS:
				hud.show_scorecard(sim.fighters[0].profile, sim.fighters[1].profile, sim.judges, sim.round_number)
			if _timer <= 0.0 or (_timer <= SCORECARD_SECONDS - 0.5 and Input.is_action_just_pressed("ui_accept")) or (Game.auto_corner and _timer <= SCORECARD_SECONDS - 2.5):
				hud.hide_scorecard()
				_enter_corner()
		State.CORNER:
			_push_conditions()          # the cutman's work shows as he does it
			if Game.auto_corner:
				_timer -= delta
				if _timer <= 0.0:
					_on_corner_finished(false)
		State.FINISH:
			_run_ceremony(delta)
			_timer -= delta
			if Input.is_action_just_pressed("ui_accept") and not _revealed:
				_ceremony = maxf(_ceremony, _announce_at - 0.05)       # skip the build-up, not the verdict
			elif _timer <= 0.0 or (_revealed and _ceremony > _reveal_at + 1.0 and Input.is_action_just_pressed("ui_accept")):
				Game.last_result = sim.result
				_record_injuries()
				Game.goto(RESULTS_SCENE)
	if Game.has_arg("footstats") and Engine.get_process_frames() % 300 == 0:
		for rig in rigs:
			print("FOOT slide %.2f m over %.1f s planted = %.3f m/s" % [rig.foot_slide, rig.foot_planted_time, rig.foot_slide / maxf(rig.foot_planted_time, 0.01)])
	# Developer check: hold a clinch for three seconds at the given time.
	if Game.has_arg("clinch"):
		_dev_time += delta
		var clinch_at := float(Game.arg("clinch"))
		var held := _dev_time >= clinch_at and _dev_time < clinch_at + 3.0
		if held != referee.breaking:
			referee.breaking = held
			if not held:
				referee.break_signal()
			for rig in rigs:
				rig.mode = FighterRig.Mode.CLINCH if held else FighterRig.Mode.STANCE
	# Developer check: force the knockdown and get-up animation without the simulation.
	if Game.has_arg("knock"):
		_dev_time += delta
		if _dev_stage == 1 and int(_dev_time * 1.0) != int((_dev_time - delta) * 1.0):
			referee.count_beat()
		var at := float(Game.arg("knock"))
		if _dev_stage == 0 and _dev_time >= at:
			_dev_stage = 1
			rigs[0].knock_down()
			referee.counting_over = 0
		elif _dev_stage == 1 and _dev_time >= at + 4.0:
			_dev_stage = 2
			rigs[0].get_up()
			referee.counting_over = -1
			if Game.has_arg("replay"):
				_knock_time = _clock - 4.0
				_start_replay(State.FIGHT)
		elif _dev_stage == 2 and _dev_time >= at + 8.0:
			_dev_stage = 3
			referee.wave_off()
	if state == State.FIGHT or state == State.CORNER:
		_drip_blood(delta)
	_condition_timer -= delta
	if _condition_timer <= 0.0:
		_condition_timer = 0.4
		_push_conditions()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_BRACKETRIGHT:
			speed = minf(speed * 2.0, 16.0)
		KEY_BRACKETLEFT:
			speed = maxf(speed * 0.5, 0.5)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			if state == State.FIGHT:
				hud.camera_tag("CAM %d  %s" % [event.keycode - KEY_0, camera.select(event.keycode - KEY_1)])
		KEY_0, KEY_C:
			if state == State.FIGHT:
				camera.director = true
				camera.cut_to(BroadcastCamera.Shot.MAIN)
				hud.camera_tag("")
		KEY_ESCAPE:
			Game.goto("res://ui/main_menu.tscn")


func _run_fight(delta: float) -> void:
	var rate := speed
	if _slow_motion > 0.0:
		_slow_motion -= delta
		rate = minf(speed, 0.3)
	_accumulator += delta * rate
	var steps := 0
	while _accumulator >= FightSim.TICK_SECONDS and steps < 20:
		_accumulator -= FightSim.TICK_SECONDS
		steps += 1
		sim.step()
		_handle_events()
		if sim.phase == FightSim.Phase.BREAK or sim.phase == FightSim.Phase.FINISHED:
			break
	for n in 2:
		var f := sim.fighters[n]
		var other := sim.fighters[1 - n]
		rigs[n].target_pos = Vector3(f.pos.x, 0, f.pos.y)
		rigs[n].face_point = Vector3(other.pos.x, 0, other.pos.y)
		rigs[n].hurt = f.is_hurt()
		rigs[n].guarding = f.guarding
	hud.update_from(sim, speed)
	if hud.quiet_for() > 9.0:
		hud.comment("lull")
	if _replay_due and sim.phase != FightSim.Phase.FINISHED:
		_start_replay(State.FIGHT)
		return
	if sim.phase == FightSim.Phase.FINISHED:
		_finish_fight()
	elif sim.phase == FightSim.Phase.BREAK and state == State.FIGHT:
		state = State.BELL
		_bell_time = 0.0
		_timer = 1.6 + SCORECARD_SECONDS


func _name_values(index: int) -> Dictionary:
	var who := sim.fighters[index].profile
	return {"full": who.first_name + " " + who.last_name, "nick": who.nickname}


func _surname(index: int) -> String:
	return sim.fighters[index].profile.last_name


func _handle_events() -> void:
	for ev in sim.take_events():
		match str(ev["type"]):
			"round_start":
				hud.banner("ROUND %d" % sim.round_number, 1.6)
				hud.comment("round_start", "", "", sim.round_number, true)
				AudioEvents.sfx("bell", 1.0)
				camera.establish()
			"punch_start":
				var punch := sim.cfg.punch(str(ev["punch"]))
				var windup := float(ev["windup"]) * FightSim.TICK_SECONDS / maxf(speed, 0.3)
				rigs[int(ev["attacker"])].start_punch(str(ev["punch"]), punch, windup)
			"punch_result":
				_on_punch(ev)
			"clinch":
				referee.breaking = true
				for rig in rigs:
					rig.mode = FighterRig.Mode.CLINCH
				hud.comment("clinch", _surname(int(ev["initiator"])), _surname(1 - int(ev["initiator"])))
			"break":
				referee.breaking = false
				referee.break_signal()
				for rig in rigs:
					rig.mode = FighterRig.Mode.STANCE
			"exchange":
				_crowd_heat = maxf(_crowd_heat, 1.1)
				hud.comment("ten_seconds" if str(ev["reason"]) == "ten_seconds" else "exchange", "", "", 0, true)
				if str(ev["reason"]) == "ten_seconds":
					AudioEvents.sfx("clapper", 1.0)
				elif not _dev_camera and camera.director:
					camera.cut_to(BroadcastCamera.Shot.CLOSE, 3.5)
			"knockdown":
				var who := int(ev["fighter"])
				_knock_time = _clock
				_crowd_heat = 1.2
				if people != null:
					people.flash(4.0)
				rigs[who].knock_down()
				referee.counting_over = who
				_slow_motion = 1.3
				if not _dev_camera:
					camera.knockdown(who)
				hud.banner("DOWN!", 1.8, UIKit.BLOOD)
				hud.comment("knockdown", _surname(int(ev["by"])), _surname(who), 0, true)
				AudioEvents.sfx("knockdown", 1.0)
			"count":
				hud.banner(str(int(ev["count"])), 0.9)
				referee.count_beat()
				AudioEvents.sfx("referee_count", float(ev["count"]))
			"getup":
				rigs[int(ev["fighter"])].get_up()
				hud.comment("getup", "", _surname(int(ev["fighter"])), 0, true)
			"resume":
				referee.counting_over = -1
				_replay_due = _knock_time >= 0.0
				if not _dev_camera:
					camera.cut_to(BroadcastCamera.Shot.MAIN)
			"round_end":
				hud.banner("BELL", 1.4)
				hud.comment("round_end", "", "", sim.round_number, true)
				AudioEvents.sfx("bell", 1.0)


func _on_punch(ev: Dictionary) -> void:
	var attacker := int(ev["attacker"])
	var defender := int(ev["defender"])
	var result := str(ev["result"])
	var damage := float(ev["damage"])
	var is_body := str(ev["target"]) == "body"
	rigs[defender].react(result, int(ev["side"]), damage, is_body)
	camera.note_punch(result == "landed", damage, defender)
	if result == "landed":
		_crowd_heat = minf(1.0, _crowd_heat + damage / 30.0)
	if result == "landed" and not is_body and damage >= 4.0 and rigs[defender].sweat_level() > 0.3:
		rigs[defender].sweat_spray(rigs[defender].head_point() - rigs[attacker].head_point(), clampf(damage / 12.0, 0.2, 1.0))
	if result == "landed" and not is_body:
		# Blood only flies from a face that is already cut, or on the punch that opens it.
		var bleeding: float = maxf(float(sim.fighters[defender].bleed[0]), float(sim.fighters[defender].bleed[1]))
		if bleeding > 10.0 or Game.has_arg("blood"):
			_blood(defender, attacker, clampf(0.35 + bleeding / 80.0 + damage / 30.0, 0.3, 1.0))
	if result == "landed":
		AudioEvents.sfx("punch_body" if is_body else "punch_head", damage)
		if bool(ev["hurt"]):
			hud.comment("hurt", _surname(attacker), _surname(defender), 0, true)
		elif bool(ev["cut"]):
			hud.comment("cut", _surname(attacker), _surname(defender), 0, true)
		elif bool(ev["counter"]) and damage > 5.0:
			hud.comment("counter", _surname(attacker), _surname(defender))
		elif damage > 8.0:
			hud.comment("body" if is_body else "big_shot", _surname(attacker), _surname(defender))
	elif result == "blocked":
		AudioEvents.sfx("punch_blocked", damage)
	elif result != "missed" and randf() < 0.08:
		hud.comment("evade", _surname(attacker), _surname(defender))


## A short spurt of blood off the defender's face, thrown the way the punch was travelling,
## leaving spots on the canvas. Uses the Blood & Gore VFX add-on when it is installed
## (addons/blood_vfx is a paid asset and is not in the repository).
func _blood(defender: int, attacker: int, strength: float) -> void:
	var head := rigs[defender].head_point()
	var away := head - rigs[attacker].head_point()
	away.y = 0.0
	if away.length() < 0.05:
		return
	# Spots thrown onto the canvas the way the punch went. These stay for the fight.
	for spot in 1 + int(strength * 2.0):
		var reach := randf_range(0.25, 1.1) * (0.6 + strength)
		_stain(head + away.normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5)) * reach, randf_range(0.008, 0.022) * (0.7 + strength))
	if not ResourceLoader.exists(BLOOD_SPURT):
		return
	var fx := (load(BLOOD_SPURT) as PackedScene).instantiate() as Node3D
	fx.set("props", false)
	fx.set("height", head.y)
	fx.set("amount", 0.15 + 0.25 * strength)
	fx.set("force", 0.45 + 0.4 * strength)
	fx.set("size", 0.8)
	fx.set("stain_time", 0.0)         # the add-on's own stains were far too big; the small canvas spots above are the lasting ones
	fx.set("free_when_finished", true)
	add_child(fx)
	fx.global_position = Vector3(head.x, 0.005, head.z)
	fx.look_at(fx.global_position - away.normalized(), Vector3.UP)   # the add-on throws blood along +Z


## One blood spot on the canvas. The oldest go when there are too many.
func _stain(at: Vector3, radius: float) -> void:
	var limit := sim.cfg.f("fight", "ring_half_size", 2.9) + 0.35
	if Game.has_arg("reduced-injuries") or absf(at.x) > limit or absf(at.z) > limit:
		return
	if _stain_texture == null:
		var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
		for y in 48:
			for x in 48:
				var offset := Vector2(float(x) - 23.5, float(y) - 23.5) / 23.5
				var edge := 0.78 + 0.16 * sin(offset.angle() * 5.0) + 0.06 * sin(offset.angle() * 11.0)
				image.set_pixel(x, y, Color(1, 1, 1, clampf((edge - offset.length()) * 6.0, 0.0, 1.0)))
		_stain_texture = ImageTexture.create_from_image(image)
		_stain_material = StandardMaterial3D.new()
		_stain_material.albedo_texture = _stain_texture
		_stain_material.albedo_color = Color(0.26, 0.01, 0.015, 0.85)
		_stain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_stain_material.roughness = 0.35
	var spot := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(radius * 2.0, radius * 2.0 * randf_range(0.7, 1.4))
	spot.mesh = quad
	spot.material_override = _stain_material
	spot.rotation = Vector3(-PI / 2.0, randf() * TAU, 0)
	spot.position = Vector3(at.x, 0.006 + 0.0004 * float(_stains.size() % 20), at.z)
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spot)
	_stains.append(spot)
	if _stains.size() > 70:
		(_stains.pop_front() as Node).queue_free()


## A cut man drips where he stands.
func _drip_blood(delta: float) -> void:
	for n in 2:
		var f := sim.fighters[n]
		var flow := maxf(float(f.bleed[0]), float(f.bleed[1]))       # an open, bleeding cut; nothing else drips
		if flow < 12.0:
			continue
		_drip_wait[n] -= delta * (0.5 + flow / 40.0)
		if _drip_wait[n] <= 0.0:
			_drip_wait[n] = randf_range(1.5, 4.0)
			var head := rigs[n].head_point()
			_stain(Vector3(head.x + randf_range(-0.12, 0.12), 0, head.z + randf_range(-0.12, 0.12)), randf_range(0.005, 0.012))


func _push_conditions() -> void:
	for n in 2:
		var f := sim.fighters[n]
		if Game.has_arg("damage"):
			# Developer check: every place at one severity (--damage=1..3, default 3; --dry = bleeding stopped).
			var level := clampf(float(Game.arg("damage")) if str(Game.arg("damage")).is_valid_float() else 3.0, 0.0, 3.0)
			var all := {"bruise": {}, "wound": {}, "blood": {}, "swell": {}}
			for place: String in InjuryRecord.BRUISE_PLACES:
				all["bruise"][place] = level
				all["swell"][place] = level / 3.0
			for place: String in InjuryRecord.WOUND_PLACES:
				all["wound"][place] = level
				all["blood"][place] = 0.0 if Game.has_arg("dry") else 1.0
			rigs[n].set_condition(f.cut, f.bleed, [0.0, 0.0], 0.95 if level >= 3.0 else 0.3)
			rigs[n].set_injuries(all, {"brow_L": 3, "cheek_R": 3, "nose": 2, "lip": 2} if Game.has_arg("scars") else {})
			continue
		rigs[n].set_condition(f.cut, f.bleed, [f.effective_swelling(0), f.effective_swelling(1)], 1.0 - f.stam_frac())
		rigs[n].set_injuries(InjuryRecord.combined(InjuryRecord.view_of(f), _arriving[n], Game.has_arg("reduced-injuries")), _scars[n])


# --- Corner -------------------------------------------------------------------

func _enter_corner() -> void:
	state = State.CORNER
	_push_conditions()
	if people != null:
		people.round_card(sim.round_number + 1, sim.total_rounds)       # from the fight state, not the clock
	referee.visible = false
	referee.park_at = null
	referee.counting_over = -1
	referee.breaking = false
	for n in 2:
		_stools[n].visible = true
		rigs[n].hurt = false
		rigs[n].sit(_stool_spots[n], Vector3.ZERO)
	hud.set_hud_visible(false)
	var spot := _stool_spots[_player]
	var inward := (-spot).normalized()
	if Game.auto_corner:
		camera.fixed_view(spot + inward * 3.2 + Vector3(0, 1.5, 0), spot + Vector3(0, 0.95, 0), 40.0)
		_timer = 3.0
	else:
		# First person: kneeling in front of your boxer.
		camera.corner_view(spot + inward * 1.25 + Vector3(0, 1.02, 0), spot + inward * 0.1 + Vector3(0, 1.0, 0))
		corner.open(sim, _player)


func _on_corner_finished(towel: bool) -> void:
	if state != State.CORNER:
		return
	for f in sim.fighters:
		if f.index != _player or Game.auto_corner:
			CornerEffects.cpu_corner(f, sim.fighters[1 - f.index], sim.cfg)
	referee.visible = true
	if people != null:
		people.clear_card()
	for n in 2:
		_stools[n].visible = false
		rigs[n].stand()
	hud.set_hud_visible(true)
	if towel:
		sim.throw_towel(_player)
	else:
		sim.start_next_round()
	for n in 2:
		var f := sim.fighters[n]
		var other := sim.fighters[1 - n]
		rigs[n].snap_to(Vector3(f.pos.x, 0, f.pos.y), Vector3(other.pos.x, 0, other.pos.y))
	if not _dev_camera:
		camera.director = true
	hud.camera_tag("")
	camera.cut_to(BroadcastCamera.Shot.MAIN)
	_accumulator = 0.0
	if sim.is_finished():
		_handle_events()
		_finish_fight()
	else:
		state = State.FIGHT
		_handle_events()


# --- Ending -------------------------------------------------------------------

## Introductions: tale of the tape over the high wide, a look at each boxer in his corner,
## then both walk out to the centre and the bell goes. Enter or Space skips it.
func _run_intro(delta: float) -> void:
	var before := _intro_time
	_intro_time += delta
	if Input.is_action_just_pressed("ui_accept"):
		_intro_time = maxf(_intro_time, INTRO_WALK + 10.0)
	if before < INTRO_TITLES and _intro_time >= INTRO_TITLES and _intro_time < INTRO_WALK:
		hud.matchup_card(sim.fighters[0].profile, sim.fighters[1].profile, INTRO_TAPE - INTRO_TITLES)
	if before < INTRO_TAPE and _intro_time >= INTRO_TAPE and _intro_time < INTRO_WALK:
		hud.show_tale_of_the_tape(sim.fighters[0].profile, sim.fighters[1].profile, sim.total_rounds)
	var offset := sim.cfg.f("fight", "start_offset", 1.3)
	var marks: Array[Vector3] = [Vector3(-offset, 0, 0), Vector3(offset, 0, 0)]
	for n in 2:
		var at: float = [INTRO_FIRST, INTRO_SECOND][n]
		var until: float = [INTRO_SECOND, INTRO_WALK][n]
		if before < at and _intro_time >= at and _intro_time < INTRO_WALK:
			# Out of the tunnel and down the aisle, with the ring announcer's introduction.
			hud.hide_tale_of_the_tape()
			Music.play("walkout_%d" % n, 3.0)
			rigs[n].visible = true
			# A real walk, timed so the feet cover the ground he actually travels.
			var pace := AISLE_START.distance_to(AISLE_END) / (until - at - 0.3)
			rigs[n].walk_on("walk", 0.0, 0.0, pace / 1.37 * 1.8 / maxf(sim.fighters[n].profile.height_cm / 100.0, 1.0))
			if people != null:
				people.walk_out(n, AISLE_START, AISLE_END, until - at - 0.3)
			hud.announce("ring_intro_first" if n == 0 else "ring_intro_second", _name_values(n))
			hud.lower_third(sim.fighters[n].profile, Color("#1b3a8c") if n == 0 else UIKit.BLOOD, until - at - 0.4)
			_crowd_heat = 1.0
		if _intro_time >= at and _intro_time < until and _intro_time < INTRO_WALK:
			var along := clampf((_intro_time - at) / (until - at - 0.3), 0.0, 1.0)
			var spot := AISLE_START.lerp(AISLE_END, along)
			rigs[n].snap_to(spot, spot + Vector3(0, 0, 3))
			if not _dev_camera:
				camera.fixed_view(Vector3(1.5, -0.1, -4.9), rigs[n].head_point() - Vector3(0, 0.25, 0), 34.0)
		if before < until and _intro_time >= until:
			# He is in his corner by the time the cameras come back to the ring.
			rigs[n].snap_to(_stool_spots[n] * 0.9, Vector3.ZERO)
			rigs[n].perform("warming_up")
			if people != null:
				people.settle(n, _stool_spots[n])
	if before < INTRO_WALK and _intro_time >= INTRO_WALK:
		hud.hide_tale_of_the_tape()
		hud.banner("SECONDS OUT", 1.6)
		Music.stop()
		for rig in rigs:
			rig.stand()
		if not _dev_camera:
			camera.cut_to(BroadcastCamera.Shot.MAIN, 99999.0)
	if _intro_time >= INTRO_WALK:
		for rig in rigs:
			rig.visible = true
		var arrived := true
		for n in 2:
			var to_mark := marks[n] - rigs[n].target_pos
			rigs[n].face_point = marks[1 - n]
			if _intro_time >= INTRO_WALK + 8.0:
				rigs[n].snap_to(marks[n], marks[1 - n])
			elif to_mark.length() > 0.03:
				rigs[n].target_pos += to_mark.limit_length(1.15 * delta)
				arrived = false
		if arrived:
			if not _dev_camera:
				camera.director = true
				camera.cut_to(BroadcastCamera.Shot.MAIN)
			referee.park_at = null
			sim.start_fight()
			state = State.FIGHT
			_handle_events()


## Shows the knockdown again in slow motion from ringside, then carries on with `next`.
func _start_replay(next: State) -> void:
	_replay_due = false
	_replay_at = _knock_time - REPLAY_BEFORE
	_replay_end = _knock_time + REPLAY_AFTER
	_knock_time = -1.0
	if not rigs[0].show_replay(_replay_at):
		return
	_after_replay = next
	state = State.REPLAY
	for rig in rigs:
		rig.show_replay(_replay_at)
	referee.show_replay(_replay_at)
	hud.replay_tag(true)
	hud.wipe()
	hud.comment("replay", "", "", 0, true)
	if not _dev_camera:
		camera.director = false
		camera.cut_to(BroadcastCamera.Shot.LOW, 99999.0)


func _end_replay() -> void:
	for rig in rigs:
		rig.end_replay()
	referee.end_replay()
	hud.replay_tag(false)
	hud.wipe()
	if not _dev_camera:
		camera.director = true
		camera.cut_to(BroadcastCamera.Shot.MAIN)
	_accumulator = 0.0
	state = _after_replay
	if state == State.FINISH:
		state = State.FIGHT      # let _finish_fight run its normal course
		_finish_fight()


## Tonight's marks go into each boxer's history: they heal before his next fight, and
## the worst cuts scar. Generated boxers keep theirs under their seed id.
func _record_injuries() -> void:
	if _recorded or Game.has_arg("damage") or not sim.result.has("wear"):
		return
	_recorded = true
	for n in 2:
		BoxerHistory.record(str(Game.fighter_ids[n]), sim.result["wear"][n], Game.fight_seed + n)


## The end of the fight, the way it goes on the night: the referee brings both men to the
## centre, the cards are read one at a time, the ring announcer gives the verdict, and
## only then does the referee raise the winner's hand.
func _run_ceremony(delta: float) -> void:
	var before := _ceremony
	_ceremony += delta
	var winner := int(sim.result["winner"])
	var method := str(sim.result["method"])
	var stopped := method.contains("KO")
	var marks: Array[Vector3] = [Vector3(-0.72, 0, 0.15), Vector3(0.72, 0, 0.15)]
	var gather_from := 5.0 if stopped else 1.5
	if _ceremony >= gather_from and not _revealed:
		referee.park_at = Vector3(0, 0, -0.05)
		for n in 2:
			if stopped and method == "KO" and n != winner:
				continue                      # he is still down, being looked after
			var rig := rigs[n]
			var to_mark := marks[n] - rig.target_pos
			if to_mark.length() > 0.05:
				if rig.mode != FighterRig.Mode.SHOW or rig._show_clip != "walk":
					rig.perform("walk")
				var step := to_mark.limit_length(1.0 * delta)
				rig.snap_to(rig.target_pos + step, rig.target_pos + step * 40.0)
			elif rig._show_clip != "stand":
				rig.perform("stand")
				rig.snap_to(marks[n], marks[n] + Vector3(0, 0, 5))
	if not stopped:
		if before < 3.0 and _ceremony >= 3.0:
			Music.play("decision", -6.0)
			hud.banner("TO THE SCORECARDS", 2.4)
			if _scuffle_due:
				people.scuffle(9.0)
				hud.comment("scuffle", "", "", 0, true)
		if before < 5.5 and _ceremony >= 5.5 and not _dev_camera:
			camera.fixed_view(Vector3(0.0, 1.5, 2.65), Vector3(0, 1.32, 0), 52.0)
		# The cards, one at a time.
		var cards: Array = sim.result.get("scorecards", [])
		var official: Array = []
		for card: Dictionary in cards:
			if bool(card.get("official", true)):
				official.append(card)
		for n in official.size():
			var at := 6.5 + 2.4 * float(n)
			if before < at and _ceremony >= at:
				var lines: Array = []
				for shown in n + 1:
					var totals: Array = official[shown]["totals"]
					var who := "EVEN" if int(totals[0]) == int(totals[1]) else _surname(0 if int(totals[0]) > int(totals[1]) else 1).to_upper()
					lines.append("%s   %d - %d   %s" % [str(official[shown]["judge"]).to_upper(), maxi(int(totals[0]), int(totals[1])), mini(int(totals[0]), int(totals[1])), who])
				hud.decision_lines(lines)
				AudioEvents.sfx("crowd_ooh", 0.6)
	if before < _announce_at and _ceremony >= _announce_at:
		if winner < 0:
			hud.announce("ring_result_draw", {}, 0.0)
		else:
			var line: String = {"UD": "ring_result_ud", "SD": "ring_result_sd", "MD": "ring_result_md"}.get(method, "ring_result_ko")
			hud.announce(line, _name_values(winner), 0.0)
	if before < _reveal_at and _ceremony >= _reveal_at:
		_revealed = true
		_timer = 11.0
		_crowd_heat = 1.6
		Music.play("result")
		hud.decision_lines([])
		if people != null:
			people.flash(8.0)
		if winner < 0:
			hud.banner("DRAW", 5.0)
		else:
			hud.banner(_surname(winner).to_upper() + " WINS", 5.0, UIKit.GOLD_HI)
			# Boxer 0 stands on the referee's right, so it is his left arm that goes up.
			rigs[winner].raise_arm = winner
			if not (stopped and method == "KO"):
				rigs[1 - winner].mode = FighterRig.Mode.DEJECTED
			if stopped and not _dev_camera:
				camera.fixed_view(Vector3(0.0, 1.5, 2.65), Vector3(0, 1.32, 0), 52.0)
	if _revealed and winner >= 0:
		referee.hold_point = rigs[winner].wrist_point() if rigs[winner].wrist_point() != Vector3.ZERO else null
		if _ceremony >= _reveal_at + 4.0 and rigs[winner].raise_arm >= 0:
			rigs[winner].raise_arm = -1
			referee.hold_point = null
			rigs[winner].mode = FighterRig.Mode.CELEBRATE


func _finish_fight() -> void:
	if state == State.FINISH or state == State.REPLAY:
		return
	if _knock_time >= 0.0 and str(sim.result["method"]).contains("KO") and _clock - _knock_time < FighterRig.HISTORY_SECONDS - REPLAY_BEFORE:
		_start_replay(State.FINISH)
		if state == State.REPLAY:
			return
	state = State.FINISH
	if people != null:
		people.clear_card()
	_crowd_heat = 1.0
	_ceremony = 0.0
	_revealed = false
	_timer = 9999.0            # set when the winner is announced
	hud.set_hud_visible(true)
	var winner := int(sim.result["winner"])
	var method := str(sim.result["method"])
	var stopped := method.contains("KO")
	# Stoppage: it is over on the spot. Decision: nobody knows yet, so nobody celebrates.
	for n in 2:
		_stools[n].visible = false
		if stopped:
			rigs[n].mode = FighterRig.Mode.CELEBRATE if n == winner else (FighterRig.Mode.DOWN if method == "KO" else FighterRig.Mode.DEJECTED)
		else:
			rigs[n].perform("stand")
	if stopped:
		referee.wave_off()
		camera.close_up(winner, 30.0)
		hud.comment("result_ko", _surname(winner), _surname(1 - winner), 0, true)
		_reveal_at = 10.5
		_announce_at = 6.0
	else:
		camera.cut_to(BroadcastCamera.Shot.MAIN, 99999.0)
		hud.comment("result_draw" if winner < 0 else "result_decision", "", "", 0, true)
		_announce_at = 14.0
		_reveal_at = _announce_at + (3.5 if winner < 0 else 5.2)
		# A close one: the camps have words on the floor while the cards are added up.
		_scuffle_due = people != null and (method in ["SD", "MD"] or winner < 0) and (Game.fight_seed % 5) < 3
	if Game.has_arg("scuffle"):
		_scuffle_due = people != null
	AudioEvents.sfx("final_bell", 1.0)
