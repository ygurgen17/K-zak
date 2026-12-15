class_name EnergyComponent
extends Node
## Enerji: kaydıkça, gaz verdikçe ve zıpladıkça azalır;
## yemek, dinlenme ve ateş başında yenilenir.

signal changed(current: float, maximum: float)

@export var max_energy := 100.0
var current := 100.0


func drain(amount: float) -> void:
	if amount <= 0.0 or current <= 0.0:
		return
	current = maxf(0.0, current - amount)
	changed.emit(current, max_energy)


func restore(amount: float) -> void:
	if amount <= 0.0 or current >= max_energy:
		return
	current = minf(max_energy, current + amount)
	changed.emit(current, max_energy)


func ratio() -> float:
	return current / max_energy


func is_empty() -> bool:
	return current <= 0.0
