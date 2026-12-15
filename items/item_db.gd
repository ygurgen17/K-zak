class_name ItemDB
extends RefCounted
## Eşya tanımları. Yeni eşya eklemek için buraya bir kayıt eklemek yeterli.

const FOOD := "food"
const MEDKIT := "medkit"
const LIGHTER := "lighter"
const WOOD := "wood"
const MEAT := "meat"

const ITEMS := {
	FOOD: {"name": "Konserve", "short": "Besin", "color": Color(0.85, 0.32, 0.2), "energy": 35.0, "health": 10.0},
	MEDKIT: {"name": "İlk yardım", "short": "Can", "color": Color(0.92, 0.18, 0.2), "energy": 0.0, "health": 40.0},
	LIGHTER: {"name": "Çakmak", "short": "Çakmak", "color": Color(1.0, 0.78, 0.1), "energy": 0.0, "health": 0.0},
	WOOD: {"name": "Odun", "short": "Odun", "color": Color(0.55, 0.36, 0.2), "energy": 0.0, "health": 0.0},
	MEAT: {"name": "Et", "short": "Et", "color": Color(0.75, 0.2, 0.25), "energy": 50.0, "health": 20.0},
}


static func display_name(id: String) -> String:
	return ITEMS[id]["name"]


static func color(id: String) -> Color:
	return ITEMS[id]["color"]
