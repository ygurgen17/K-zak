class_name Shop
extends RefCounted
## Market: fiyatlar, ekipman modelleri ve geliştirmeler.
## Her yuvada (sürüş, mont, silah) birden çok model vardır; üst modeller
## altınla alınır ve kuşanılır.

const ITEM_PRICES := {
	ItemDB.FOOD: 20,
	ItemDB.LIGHTER: 30,
	ItemDB.WOOD: 15,
	ItemDB.MEDKIT: 40,
	ItemDB.WATER: 10,
	ItemDB.BANDAGE: 25,
	ItemDB.REPAIR: 50,
	ItemDB.TRAP: 40,
}

## Yuvalar ve sırayla modelleri. Değerler çarpan / doğrudan istatistiktir.
const SLOTS := {
	"ride": "Sürüş",
	"jacket": "Mont",
	"weapon": "Silah",
	"helmet": "Kask",
	"gloves": "Eldiven",
}

const MODELS := {
	# Snowboard: hızlı, çevik; ters inişte düşer
	"board_wood": {"slot": "ride", "sled": false, "name": "Ahşap Snowboard", "price": 0,
		"desc": "Başlangıç tahtası.", "friction": 1.0, "grip": 1.0, "turn": 1.0, "drag": 1.0},
	"board_carbon": {"slot": "ride", "sled": false, "name": "Karbon Snowboard", "price": 550,
		"desc": "Daha az sürtünme, daha iyi tutuş.", "friction": 0.85, "grip": 1.15, "turn": 1.1, "drag": 0.95},
	"board_pro": {"slot": "ride", "sled": false, "name": "Pro Snowboard", "price": 1400,
		"desc": "En hızlı ve en çevik tahta.", "friction": 0.7, "grip": 1.3, "turn": 1.2, "drag": 0.9},
	# Kızak: yavaş ama inişte devrilmez
	"sled_wood": {"slot": "ride", "sled": true, "name": "Tahta Kızak", "price": 400,
		"desc": "Yavaş ama çok dengeli: inişte devrilmez.", "friction": 1.0, "grip": 1.0, "turn": 1.0, "drag": 1.0},
	"sled_metal": {"slot": "ride", "sled": true, "name": "Metal Kızak", "price": 850,
		"desc": "Daha hızlı, daha iyi dönüş.", "friction": 0.85, "grip": 1.12, "turn": 1.1, "drag": 0.93},
	"sled_race": {"slot": "ride", "sled": true, "name": "Yarış Kızağı", "price": 1750,
		"desc": "Kızakların en hızlısı.", "friction": 0.72, "grip": 1.25, "turn": 1.2, "drag": 0.86},
	# Kayak: keskin dönüş, iyi tutuş; ters inişte düşer
	"ski_basic": {"slot": "ride", "sled": false, "ski": true, "name": "Kayak", "price": 300,
		"desc": "Keskin dönüş, güçlü tutuş. Orta hız.", "friction": 1.0, "grip": 1.0, "turn": 1.0, "drag": 1.0},
	"ski_pro": {"slot": "ride", "sled": false, "ski": true, "name": "Pro Kayak", "price": 900,
		"desc": "Yarış kayağı: hızlı ve çok çevik.", "friction": 0.8, "grip": 1.2, "turn": 1.15, "drag": 0.9},
	# Mont: soğuk çarpanı
	"jacket_thin": {"slot": "jacket", "name": "İnce Mont", "price": 0,
		"desc": "Az korur.", "cold": 1.0},
	"jacket_winter": {"slot": "jacket", "name": "Kışlık Mont", "price": 350,
		"desc": "Üşüme %40 daha yavaş.", "cold": 0.6},
	"jacket_polar": {"slot": "jacket", "name": "Kutup Montu", "price": 1000,
		"desc": "Üşüme %70 daha yavaş.", "cold": 0.3},
	# Kask: düşüş hasarı çarpanı
	"helmet_none": {"slot": "helmet", "name": "Kasksız", "price": 0, "desc": "Koruma yok.", "crash": 1.0},
	"helmet_basic": {"slot": "helmet", "name": "Kask", "price": 300, "desc": "Düşüş hasarı %40 az.", "crash": 0.6},
	"helmet_pro": {"slot": "helmet", "name": "Pro kask", "price": 800, "desc": "Düşüş hasarı %60 az, baş yarası yok.", "crash": 0.4, "no_head": true},
	# Eldiven: soğuk ve vuruş
	"gloves_none": {"slot": "gloves", "name": "Eldivensiz", "price": 0, "desc": "Eller üşür.", "cold": 1.0, "dmg": 0},
	"gloves_winter": {"slot": "gloves", "name": "Kışlık eldiven", "price": 250, "desc": "Üşüme %15 az.", "cold": 0.85, "dmg": 0},
	"gloves_combat": {"slot": "gloves", "name": "Savaş eldiveni", "price": 600, "desc": "Üşüme %25 az, vuruş +1.", "cold": 0.75, "dmg": 1},
	# Silah: vuruş hasarı ve menzil
	"weapon_stick": {"slot": "weapon", "name": "Sopa", "price": 0,
		"desc": "Hasar 1. Kurdu 2 vuruşta devirir.", "damage": 1, "reach": 2.8},
	"weapon_iceaxe": {"slot": "weapon", "name": "Buz Baltası", "price": 450,
		"desc": "Hasar 2. Kurdu tek vuruşta devirir.", "damage": 2, "reach": 3.0},
	"weapon_bow": {"slot": "weapon", "name": "Ok ve yay", "price": 900,
		"desc": "Uzaktan vur: 40 m menzil, hasar 2.", "damage": 2, "reach": 40.0, "ranged": true},
	"weapon_spear": {"slot": "weapon", "name": "Mızrak", "price": 1100,
		"desc": "Hasar 3, uzun menzil. Ayıya karşı en iyisi.", "damage": 3, "reach": 3.8},
}

