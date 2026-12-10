extends Node
## Autoload "AudioEvents": the single place gameplay asks for sound.
## Nothing here plays audio yet. Systems emit requests; a sound or voice
## provider (recorded lines, or generated speech later) connects to these
## signals without the gameplay code changing.

signal voice_requested(event_id: String, speaker_id: String, text: String, context: Dictionary)
signal sfx_requested(sfx_id: String, intensity: float)
signal commentary_requested(event_id: String, text: String)

## Recent requests, kept for debugging and tests.
var history: Array[Dictionary] = []


func voice(event_id: String, speaker_id: String, text: String, context: Dictionary = {}) -> void:
	_remember({"kind": "voice", "id": event_id, "speaker": speaker_id, "text": text})
	voice_requested.emit(event_id, speaker_id, text, context)


func sfx(sfx_id: String, intensity: float = 1.0) -> void:
	_remember({"kind": "sfx", "id": sfx_id, "intensity": intensity})
	sfx_requested.emit(sfx_id, intensity)


func commentary(event_id: String, text: String) -> void:
	_remember({"kind": "commentary", "id": event_id, "text": text})
	commentary_requested.emit(event_id, text)


func _remember(entry: Dictionary) -> void:
	history.append(entry)
	if history.size() > 200:
		history.pop_front()
