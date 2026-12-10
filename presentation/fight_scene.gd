extends Node3D
## The 3D fight. Owns a FightSim and shows what it decides: it steps the
## simulation at playback speed, turns events into rig animation, camera cuts,
## HUD and commentary, and hands control to the corner between rounds.
## Nothing here changes a fight except through the corner API.

enum State { INTRO, FIGHT, BELL, CORNER, FINISH }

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
const BLOOD_SPURT := "res://addons/blood_vfx/effects/stab_spurt.tscn"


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

	hud.show_tale_of_the_tape(sim.fighters[0].profile, sim.fighters[1].profile, sim.total_rounds)
	_timer = 3.5 if not Game.has_arg("skip-intro") else 0.1


func _process(delta: float) -> void:
	match state:
		State.INTRO:
			_timer -= delta
			if _timer <= 0.0:
				hud.hide_tale_of_the_tape()
				sim.start_fight()
				state = State.FIGHT
				_handle_events()
		State.FIGHT:
			_run_fight(delta)
		State.BELL:
			_timer -= delta
			if _timer <= 0.0:
				_enter_corner()
		State.CORNER:
			if Game.auto_corner:
				_timer -= delta
				if _timer <= 0.0:
					_on_corner_finished(false)
		State.FINISH:
			_timer -= delta
			if _timer <= 0.0 or Input.is_action_just_pressed("ui_accept"):
				Game.last_result = sim.result
				Game.goto(RESULTS_SCENE)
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
		elif _dev_stage == 2 and _dev_time >= at + 8.0:
			_dev_stage = 3
			referee.wave_off()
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
	if sim.phase == FightSim.Phase.FINISHED:
		_finish_fight()
	elif sim.phase == FightSim.Phase.BREAK and state == State.FIGHT:
		state = State.BELL
		_timer = 1.6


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
				for rig in rigs:
					rig.mode = FighterRig.Mode.STANCE
			"knockdown":
				var who := int(ev["fighter"])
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
				if not _dev_camera:
					camera.cut_to(BroadcastCamera.Shot.MAIN)
			"round_end":
				hud.banner("BELL", 1.4)
				hud.comment("round_end", "", "", 0, true)
				AudioEvents.sfx("bell", 1.0)


func _on_punch(ev: Dictionary) -> void:
	var attacker := int(ev["attacker"])
	var defender := int(ev["defender"])
	var result := str(ev["result"])
	var damage := float(ev["damage"])
	var is_body := str(ev["target"]) == "body"
	rigs[defender].react(result, int(ev["side"]), damage, is_body)
	camera.note_punch(result == "landed", damage, defender)
	if result == "landed" and not is_body:
		# Blood only flies from a face that is already cut, or on the punch that opens it.
		var bleeding: float = maxf(float(sim.fighters[defender].bleed[0]), float(sim.fighters[defender].bleed[1]))
		if bool(ev["cut"]) or bleeding > 8.0 or Game.has_arg("blood"):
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
	if not ResourceLoader.exists(BLOOD_SPURT):
		return
	var head := rigs[defender].head_point()
	var away := head - rigs[attacker].head_point()
	away.y = 0.0
	if away.length() < 0.05:
		return
	var fx := (load(BLOOD_SPURT) as PackedScene).instantiate() as Node3D
	fx.set("props", false)
	fx.set("height", head.y)
	fx.set("amount", 0.35 + 0.5 * strength)
	fx.set("force", 0.45 + 0.4 * strength)
	fx.set("size", 0.8)
	fx.set("stain_time", 90.0)
	fx.set("free_when_finished", true)
	add_child(fx)
	fx.global_position = Vector3(head.x, 0.005, head.z)
	fx.look_at(fx.global_position - away.normalized(), Vector3.UP)   # the add-on throws blood along +Z


func _push_conditions() -> void:
	for n in 2:
		var f := sim.fighters[n]
		rigs[n].set_condition(f.cut, f.bleed, [f.effective_swelling(0), f.effective_swelling(1)], 1.0 - f.stam_frac())


# --- Corner -------------------------------------------------------------------

func _enter_corner() -> void:
	state = State.CORNER
	_push_conditions()
	referee.visible = false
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

func _finish_fight() -> void:
	if state == State.FINISH:
		return
	state = State.FINISH
	_timer = 6.0
	hud.set_hud_visible(true)
	var winner := int(sim.result["winner"])
	var method := str(sim.result["method"])
	for n in 2:
		_stools[n].visible = false
		if n == winner:
			rigs[n].mode = FighterRig.Mode.CELEBRATE
		elif method == "KO":
			rigs[n].mode = FighterRig.Mode.DOWN
		else:
			rigs[n].mode = FighterRig.Mode.DEJECTED
	if winner >= 0:
		camera.close_up(winner, 30.0)
		hud.banner(_surname(winner).to_upper() + " WINS", 5.0, UIKit.GOLD_HI)
	else:
		camera.cut_to(BroadcastCamera.Shot.MAIN)
		hud.banner("DRAW", 5.0)
	if method.contains("KO"):
		referee.wave_off()
	AudioEvents.sfx("final_bell", 1.0)
