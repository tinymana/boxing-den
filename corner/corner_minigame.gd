class_name CornerMinigame
extends Control
## The four dexterity challenges of the corner. Each runs for a fixed number
## of seconds and reports a quality score 0..1; CornerEffects turns that score
## into what actually happens to the boxer. Abstract game mechanics only.
##
## kind: "cut" (hold the cursor on the moving zone), "swelling" (hold to keep
## the pressure needle in the band), "hydration" (press when the marker is in
## the middle, three times), "breathing" (hold to breathe in, release to
## breathe out, in time with the ring).

signal done(quality: float)

const TITLES := {
	"cut": ["Work the cut", "Keep the cursor inside the circle."],
	"swelling": ["Ice the eye", "Hold the mouse button or Space to press. Keep the needle in the gold band."],
	"hydration": ["Water", "Click or press Space when the marker crosses the gold zone. Three sips."],
	"breathing": ["Slow his breathing", "Hold the mouse button or Space while the ring grows. Let go while it shrinks."],
}

var kind := "cut"
var duration := 10.0
var auto := false
var auto_quality := 0.6

var _elapsed := 0.0
var _score := 0.0
var _pressure := 0.3
var _sips: Array[float] = []
var _finished := false


func _ready() -> void:
	custom_minimum_size = Vector2(760, 520)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process_unhandled_input(true)


func quality() -> float:
	if auto:
		return auto_quality * clampf(_elapsed / duration, 0.0, 1.0)
	match kind:
		"hydration":
			var total := 0.0
			for sip in _sips:
				total += sip
			return clampf(total / 3.0, 0.0, 1.0)
		_:
			# Being on target 85% of the time counts as a perfect job.
			return clampf(_score / (duration * 0.85), 0.0, 1.0)


func _holding() -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE)


func _zone_centre() -> Vector2:
	var c := size * 0.5 + Vector2(0, 30)
	return c + Vector2(sin(_elapsed * 1.25) * 210.0, sin(_elapsed * 1.9 + 1.0) * 110.0)


func _band_centre() -> float:
	return 0.55 + 0.24 * sin(_elapsed * 0.95)


func _marker() -> float:
	return absf(fmod(_elapsed * 1.25, 2.0) - 1.0)


func _breath() -> float:
	# 0..1 ring size; grows for 2 s, shrinks for 2 s.
	return 0.5 - 0.5 * cos(_elapsed * PI * 0.5)


func _inhaling() -> bool:
	return fmod(_elapsed, 4.0) < 2.0


func _process(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	if not auto:
		match kind:
			"cut":
				if get_local_mouse_position().distance_to(_zone_centre()) <= 52.0:
					_score += delta
			"swelling":
				_pressure = clampf(_pressure + (0.85 if _holding() else -0.7) * delta, 0.0, 1.0)
				if absf(_pressure - _band_centre()) <= 0.11:
					_score += delta
			"breathing":
				if _holding() == _inhaling():
					_score += delta
	queue_redraw()
	if _elapsed >= duration:
		finish()


func finish() -> void:
	if _finished:
		return
	_finished = true
	done.emit(quality())


func _unhandled_input(event: InputEvent) -> void:
	if auto or _finished or kind != "hydration" or _sips.size() >= 3:
		return
	var pressed := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed = true
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		pressed = true
	if pressed:
		_sips.append(clampf(1.0 - absf(_marker() - 0.5) / 0.25, 0.0, 1.0))
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.015, 0.015, 0.9))
	draw_rect(Rect2(Vector2.ZERO, size), UIKit.GOLD, false, 2.0)
	var title: Array = TITLES.get(kind, ["", ""])
	var display := UIKit.font("display")
	var body := UIKit.font("body")
	draw_string(display, Vector2(28, 58), str(title[0]).to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Color.WHITE)
	draw_string(body, Vector2(28, 92), "The cutman is handling it." if auto else str(title[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.STEEL)
	# Time left.
	var left := clampf(1.0 - _elapsed / duration, 0.0, 1.0)
	draw_rect(Rect2(28, size.y - 30, (size.x - 56) * left, 8), UIKit.GOLD)
	var centre := size * 0.5 + Vector2(0, 30)
	if auto:
		draw_arc(centre, 70.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - left), 48, UIKit.GOLD, 10.0, true)
		return
	match kind:
		"cut":
			var zone := _zone_centre()
			var on_target := get_local_mouse_position().distance_to(zone) <= 52.0
			draw_circle(zone, 52.0, Color(UIKit.BLOOD, 0.35))
			draw_arc(zone, 52.0, 0.0, TAU, 48, UIKit.GOLD_HI if on_target else UIKit.BLOOD, 4.0, true)
			draw_line(zone - Vector2(26, 6), zone + Vector2(26, 6), UIKit.BLOOD, 5.0, true)
		"swelling":
			var track := Rect2(centre.x - 300, centre.y - 22, 600, 44)
			draw_rect(track, Color("#231d19"))
			var band := _band_centre()
			draw_rect(Rect2(track.position.x + (band - 0.11) * 600.0, track.position.y, 0.22 * 600.0, 44), Color(UIKit.GOLD, 0.75))
			var needle := track.position.x + _pressure * 600.0
			draw_line(Vector2(needle, track.position.y - 14), Vector2(needle, track.end.y + 14), Color.WHITE, 6.0)
		"hydration":
			var track := Rect2(centre.x - 300, centre.y - 22, 600, 44)
			draw_rect(track, Color("#231d19"))
			draw_rect(Rect2(track.position.x + 0.44 * 600.0, track.position.y, 0.12 * 600.0, 44), Color(UIKit.GOLD, 0.8))
			var marker := track.position.x + _marker() * 600.0
			draw_line(Vector2(marker, track.position.y - 14), Vector2(marker, track.end.y + 14), Color.WHITE, 6.0)
			for n in 3:
				var filled := n < _sips.size()
				draw_circle(Vector2(centre.x - 50 + n * 50, centre.y + 80), 14.0, UIKit.GOLD if filled else Color("#3a3226"))
		"breathing":
			var radius := 50.0 + 100.0 * _breath()
			var in_time := _holding() == _inhaling()
			draw_arc(centre + Vector2(0, 20), 150.0, 0.0, TAU, 64, Color("#3a3226"), 2.0, true)
			draw_circle(centre + Vector2(0, 20), radius, Color(UIKit.GOLD, 0.25))
			draw_arc(centre + Vector2(0, 20), radius, 0.0, TAU, 64, UIKit.GOLD_HI if in_time else UIKit.BLOOD, 5.0, true)
			draw_string(display, centre + Vector2(-70, 30), "IN" if _inhaling() else "OUT", HORIZONTAL_ALIGNMENT_CENTER, 140, 40, Color.WHITE)
