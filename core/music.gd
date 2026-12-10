extends Node
## Background music (autoload "Music"). Tracks live in res://audio/music/track_NN.mp3 and
## are named here by where they play. Call Music.play("menu"); the same tag twice does
## nothing, a new tag fades across; Music.stop() fades out (rounds are fought to the
## crowd alone, like a broadcast).

const TRACKS := {
	"menu": "track_01", "intro": "track_02", "walkout_0": "track_03", "walkout_1": "track_04",
	"decision": "track_05", "result": "track_06", "corner": "track_09",
}
const VOLUME_DB := -14.0

var _players: Array[AudioStreamPlayer] = []
var _active := 0
var _tag := ""
var _targets := [-60.0, -60.0]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in 2:
		var player := AudioStreamPlayer.new()
		player.volume_db = -60.0
		add_child(player)
		_players.append(player)


func play(tag: String, volume_offset_db: float = 0.0) -> void:
	if tag == _tag:
		return
	var path := "res://audio/music/%s.mp3" % str(TRACKS.get(tag, ""))
	if not ResourceLoader.exists(path):
		return
	_tag = tag
	_targets[_active] = -60.0
	_active = 1 - _active
	var stream := (load(path) as AudioStream).duplicate()
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	_players[_active].stream = stream
	_players[_active].volume_db = -40.0
	_players[_active].play()
	_targets[_active] = VOLUME_DB + volume_offset_db


func stop() -> void:
	_tag = ""
	_targets = [-60.0, -60.0]


func _process(delta: float) -> void:
	for n in 2:
		var player := _players[n]
		player.volume_db = move_toward(player.volume_db, float(_targets[n]), delta * 22.0)
		if player.playing and player.volume_db <= -59.0:
			player.stop()
