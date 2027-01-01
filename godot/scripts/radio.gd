class_name Radio
extends AudioStreamPlayer
## Car radio with three stations of music made for this game. U changes station.

const STATIONS := [["Radio off", ""], ["Swan River Synth", "res://sound/music_synth.wav"], ["Freo Lo-fi", "res://sound/music_lofi.wav"], ["Freeway Rock", "res://sound/music_drive.wav"]]

var on := 1


func _ready() -> void:
	bus = "Music"
	process_mode = PROCESS_MODE_ALWAYS


func tune(i: int) -> String:
	on = posmod(i, STATIONS.size())
	stop()
	if on:
		stream = load(STATIONS[on][1])
		play()
	return STATIONS[on][0]
