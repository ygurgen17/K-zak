class_name Shop
extends RefCounted
## Market: fiyatlar, ekipman modelleri ve geliştirmeler.
## Her yuvada (sürüş, mont, silah) birden çok model vardır; üst modeller
## altınla alınır ve kuşanılır.

const ITEM_PRICES := {
	ItemDB.FOOD: 30,
	ItemDB.LIGHTER: 40,
	ItemDB.WOOD: 20,
	ItemDB.MEDKIT: 60,
}

## Yuvalar ve sırayla modelleri. Değerler çarpan / doğrudan istatistiktir.
const SLOTS := {
	"ride": "Sürüş",
	"jacket": "Mont",
	"weapon": "Silah",
}

const MODELS := {
	# Snowboard: hızlı, çevik; ters inişte düşer
	"board_wood": {"slot": "ride", "sled": false, "name": "Ahşap Snowboard", "price": 0,
		"desc": "Başlangıç tahtası.", "friction": 1.0, "grip": 1.0, "turn": 1.0, "drag": 1.0},
	"board_carbon": {"slot": "ride", "sled": false, "name": "Karbon Snowboard", "price": 800,
		"desc": "Daha az sürtünme, daha iyi tutuş.", "friction": 0.85, "grip": 1.15, "turn": 1.1, "drag": 0.95},
	"board_pro": {"slot": "ride", "sled": false, "name": "Pro Snowboard", "price": 2000,
		"desc": "En hızlı ve en çevik tahta.", "friction": 0.7, "grip": 1.3, "turn": 1.2, "drag": 0.9},
	# Kızak: yavaş ama inişte devrilmez
	"sled_wood": {"slot": "ride", "sled": true, "name": "Tahta Kızak", "price": 600,
		"desc": "Yavaş ama çok dengeli: inişte devrilmez.", "friction": 1.0, "grip": 1.0, "turn": 1.0, "drag": 1.0},
	"sled_metal": {"slot": "ride", "sled": true, "name": "Metal Kızak", "price": 1200,
		"desc": "Daha hızlı, daha iyi dönüş.", "friction": 0.85, "grip": 1.12, "turn": 1.1, "drag": 0.93},
	"sled_race": {"slot": "ride", "sled": true, "name": "Yarış Kızağı", "price": 2500,
		"desc": "Kızakların en hızlısı.", "friction": 0.72, "grip": 1.25, "turn": 1.2, "drag": 0.86},
	# Mont: soğuk çarpanı
	"jacket_thin": {"slot": "jacket", "name": "İnce Mont", "price": 0,
		"desc": "Az korur.", "cold": 1.0},
	"jacket_winter": {"slot": "jacket", "name": "Kışlık Mont", "price": 500,
		"desc": "Üşüme %40 daha yavaş.", "cold": 0.6},
	"jacket_polar": {"slot": "jacket", "name": "Kutup Montu", "price": 1500,
		"desc": "Üşüme %70 daha yavaş.", "cold": 0.3},
	# Silah: vuruş hasarı ve menzil
	"weapon_stick": {"slot": "weapon", "name": "Sopa", "price": 0,
		"desc": "Hasar 1. Kurdu 2 vuruşta devirir.", "damage": 1, "reach": 2.8},
	"weapon_iceaxe": {"slot": "weapon", "name": "Buz Baltası", "price": 700,
		"desc": "Hasar 2. Kurdu tek vuruşta devirir.", "damage": 2, "reach": 3.0},
	"weapon_spear": {"slot": "weapon", "name": "Mızrak", "price": 1600,
		"desc": "Hasar 3, uzun menzil. Ayıya karşı en iyisi.", "damage": 3, "reach": 3.8},
}

const TOOLS := {
	"axe": {"name": "Balta", "price": 300, "desc": "Ağaç dibinde odun kes."},
	"shovel": {"name": "Kürek", "price": 0, "desc": "Kar kaz: çukursuz ateş yanmaz."},
}

const UPGRADES := {
	"energy": {"name": "Enerji", "max": 3, "base": 250, "desc": "+25 maksimum enerji"},
	"power": {"name": "Güç", "max": 3, "base": 300, "desc": "Gaz +%25, kazma ve kesme %20 hızlı"},
	"axe": {"name": "Balta", "max": 2, "base": 200, "desc": "Kesim başına +1 odun", "requires": "axe"},
	"shovel": {"name": "Kürek", "max": 2, "base": 150, "desc": "Daha hızlı kazma", "requires": "shovel"},
}

## Varsayılan (bedava) modeller.
const DEFAULTS := {"ride": "board_wood", "jacket": "jacket_thin", "weapon": "weapon_stick"}


static func item_price(id: String) -> int:
	return ITEM_PRICES[id]


static func model(id: String) -> Dictionary:
	return MODELS[id]


static func is_sled(id: String) -> bool:
	return MODELS[id].get("sled", false)


static func models_in(slot: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in MODELS:
		if MODELS[id]["slot"] == slot:
			out.append(id)
	return out


static func upgrade_price(id: String, current_level: int) -> int:
	return int(UPGRADES[id]["base"]) * (current_level + 1)


## Zıplama ödülü (altın). Yükseklik (m), kalkış hızı (m/s), yarım dönüş sayısı, seri.
static func jump_reward(height: float, takeoff_speed: float, halves: int, streak: int) -> int:
	if takeoff_speed < 11.1:  # 40 km/sa altı ödül yok
		return 0
	var base := 0
	if height >= 8.0:
		base = 100
	elif height >= 6.0:
		base = 50
	elif height >= 4.0:
		base = 25
	elif height >= 2.0:
		base = 10
	if base == 0:
		return 0
	var spin := 1.0
	match halves:
		0:
			spin = 1.0
		1:
			spin = 1.5
		2, 3:
			spin = 2.0
		_:
			spin = 4.0
	var series := 1.0
	if streak >= 5:
		series = 3.0
	elif streak >= 3:
		series = 2.0
	elif streak == 2:
		series = 1.5
	return int(round(base * spin * series))
