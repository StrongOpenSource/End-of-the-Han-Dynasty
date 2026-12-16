class_name AudioManager
extends Node
## Small SFX pool. Streams are pre-generated WAVs in res://assets/audio/.

const SOUND_NAMES: Array[String] = [
	"click", "error", "buy", "recruit", "bow", "hit", "crit", "die", "coin",
	"wall_hit", "horn", "boss", "fire", "rock", "heal", "drum", "spear",
	"snipe", "shout", "gameover",
]
const VOICES: int = 10

var muted: bool = false
var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _last_time: Dictionary = {}


func _ready() -> void:
	for sfx_name in SOUND_NAMES:
		var path: String = "res://assets/audio/%s.wav" % sfx_name
		if ResourceLoader.exists(path):
			var stream: AudioStream = load(path) as AudioStream
			if stream != null:
				_streams[sfx_name] = stream
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)


func set_muted(value: bool) -> void:
	muted = value


func play(sfx_name: String, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	if muted or not _streams.has(sfx_name) or _players.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	var last: int = int(_last_time.get(sfx_name, -1000))
	if now - last < 28:
		return
	_last_time[sfx_name] = now
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[sfx_name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
