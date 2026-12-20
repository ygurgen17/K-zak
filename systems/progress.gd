class_name Progress
extends Node
## Başarımlar, günlük görevler ve bölüm yıldızları.
## Oyun olaylarını dinler, istatistikleri profile işler.

const ACHIEVEMENTS := {
	"first_flip": {"name": "İlk takla", "desc": "Havada tam takla at", "gold": 50},
	"jump_7": {"name": "Uçan adam", "desc": "7 m yükseğe zıpla", "gold": 100},
	"wolves_10": {"name": "Kurt avcısı", "desc": "10 kurt avla", "gold": 150},
	"bear_1": {"name": "Ayı avcısı", "desc": "Bir ayı avla", "gold": 120},
	"fires_5": {"name": "Kampçı", "desc": "5 kez ateş yak", "gold": 80},
	"finish_1": {"name": "Zirveden inen", "desc": "İlk bölümü bitir", "gold": 50},
	"finish_all": {"name": "Dağın efendisi", "desc": "Tüm bölümleri bitir", "gold": 300},
	"yeti": {"name": "Yeti'den kaçan", "desc": "Yeti Kaçışı bölümünü bitir", "gold": 200},
	"rich": {"name": "Zengin", "desc": "2000 altına ulaş", "gold": 100},
	"marathon": {"name": "Maratoncu", "desc": "Sonsuz modda 5 km git", "gold": 200},
	"stars_9": {"name": "Mükemmel", "desc": "Toplam 9 yıldız topla", "gold": 300},
	"quests_5": {"name": "Dağcının dostu", "desc": "5 dağcı görevi tamamla", "gold": 150},
	"boss": {"name": "Boss avcısı", "desc": "Kurt Lideri ya da Dev Ayı'yı yen", "gold": 250},
	"journey": {"name": "Köye vardın", "desc": "Yolculuğun 3 bölümünü bitir", "gold": 300},
	"level_10": {"name": "Tecrübeli", "desc": "10. seviyeye ulaş", "gold": 200},
	"level_20": {"name": "Efsane", "desc": "20. seviyeye ulaş", "gold": 500},
	"boars_5": {"name": "Domuz avcısı", "desc": "5 yaban domuzu avla", "gold": 120},
	"buffs_20": {"name": "Güç toplayıcı", "desc": "20 güçlendirme topla", "gold": 150},
}

## Günlük görev havuzu: id, metin, hedef, ödül
const DAILY_POOL := [
	["wolves", "%d kurt avla", 3, 100],
	["jumps", "%d altınlı zıplama yap", 8, 80],
	["flips", "%d takla at", 2, 120],
	["gold", "Yoldan %d altın topla", 60, 80],
	["fires", "%d ateş yak", 1, 60],
	["distance", "%d m kay", 3000, 100],
	["deer", "%d geyik/karaca avla", 1, 70],
	["boars", "%d yaban domuzu avla", 2, 110],
	["buffs", "%d güçlendirme topla", 3, 70],
	["kills", "%d hayvan avla", 6, 120],
]

## Bölüm yıldız hedefleri: süre (sn), koşuda kazanılan altın
const STAR_GOALS := [[170.0, 150], [190.0, 200], [200.0, 200], [190.0, 220], [210.0, 250], [230.0, 250]]

## Bu koşuda kazanılan altın (yıldız için)
var run_gold := 0
var _last_z := 0.0
var _xp_dist := 0.0
var player: Player


func _ready() -> void:
	_ensure_daily()
	EventBus.animal_killed.connect(func(n: String, g: int) -> void:
		run_gold += g
		Profile.add_xp(12 + g / 2)
		if n != "Avcı":
			_daily("kills")
		if n == "KURT LİDERİ" or n == "DEV AYI":
			unlock("boss")
		if n == "Yaban domuzu":
			_stat("boars")
			_daily("boars")
			if int(Profile.stats.get("boars", 0)) >= 5:
				unlock("boars_5")
		if n == "Kurt":
			_stat("wolves")
			_daily("wolves")
		elif n == "Ayı":
			_stat("bears")
			unlock("bear_1")
		elif n == "Geyik" or n == "Karaca":
			_daily("deer"))
	EventBus.jump_rewarded.connect(func(g: int, h: float, info: String) -> void:
		run_gold += g
		Profile.add_xp(3 + g / 3)
		_daily("jumps")
		if h >= 7.0:
			unlock("jump_7")
		if info.contains("takla"):
			unlock("first_flip")
			_daily("flips"))
	EventBus.gold_picked.connect(func(a: int) -> void:
		run_gold += a
		_daily("gold", a))
	EventBus.fire_lit.connect(func(_p: Vector3) -> void:
		_stat("fires")
		_daily("fires"))
	EventBus.buff_picked.connect(func(_k: String) -> void:
		Profile.add_xp(5)
		_stat("buffs")
		_daily("buffs")
		if int(Profile.stats.get("buffs", 0)) >= 20:
			unlock("buffs_20"))
	EventBus.level_up.connect(func(l: int) -> void:
		if l >= 10:
			unlock("level_10")
		if l >= 20:
			unlock("level_20"))
	Profile.changed.connect(func() -> void:
		if Profile.gold >= 2000:
			unlock("rich"))


