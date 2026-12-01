extends Node
## 背景音乐、风噪和一次性音效。引擎循环声仍由车辆播放，这里只把它送进音效总线。

var polish: Node

var streams := {}
var bgm: AudioStreamPlayer
var wind: AudioStreamPlayer
var pool: Array[AudioStreamPlayer] = []
var routed := false
var was_flying := false
var was_boost := false
var prev_phase := -1
var last_beep := -1
var last_ring := 0
var boost_cd := 0.0

const DIR := "res://assets/audio/polish/"
const IDS: PackedStringArray = [
	"bgm", "whoosh", "boost", "wind", "chime", "beep", "beep_go", "thump", "click",
]


func _ready() -> void:
	_load_streams()
	bgm = _loop("bgm", "Music", -4.0)
	wind = _loop("wind", "SFX", -60.0)
	for _i in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		pool.append(p)


func _loop(id: String, bus: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = id
	p.bus = bus
	p.volume_db = db
	p.stream = streams.get(id)
	add_child(p)
	if p.stream:
		p.play()
	return p


func _load_streams() -> void:
	for id in IDS:
		var path := DIR + id + ".wav"
		if not ResourceLoader.exists(path):
			streams[id] = null
			push_warning("缺少音效 " + path)
			continue
		var s = load(path)
		if s is AudioStreamWAV and (id == "bgm" or id == "wind"):
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = maxi(int(round(s.get_length() * float(s.mix_rate))), 1)
		streams[id] = s


func stream_ok() -> bool:
	for id in IDS:
		var s = streams.get(id)
		if s == null or s.get_length() < 0.02:
			print("POLISH FAIL stream ", id)
			return false
		print("POLISH stream %s len=%.2f" % [id, s.get_length()])
	var bgm_on := bgm != null and bgm.playing
	var wind_on := wind != null and wind.playing
	print("POLISH playing bgm=%s wind=%s" % [str(bgm_on), str(wind_on)])
	return true


func play_click() -> void:
	_oneshot("click", -8.0, 1.0)


func _process(delta: float) -> void:
	boost_cd = maxf(0.0, boost_cd - delta)
	var car := get_tree().get_first_node_in_group("player_car")
	if car == null:
		return
	if not routed:
		_route(car)
		routed = true
	var flying: bool = car.flying
	var boosting: bool = car.boosting
	var frozen: bool = car.get("control_frozen")
	if flying and not was_flying and not frozen:
		_oneshot("whoosh", -5.0, 0.96)
	if not flying and was_flying:
		_oneshot("thump", -4.0, 1.0)
	if boosting and not was_boost and boost_cd <= 0.0 and not frozen:
		_oneshot("boost", -6.0, 1.08)
		boost_cd = 0.4
	was_flying = flying
	was_boost = boosting
	var kmh: float = car.speed_kmh()
	var t := clampf((kmh - 16.0) / 150.0, 0.0, 1.0)
	var db := lerpf(-56.0, -16.0, t * t)
	if absf(db - wind.volume_db) > 0.45:
		wind.volume_db = db
	var pitch := snappedf(0.7 + t * 0.75, 0.02)
	if absf(pitch - wind.pitch_scale) > 0.019:
		wind.pitch_scale = pitch
	_poll_trial()


func _route(car: Node) -> void:
	for key in ["engine_snd", "jet_snd", "wind_snd", "sfx"]:
		var p = car.get(key)
		if p is AudioStreamPlayer:
			p.bus = "SFX"


func _poll_trial() -> void:
	var trial := get_node_or_null("/root/Main/TimeTrial")
	if trial == null:
		return
	var phase: int = int(trial.phase)
	if phase == 1 and prev_phase != 1:
		last_beep = -1
		last_ring = 0
	if phase == 1:
		var n := int(ceil(float(trial.countdown)))
		if n > 0 and n != last_beep:
			_oneshot("beep", -9.0, 0.92 + float(3 - mini(n, 3)) * 0.06)
			last_beep = n
	if phase == 2 and prev_phase == 1:
		_oneshot("beep_go", -6.0, 1.0)
	if phase == 2 and int(trial.next_i) > last_ring:
		_oneshot("chime", -8.0, 1.0)
		last_ring = int(trial.next_i)
	if phase == 3 and prev_phase == 2:
		_oneshot("chime", -6.0, 1.22)
	if phase == 0:
		last_ring = 0
	prev_phase = phase


func _oneshot(id: String, db: float, pitch: float) -> void:
	var s = streams.get(id)
	if s == null or pool.is_empty():
		return
	var p: AudioStreamPlayer = pool[0]
	for c in pool:
		if not c.playing:
			p = c
			break
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.bus = "SFX"
	p.play()
