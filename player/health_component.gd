class_name HealthComponent
extends Node
## Karakterin canı. Hasar kaynağı (düşüş, çarpma, ileride açlık/soğuk)
## fark etmeksizin tek giriş noktası burasıdır.

signal changed(current: float, maximum: float)
signal died

@export var max_health := 100.0
var current := 100.0
var is_dead := false
## Kalkan açıkken dış hasar (hayvan, avcı, çarpma, düşme) işlemez.
var shield := false
const SHIELDED := ["animal", "hunter", "collision", "landing", "obstacle", "injury", "tree", "rock"]


func _ready() -> void:
	current = max_health


func damage(amount: float, source: String = "") -> void:
	if is_dead or amount <= 0.0:
		return
	if shield and source in SHIELDED:
		return
	if Profile.hard and source in ["animal", "hunter"]:
		amount *= 1.5
	current = maxf(0.0, current - amount)
	changed.emit(current, max_health)
	EventBus.player_damaged.emit(amount, source)
	if current <= 0.0:
		is_dead = true
		died.emit()
		EventBus.player_died.emit()


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0 or current >= max_health:
		return
	current = minf(max_health, current + amount)
	changed.emit(current, max_health)


func ratio() -> float:
	return current / max_health
