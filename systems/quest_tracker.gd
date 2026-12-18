class_name QuestTracker
extends Node
## Yaşlı dağcının görevleri. Kulübede alınır, herhangi bir kulübede teslim
## edilir. Olayları EventBus'tan dinler.

const QUESTS := [
	{"id": "wood", "text": "Bana 2 odun getir.", "need": 2, "reward": 80},
	{"id": "wolves", "text": "3 kurt avla.", "need": 3, "reward": 150},
	{"id": "fire", "text": "Dışarıda çukur kazıp ateş yak.", "need": 1, "reward": 60},
	{"id": "jumps", "text": "Altın kazandıran 4 zıplama yap.", "need": 4, "reward": 100},
	{"id": "deer", "text": "Bir geyik ya da karaca avla.", "need": 1, "reward": 90},
	{"id": "gold", "text": "Yoldan 25 altın topla.", "need": 25, "reward": 70},
	{"id": "boar", "text": "2 yaban domuzu avla.", "need": 2, "reward": 140},
	{"id": "bear", "text": "Bir ayı avla.", "need": 1, "reward": 200},
	{"id": "fox", "text": "Yiyeceğimi çalan bir tilkiyi avla.", "need": 1, "reward": 100},
	{"id": "rabbit", "text": "2 tavşan avla.", "need": 2, "reward": 70},
	{"id": "eagle", "text": "Bir kartal düşür.", "need": 1, "reward": 160},
	{"id": "hunter", "text": "2 kaçak avcıyı etkisiz hale getir.", "need": 2, "reward": 220},
	{"id": "wolves5", "text": "5 kurt avla.", "need": 5, "reward": 260},
	{"id": "flips", "text": "3 takla at.", "need": 3, "reward": 130},
	{"id": "spins", "text": "360° ya da daha fazla 3 dönüş yap.", "need": 3, "reward": 120},
	{"id": "buffs", "text": "3 güçlendirme topla.", "need": 3, "reward": 90},
]

signal completed

## Etkin görev: {"id","text","need","reward","progress"} ya da boş.
var active := {}


func _ready() -> void:
	active = GameSession.quest
	EventBus.animal_killed.connect(func(n: String, _g: int) -> void:
		var ids := {"Kurt": ["wolves", "wolves5"], "Geyik": ["deer"], "Karaca": ["deer"], "Yaban domuzu": ["boar"],
			"Ayı": ["bear"], "Tilki": ["fox"], "Tavşan": ["rabbit"], "Kartal": ["eagle"], "Avcı": ["hunter"]}
		for id: String in ids.get(n, []):
			_progress(id))
	EventBus.trick_landed.connect(func(t: String) -> void:
		if t.contains("takla"):
			_progress("flips", maxi(1, t.right(1).to_int()) if t.contains(" x") else 1)
		elif t.ends_with("°") and t.to_int() >= 360:
			_progress("spins"))
	EventBus.buff_picked.connect(func(_k: String) -> void: _progress("buffs"))
	EventBus.fire_lit.connect(func(_p: Vector3) -> void: _progress("fire"))
	EventBus.jump_rewarded.connect(func(_g: int, _h: float, _i: String) -> void: _progress("jumps"))
	EventBus.gold_picked.connect(func(a: int) -> void: _progress("gold", a))


func offer(seed_value: int) -> Dictionary:
	var q: Dictionary = QUESTS[seed_value % QUESTS.size()].duplicate()
	q["progress"] = 0
	return q


func accept(q: Dictionary) -> void:
	active = q
	GameSession.quest = active
	EventBus.message.emit("Görev alındı: " + q["text"])


func is_done() -> bool:
	if active.is_empty():
		return false
	return int(active["progress"]) >= int(active["need"])


## Teslim et. "wood" görevi çantadan odun alır.
func turn_in(player: Player) -> bool:
	if active.is_empty():
		return false
	if active["id"] == "wood":
		if player.inventory.count(ItemDB.WOOD) < int(active["need"]):
			EventBus.message.emit("Yeterli odunun yok")
			return false
		for i in int(active["need"]):
			player.inventory.take(ItemDB.WOOD)
	elif not is_done():
		return false
	Profile.add_gold(active["reward"])
	Profile.add_xp(60)
	EventBus.message.emit("Görev tamam: +%d altın" % active["reward"])
	Sfx.play("buy", -2.0)
	active = {}
	GameSession.quest = active
	completed.emit()
	return true


func status_text() -> String:
	if active.is_empty():
		return "Görev yok"
	if active["id"] == "wood":
		return "%s (odun çantanda)" % active["text"]
	return "%s  %d/%d" % [active["text"], mini(active["progress"], active["need"]), active["need"]]


func _progress(id: String, amount := 1) -> void:
	if active.is_empty() or active["id"] != id:
		return
	var was_done := is_done()
	active["progress"] = int(active["progress"]) + amount
	if is_done() and not was_done:
		EventBus.message.emit("Görev tamamlandı! Bir kulübede teslim et")
