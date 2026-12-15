class_name Shop
extends RefCounted
## Market fiyatları ve ekipman / geliştirme tanımları.

const ITEM_PRICES := {
	ItemDB.FOOD: 15,
	ItemDB.LIGHTER: 20,
	ItemDB.WOOD: 10,
	ItemDB.MEDKIT: 30,
}

const EQUIPMENT := {
	"snowboard": {"name": "Snowboard", "price": 0, "desc": "Hızlı ve çevik. Ters inişte düşebilirsin."},
	"sled": {"name": "Kızak", "price": 120, "desc": "Daha yavaş ama çok dengeli: inişte devrilmez."},
	"axe": {"name": "Balta", "price": 60, "desc": "Ağaç dibinde odun kes."},
	"shovel": {"name": "Kürek", "price": 0, "desc": "Durunca kar kaz: çukur olmadan ateş yanmaz."},
}

const UPGRADES := {
	"energy": {"name": "Enerji", "max": 3, "base": 50, "desc": "+25 maksimum enerji"},
	"power": {"name": "Güç", "max": 3, "base": 60, "desc": "Gaz +%25, kazma ve kesme %20 daha hızlı"},
	"snowboard": {"name": "Snowboard", "max": 3, "base": 70, "desc": "Daha az sürtünme, daha iyi tutuş", "requires": "snowboard"},
	"sled": {"name": "Kızak", "max": 3, "base": 70, "desc": "Daha hızlı ve daha iyi dönüş", "requires": "sled"},
	"axe": {"name": "Balta", "max": 2, "base": 50, "desc": "Kesim başına +1 odun", "requires": "axe"},
	"shovel": {"name": "Kürek", "max": 2, "base": 40, "desc": "Daha hızlı kazma", "requires": "shovel"},
}


static func item_price(id: String) -> int:
	return ITEM_PRICES[id]


static func equipment_price(id: String) -> int:
	return EQUIPMENT[id]["price"]


static func upgrade_price(id: String, current_level: int) -> int:
	return int(UPGRADES[id]["base"]) * (current_level + 1)
