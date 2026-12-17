extends Node
## Ses yöneticisi. Tek seferlik sesler için oynatıcı havuzu,
## döngüler için hazır akışlar sağlar. Oyun olaylarını dinleyip ses çalar.

const LOOPS := ["wind", "slide", "fire"]
const NAMES := ["wind", "slide", "fire", "coin", "pickup", "jump", "land", "crash", "howl",
	"bite", "roar", "dig", "chop", "ignite", "buy", "click", "eat", "shot", "bow"]

var streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n: String in NAMES:
		var s := load("res://audio/%s.wav" % n) as AudioStreamWAV
		if s == null:
			continue
		if n in LOOPS:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length() * s.mix_rate)
		streams[n] = s
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)

	EventBus.item_picked.connect(func(_id: String, _a: int) -> void: play("pickup", -4.0))
	EventBus.gold_picked.connect(func(_a: int) -> void: play("coin", -8.0, 0.08))
	EventBus.player_crashed.connect(func(_s: String) -> void: play("crash", -2.0))
	EventBus.player_landed.connect(func(impact: float) -> void:
		if impact > 3.0:
			play("land", clampf(-14.0 + impact, -14.0, -2.0)))
	EventBus.fire_lit.connect(func(_p: Vector3) -> void: play("ignite", -2.0))
	EventBus.purchased.connect(func(_id: String) -> void: play("buy", -4.0))
	EventBus.player_crashed.connect(func(_s: String) -> void: vibrate(220))
	EventBus.player_damaged.connect(func(amount: float, source: String) -> void:
		if amount >= 5.0 and source != "cold" and source != "exhaustion":
			vibrate(90))
	EventBus.jump_rewarded.connect(func(_g: int, _h: float, _i: String) -> void: vibrate(40))
	EventBus.animal_killed.connect(func(_n: String, _g: int) -> void: vibrate(60))


## Kısa titreşim (ayarlardan kapatılabilir).
func vibrate(ms: int) -> void:
	if Profile.vibrate_on and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


## Tek seferlik ses. pitch_var: rastgele perde sapması.
func play(name: String, volume_db := 0.0, pitch_var := 0.05) -> void:
	if not streams.has(name):
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = streams[name]
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


## Konumlu ses (uzaklaştıkça kısılır).
func play_at(name: String, at: Vector3, volume_db := 0.0, parent: Node = null) -> void:
	if not streams.has(name):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = streams[name]
	p.volume_db = volume_db
	p.unit_size = 12.0
	p.max_distance = 120.0
	p.pitch_scale = 1.0 + randf_range(-0.06, 0.06)
	(parent if parent else get_tree().current_scene).add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()


## Döngü oynatıcısı oluşturur (sahibi düğüme eklenir).
func make_loop(name: String, owner_node: Node, positional := false) -> Node:
	var p: Node
	if positional:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 6.0
		p3.max_distance = 40.0
		p = p3
	else:
		p = AudioStreamPlayer.new()
	p.set("stream", streams.get(name))
	p.set("autoplay", false)
	owner_node.add_child(p)
	return p
