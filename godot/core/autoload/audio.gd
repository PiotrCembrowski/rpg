extends Node
## Autoload `Audio`: hooks only (no audio ships yet). A missing id is a no-op, logged once.

const SFX_DIR: String = "res://assets/audio/sfx/"
const MUSIC_DIR: String = "res://assets/audio/music/"

var _logged: Dictionary[String, bool] = {}
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _current_music: String = ""


func _ready() -> void:
	Settings.ensure_buses()  # Music / SFX / Ambience (volumes set by Settings.apply)
	_music_a = AudioStreamPlayer.new()
	_music_b = AudioStreamPlayer.new()
	for p: AudioStreamPlayer in [_music_a, _music_b]:
		p.bus = "Music"
		add_child(p)


func _find(dir: String, id: String) -> AudioStream:
	for ext: String in ["ogg", "wav", "mp3"]:
		var path: String = dir + id + "." + ext
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	if not _logged.has(dir + id):
		_logged[dir + id] = true
		print_verbose("audio: no asset for '%s' (hook only)" % id)
	return null


func sfx(id: String) -> void:
	var s: AudioStream = _find(SFX_DIR, id)
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = "SFX"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func music(id: String, fade_s: float = 1.0) -> void:
	if id == _current_music:
		return
	_current_music = id
	var s: AudioStream = null if id.is_empty() else _find(MUSIC_DIR, id)
	var old: AudioStreamPlayer = _music_a if _music_a.playing else _music_b
	var nxt: AudioStreamPlayer = _music_b if old == _music_a else _music_a
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, fade_s)
		tw.tween_callback(old.stop)
	if s != null:
		nxt.stream = s
		nxt.volume_db = -60.0
		nxt.play()
		create_tween().tween_property(nxt, "volume_db", 0.0, fade_s)


## Ambient loops (wind, water, crowd) go to the Ambience bus. Hook only: no ambience ships yet.
var _ambience: AudioStreamPlayer
var _current_ambience: String = ""


func ambience(id: String) -> void:
	if id == _current_ambience:
		return
	_current_ambience = id
	if _ambience == null:
		_ambience = AudioStreamPlayer.new()
		_ambience.bus = "Ambience"
		add_child(_ambience)
	_ambience.stop()
	var s: AudioStream = null if id.is_empty() else _find("res://assets/audio/ambience/", id)
	if s != null:
		_ambience.stream = s
		_ambience.play()
