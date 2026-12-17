class_name NeedsComponent
extends Node
## Açlık, susuzluk ve uyku (0 = kritik, 100 = dolu) ile yaralanma.

signal changed

const HUNGER_PER_SEC := 0.22
const THIRST_PER_SEC := 0.32
const SLEEP_PER_SEC := 0.10

var hunger := 100.0
var thirst := 100.0
var sleep := 100.0
## Yara: "" / "leg" / "arm" / "head"
var injury := ""


func tick(delta: float, active_mult: float, night: float) -> void:
	hunger = maxf(0.0, hunger - HUNGER_PER_SEC * active_mult * delta)
	thirst = maxf(0.0, thirst - THIRST_PER_SEC * active_mult * delta)
	sleep = maxf(0.0, sleep - SLEEP_PER_SEC * (1.0 + night) * delta)
	changed.emit()


func eat(amount: float) -> void:
	hunger = minf(100.0, hunger + amount)
	changed.emit()


func drink(amount: float) -> void:
	thirst = minf(100.0, thirst + amount)
	changed.emit()


func rest(amount: float) -> void:
	sleep = minf(100.0, sleep + amount)
	changed.emit()


func injure(kind: String) -> void:
	injury = kind
	changed.emit()


func heal_injury() -> void:
	injury = ""
	changed.emit()


static func injury_name(kind: String) -> String:
	match kind:
		"leg":
			return "Bacak yaralı"
		"arm":
			return "Kol yaralı"
		"head":
			return "Baş darbesi"
	return ""
