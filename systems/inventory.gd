class_name Inventory
extends Node
## Sırt çantası: eşya sayıları.

signal changed

var counts := {ItemDB.FOOD: 1, ItemDB.MEDKIT: 0, ItemDB.LIGHTER: 0, ItemDB.WOOD: 0, ItemDB.MEAT: 0}


func total_weight() -> float:
	var w := 0.0
	for id: String in counts:
		if ItemDB.ITEMS.has(id):
			w += ItemDB.weight(id) * counts[id]
	return w


func add(id: String, amount := 1) -> void:
	counts[id] = counts.get(id, 0) + amount
	changed.emit()


func has(id: String) -> bool:
	return counts.get(id, 0) > 0


func take(id: String) -> bool:
	if not has(id):
		return false
	counts[id] -= 1
	changed.emit()
	return true


func count(id: String) -> int:
	return counts.get(id, 0)
