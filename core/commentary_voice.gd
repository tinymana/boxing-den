class_name CommentaryVoice
extends Node
## Plays the announcers. Every commentary line the game shows is also sent to the
## AudioEvents bus; if a recorded file for that exact sentence exists in
## res://audio/commentary/ it is spoken. Files are named by the first 12 characters
## of the SHA-1 of the sentence (tools/generate_commentary.py makes them with
## ElevenLabs). No file, no sound: the text line still shows.

const FOLDER := "res://audio/commentary/"

var _player: AudioStreamPlayer
var _queued: AudioStream


static func file_for(text: String) -> String:
	return FOLDER + text.sha1_text().substr(0, 12) + ".mp3"


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_player.finished.connect(_on_finished)
	AudioEvents.commentary_requested.connect(_on_line)


func _on_line(event_id: String, text: String) -> void:
	var path := file_for(text)
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	if not _player.playing:
		_player.stream = stream
		_player.play()
	elif event_id.ends_with(".urgent"):
		# A knockdown does not wait for a sentence about footwork to finish.
		_player.stream = stream
		_player.play()
		_queued = null
	else:
		_queued = stream      # one line can wait its turn; older waiting lines are dropped


func _on_finished() -> void:
	if _queued != null:
		_player.stream = _queued
		_queued = null
		_player.play()