const TOOLS := {
	"axe": {"name": "Balta", "price": 200, "desc": "Ağaç dibinde odun kes."},
	"shovel": {"name": "Kürek", "price": 0, "desc": "Kar kaz: çukursuz ateş yanmaz."},
	"canteen": {"name": "Matara", "price": 100, "desc": "Ateşte kar eritip su yap (3 yudum)."},
	"thermos": {"name": "Termos", "price": 150, "desc": "Ateşte sudan sıcak çay demle: susuzluk ve ısınma."},
	"dog": {"name": "Köpek: Karabaş", "price": 600, "desc": "Yanında koşar, tehlikeyi havlayarak haber verir, eşya bulur, saldırana ısırır. (Yolculuk 1'i bitirince bedava)"},
}

const UPGRADES := {
	"energy": {"name": "Enerji", "max": 3, "base": 170, "desc": "+25 maksimum enerji"},
	"power": {"name": "Güç", "max": 3, "base": 200, "desc": "Gaz +%25, kazma ve kesme %20 hızlı"},
	"axe": {"name": "Balta", "max": 2, "base": 140, "desc": "Kesim başına +1 odun", "requires": "axe"},
	"shovel": {"name": "Kürek", "max": 2, "base": 100, "desc": "Daha hızlı kazma", "requires": "shovel"},
	"bag": {"name": "Sırt çantası", "max": 3, "base": 120, "desc": "+10 kg taşıma kapasitesi"},
}

## Varsayılan (bedava) modeller.
const DEFAULTS := {"ride": "board_wood", "jacket": "jacket_thin", "weapon": "weapon_stick", "helmet": "helmet_none", "gloves": "gloves_none"}


static func item_price(id: String) -> int:
	return ITEM_PRICES[id]


static func model(id: String) -> Dictionary:
	return MODELS[id]


static func is_sled(id: String) -> bool:
	return MODELS[id].get("sled", false)


static func is_ski(id: String) -> bool:
	return MODELS[id].get("ski", false)


static func models_in(slot: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in MODELS:
		if MODELS[id]["slot"] == slot:
			out.append(id)
	return out


static func upgrade_price(id: String, current_level: int) -> int:
	return int(UPGRADES[id]["base"]) * (current_level + 1)


## Zıplama ödülü (altın). Yükseklik (m), kalkış hızı (m/s), yarım dönüş,
## tam takla sayısı, seri.
static func jump_reward(height: float, takeoff_speed: float, halves: int, streak: int, flips := 0) -> int:
	if takeoff_speed < 5.5:  # ~20 km/sa altı ödül yok
		return 0
	var base := 0
	if height >= 9.0:
		base = 150
	elif height >= 7.0:
		base = 80
	elif height >= 5.0:
		base = 40
	elif height >= 3.0:
		base = 20
	elif height >= 2.0:
		base = 10
	elif height >= 1.0:
		base = 3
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
	var flip := pow(3.0, flips)  # Her tam takla ×3
	var series := 1.0
	if streak >= 5:
		series = 3.0
	elif streak >= 3:
		series = 2.0
	elif streak == 2:
		series = 1.5
	return int(round(base * spin * flip * series))
