extends Node
## Bölümler ve bölümler arası taşınan durum (can, enerji, envanter).

const LEVELS := [
	{
		"name": "1. Bölüm: Zirve",
		"seed": 1337,
		"forest_bias": 0.0,
		"pickup_spacing": Vector2(32.0, 55.0),
		"wolf_spacing": 280.0,
		"bear_spacing": 600.0,
		"dusk": false,
	},
	{
		"name": "2. Bölüm: Karanlık Orman",
		"seed": 4242,
		"forest_bias": 0.18,
		"pickup_spacing": Vector2(30.0, 50.0),
		"wolf_spacing": 220.0,
		"bear_spacing": 420.0,
		"dusk": true,
	},
]

var level_index := 0
## Bir sonraki bölüme taşınan durum. Boşsa karakter sıfırdan başlar.
var carry := {}


func _ready() -> void:
	# Test/geliştirme için: --level=2 ile doğrudan bölüm açılır.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			level_index = clampi(int(a.split("=")[1]) - 1, 0, LEVELS.size() - 1)


func level() -> Dictionary:
	return LEVELS[level_index]


func has_next() -> bool:
	return level_index < LEVELS.size() - 1
