class_name Buffs
extends RefCounted
## Yolda toplanan geçici güçlendirmeler.

const DURATION := 25.0
const KINDS := {
	"speed": {"name": "HIZ +%10", "short": "HIZ", "color": Color(0.3, 0.8, 1.0)},
	"power": {"name": "GÜÇ +%10", "short": "GÜÇ", "color": Color(1.0, 0.35, 0.3)},
	"jump": {"name": "ZIPLAMA +%20", "short": "ZIPLA", "color": Color(0.5, 1.0, 0.4)},
	"shield": {"name": "KALKAN", "short": "KALKAN", "color": Color(0.85, 0.85, 1.0)},
	"magnet": {"name": "MIKNATIS", "short": "MIKNATIS", "color": Color(1.0, 0.85, 0.2)},
	"gold2": {"name": "ALTIN x2", "short": "x2", "color": Color(1.0, 0.65, 0.1)},
	"stamina": {"name": "SINIRSIZ ENERJİ", "short": "ENERJİ", "color": Color(0.35, 1.0, 0.75)},
	"warm": {"name": "SICAK TUT", "short": "SICAK", "color": Color(1.0, 0.55, 0.2)},
}


static func ids() -> Array:
	return KINDS.keys()