func _physics_process(_d: float) -> void:
	if player == null or not player.mounted:
		if player:
			_last_z = player.physics.pos.z
		return
	var dz := player.physics.pos.z - _last_z
	_last_z = player.physics.pos.z
	if dz > 0.0 and dz < 5.0:
		_daily("distance", dz)
		_xp_dist += dz
		if _xp_dist >= 100.0:
			_xp_dist -= 100.0
			Profile.add_xp(4)


# ---------------------------------------------------------------- Başarımlar

func unlock(id: String) -> void:
	if Profile.achievements.get(id, false):
		return
	Profile.achievements[id] = true
	var a: Dictionary = ACHIEVEMENTS[id]
	Profile.add_gold(a["gold"])
	EventBus.message.emit("BAŞARIM: %s  (+%d altın)" % [a["name"], a["gold"]])
	Sfx.play("buy", 0.0)
	Sfx.vibrate(150)


func _stat(key: String, amount := 1) -> void:
	Profile.stats[key] = Profile.stats.get(key, 0) + amount
	Profile.mark_changed()
	if Profile.stats.get("wolves", 0) >= 10:
		unlock("wolves_10")
	if Profile.stats.get("fires", 0) >= 5:
		unlock("fires_5")
	if Profile.stats.get("quests", 0) >= 5:
		unlock("quests_5")


func quest_done() -> void:
	_stat("quests")


# ---------------------------------------------------------------- Yıldızlar

## Bölüm sonu: kazanılan yıldız sayısı (1..3) ve kaydı.
func finish_level(index: int, time_s: float) -> int:
	var goals: Array = STAR_GOALS[index]
	var stars := 1
	if time_s <= goals[0]:
		stars += 1
	if run_gold >= goals[1]:
		stars += 1
	var key := str(index)
	if stars > Profile.stars.get(key, 0):
		Profile.stars[key] = stars
		Profile.mark_changed()
	if index == 0:
		unlock("finish_1")
	if index == 2:
		unlock("yeti")
	var all_done := true
	var total := 0
	for i in GameSession.LEVELS.size():
		var s: int = Profile.stars.get(str(i), 0)
		total += s
		if s == 0:
			all_done = false
	if all_done:
		unlock("finish_all")
	if total >= 9:
		unlock("stars_9")
	return stars


static func star_text(n: int) -> String:
	return "★".repeat(n) + "☆".repeat(3 - n)


# ---------------------------------------------------------------- Günlük

func _today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]


func _ensure_daily() -> void:
	var today := _today()
	if Profile.daily.get("date", "") == today:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(today)
	var pool := DAILY_POOL.duplicate()
	var tasks := []
	for i in 3:
		var t: Array = pool.pop_at(rng.randi() % pool.size())
		tasks.append({"id": t[0], "text": t[1] % t[2], "need": t[2], "reward": t[3], "progress": 0.0, "claimed": false})
	Profile.daily = {"date": today, "tasks": tasks}
	Profile.mark_changed()


func _daily(id: String, amount := 1.0) -> void:
	for t: Dictionary in Profile.daily.get("tasks", []):
		if t["id"] == id and not t["claimed"]:
			var was: bool = t["progress"] >= t["need"]
			t["progress"] = float(t["progress"]) + amount
			if not was and t["progress"] >= t["need"]:
				EventBus.message.emit("Günlük görev tamam: %s" % t["text"])
	Profile.mark_changed()


static func claim_daily(index: int) -> bool:
	var tasks: Array = Profile.daily.get("tasks", [])
	if index >= tasks.size():
		return false
	var t: Dictionary = tasks[index]
	if t["claimed"] or t["progress"] < t["need"]:
		return false
	t["claimed"] = true
	Profile.add_gold(t["reward"])
	EventBus.purchased.emit("daily")
	return true
