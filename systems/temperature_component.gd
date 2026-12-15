class_name TemperatureComponent
extends Node
## Vücut sıcaklığı (0..100). Kayarken ve rüzgârda düşer; çukurda, ateş
## başında ve kulübede yükselir. Mont soğuğu yavaşlatır.

signal changed(current: float, maximum: float)

const MAX := 100.0
## Bu değerin altında titreme başlar.
const SHIVER_AT := 30.0

var current := MAX


func change(amount: float) -> void:
	var before := current
	current = clampf(current + amount, 0.0, MAX)
	if not is_equal_approx(before, current):
		changed.emit(current, MAX)


## 0 (normal) .. 1 (donuyor) titreme şiddeti.
func shiver() -> float:
	return clampf((SHIVER_AT - current) / SHIVER_AT, 0.0, 1.0)


func is_freezing() -> bool:
	return current <= 0.0
