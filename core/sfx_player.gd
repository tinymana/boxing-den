class_name SfxPlayer
extends Node
## Plays sound effects asked for through AudioEvents.sfx(), from res://audio/sfx/<id>.mp3
## (with <id>_2, <id>_3 as random variants), and keeps a crowd bed running whose level
## follows `crowd_level`. Missing files are simply silent. See tools/generate_sfx.py.

const FOLDER := "res://audio/sfx/"

## 0..1, set by the fight scene from how worked up the house is.
var crowd_level := 0.3

var _voices: Array[AudioStreamPlayer] = []
var _crowd: AudioStreamPlayer
var _streams: Dictionary = {}       # id -> Array of AudioStream
var _last_roar_ms := 0
var _chant_in := 18.0


func _ready() -> void:
	for n in 8:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	AudioEvents.sfx_requested.connect(_on_sfx)
	var bed := _load("crowd_loop")
	if not bed.is_empty():
		var stream := (bed[0] as AudioStream).duplicate()
		if stream is AudioStreamMP3:
			(stream as AudioStreamMP3).loop = true
		_crowd = AudioStreamPlayer.new()
		_crowd.stream = stream
		_crowd.volume_db = -14.0
		add_child(_crowd)
		_crowd.play()


func _load(sfx_id: String) -> Array:
	if not _streams.has(sfx_id):
		var found: Array = []
		for suffix: String in ["", "_2", "_3", "_4", "_5"]:
			var path := FOLDER + sfx_id + suffix + ".mp3"
			if ResourceLoader.exists(path):
				found.append(load(path))
		_streams[sfx_id] = found
	return _streams[sfx_id]


func _on_sfx(sfx_id: String, intensity: float) -> void:
	_play(sfx_id, intensity)
	if sfx_id == "knockdown":
		_play("crowd_roar", 12.0)


func _play(sfx_id: String, intensity: float) -> void:
	var options := _load(sfx_id)
	if options.is_empty():
		return
	for voice in _voices:
		if not voice.playing:
			voice.stream = options[randi() % options.size()]
			# Punches: louder and a touch lower the harder they land.
			var punch := sfx_id.begins_with("punch")
			voice.volume_db = clampf(-12.0 + intensity * 1.1, -14.0, 0.0) if punch else (-9.0 if sfx_id.begins_with("crowd") else -3.0)
			voice.pitch_scale = randf_range(0.92, 1.08) - (clampf(intensity, 0.0, 12.0) * 0.008 if punch else 0.0)
			voice.play()
			return


func _process(delta: float) -> void:
	if _crowd != null:
		_crowd.volume_db = lerpf(_crowd.volume_db, lerpf(-16.0, -4.0, clampf(crowd_level, 0.0, 1.0)), 1.0 - exp(-2.0 * delta))
		if crowd_level > 0.95 and Time.get_ticks_msec() - _last_roar_ms > 9000:
			_last_roar_ms = Time.get_ticks_msec()
			_play("crowd_roar", 8.0)
	# Now and then the house starts a chant.
	_chant_in -= delta
	if _chant_in <= 0.0:
		_chant_in = randf_range(25.0, 50.0)
		if crowd_level > 0.15:
			_play("crowd_chant", 4.0)
