class_name ItemDB
extends RefCounted
## Eşya tanımları. Yeni eşya eklemek için buraya bir kayıt eklemek yeterli.

const FOOD := "food"
const MEDKIT := "medkit"
const LIGHTER := "lighter"
const WOOD := "wood"
const MEAT := "meat"
const WATER := "water"
const TEA := "tea"
const BANDAGE := "bandage"
const REPAIR := "repair_kit"
const TRAP := "trap"

## energy/health: anında; hunger/thirst: ihtiyaç; warm: sıcaklık; weight: kg
const ITEMS := {
	FOOD: {"name": "Konserve", "short": "Besin", "color": Color(0.85, 0.32, 0.2), "energy": 35.0, "health": 10.0, "hunger": 40.0, "thirst": 0.0, "warm": 0.0, "weight": 0.5},
	MEDKIT: {"name": "İlk yardım", "short": "Can", "color": Color(0.92, 0.18, 0.2), "energy": 0.0, "health": 40.0, "hunger": 0.0, "thirst": 0.0, "warm": 0.0, "weight": 1.0},
	LIGHTER: {"name": "Çakmak", "short": "Çakmak", "color": Color(1.0, 0.78, 0.1), "energy": 0.0, "health": 0.0, "hunger": 0.0, "thirst": 0.0, "warm": 0.0, "weight": 0.1},
	WOOD: {"name": "Odun", "short": "Odun", "color": Color(0.55, 0.36, 0.2), "energy": 0.0, "health": 0.0, "hunger": 0.0, "thirst": 0.0, "warm": 0.0, "weight": 2.0},
	MEAT: {"name": "Et", "short": "Et", "color": Color(0.75, 0.2, 0.25), "energy": 50.0, "health": 20.0, "hunger": 60.0, "thirst": 0.0, "warm": 0.0, "weight": 1.5},
	WATER: {"name": "Su", "short": "Su", "color": Color(0.3, 0.6, 0.95), "energy": 5.0, "health": 0.0, "hunger": 0.0, "thirst": 45.0, "warm": 0.0, "weight": 1.0},
	TEA: {"name": "Sıcak çay", "short": "Çay", "color": Color(0.7, 0.4, 0.15), "energy": 10.0, "health": 0.0, "hunger": 0.0, "thirst": 30.0, "warm": 35.0, "weight": 1.0},
	BANDAGE: {"name": "Sargı", "short": "Sargı", "color": Color(0.9, 0.88, 0.82), "energy": 0.0, "health": 10.0, "hunger": 0.0, "thirst": 0.0, "warm": 0.0, "weight": 0.2},
	TRAP: {"name": "Kapan", "short": "Kapan", "color": Color(0.5, 0.5, 0.55), "energy": 0.0, "health": 0.0, "hunger": 0.0, "thirst": 0.0, "warm": 0.0, "weight": 2.0},
	REPAIR: {"name": "Tamir kiti", "short": "Tamir", "color": Color(0.45, 0.5, 0.55), "energy": 0.0, "health": 0.0, "hunger": 0.0, "thirst": 0.0, "warm": 0.0, "weight": 2.0},
}

## Envanter yuvalarında gösterilen sıra.
const SLOTS := [FOOD, MEAT, WATER, TEA, MEDKIT, BANDAGE, REPAIR, TRAP, LIGHTER, WOOD]


static func weight(id: String) -> float:
	return ITEMS[id]["weight"]


static func display_name(id: String) -> String:
	return ITEMS[id]["name"]


static func color(id: String) -> Color:
	return ITEMS[id]["color"]
