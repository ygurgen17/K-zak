extends Node
## Bölümler, kontrol noktası ve bölümler arası taşınan durum.

const LEVELS := [
	{
		"name": "1. Bölüm: Zirve",
		"seed": 1337,
		"forest_bias": 0.0,
		"pickup_spacing": Vector2(32.0, 55.0),
		"wolf_spacing": 280.0,
		"bear_spacing": 600.0,
		"deer_spacing": 260.0,
		"cold": 0.7,
		"start_hour": 9.0,
		"storm_interval": 170.0,
		"avalanches": [1500.0],
		"rabbit_spacing": 260.0,
		"fox_spacing": 600.0,
		"dusk": false,
		"night": false,
		"yeti": false,
		"ambush": false,
	},
	{
		"name": "2. Bölüm: Karanlık Orman",
		"seed": 4242,
		"forest_bias": 0.18,
		"pickup_spacing": Vector2(30.0, 50.0),
		"wolf_spacing": 220.0,
		"bear_spacing": 420.0,
		"deer_spacing": 300.0,
		"cold": 1.2,
		"start_hour": 15.5,
		"storm_interval": 95.0,
		"avalanches": [800.0, 1750.0],
		"boar_spacing": 700.0,
		"eagle_spacing": 900.0,
		"fox_spacing": 500.0,
		"dusk": true,
		"night": false,
		"yeti": false,
		"ambush": false,
	},
	{
		"name": "3. Bölüm: Yeti Kaçışı",
		"seed": 777,
		"forest_bias": 0.08,
		"pickup_spacing": Vector2(35.0, 60.0),
		"wolf_spacing": 9999.0,
		"bear_spacing": 9999.0,
		"deer_spacing": 400.0,
		"cold": 1.5,
		"start_hour": 21.0,
		"storm_interval": 130.0,
		"avalanches": [1100.0],
		"eagle_spacing": 700.0,
		"dusk": true,
		"night": true,
		"yeti": true,
		"ambush": true,
	},
	{
		"name": "4. Bölüm: Buzlu Geçit",
		"seed": 5150,
		"forest_bias": 0.05,
		"ice_bias": 0.3,
		"pickup_spacing": Vector2(30.0, 50.0),
		"wolf_spacing": 320.0,
		"bear_spacing": 9999.0,
		"deer_spacing": 350.0,
		"boar_spacing": 350.0,
		"fox_spacing": 400.0,
		"rabbit_spacing": 250.0,
		"eagle_spacing": 500.0,
		"cold": 1.4,
		"start_hour": 13.0,
		"storm_interval": 110.0,
		"avalanches": [700.0, 1600.0],
		"dusk": false,
		"night": false,
		"yeti": false,
		"ambush": false,
	},
	{
		"name": "5. Bölüm: Kar Fırtınası",
		"seed": 6262,
		"forest_bias": 0.12,
		"pickup_spacing": Vector2(30.0, 48.0),
		"wolf_spacing": 260.0,
		"bear_spacing": 700.0,
		"deer_spacing": 400.0,
		"hunter_spacing": 300.0,
		"cold": 1.6,
		"start_hour": 16.0,
		"storm_interval": 55.0,
		"avalanches": [1300.0],
		"dusk": true,
		"night": false,
		"yeti": false,
		"ambush": false,
	},
	{
		"name": "6. Bölüm: Yeti'nin İni",
		"seed": 7373,
		"forest_bias": 0.1,
		"pickup_spacing": Vector2(30.0, 50.0),
		"wolf_spacing": 9999.0,
		"bear_spacing": 9999.0,
		"deer_spacing": 500.0,
		"boar_spacing": 600.0,
		"eagle_spacing": 500.0,
		"cold": 1.7,
		"start_hour": 22.0,
		"storm_interval": 90.0,
		"avalanches": [900.0],
		"dusk": true,
		"night": true,
		"yeti": true,
		"yeti_speed": 1.12,
		"boss": true,
		"ambush": true,
	},
]

const ENDLESS := {
	"name": "Sonsuz Mod",
	"seed": 9001,
	"length": 30000.0,
	"endless": true,
	"forest_bias": 0.1,
	"pickup_spacing": Vector2(30.0, 50.0),
	"wolf_spacing": 260.0,
	"bear_spacing": 520.0,
	"deer_spacing": 300.0,
	"cold": 1.1,
	"start_hour": 12.0,
	"storm_interval": 120.0,
	"avalanches": [1200.0, 3000.0, 5200.0, 7800.0, 11000.0, 15000.0],
	"dusk": false,
	"night": false,
	"yeti": false,
	"ambush": false,
}

var level_index := 0
## Sonsuz mod seçili mi?
var endless := false
## Bir sonraki bölüme / yeniden doğuşa taşınan durum (can, enerji, sıcaklık).
var carry := {}
## Ulaşılan son kulübe (-1: yok). respawn true ise oradan başlanır.
var checkpoint := -1
var respawn := false
var checkpoint_time := 0.0
## İlk açılışta ana menü gösterilir.
var show_menu := true
## Yaşlı dağcının etkin görevi (bölümler arası korunur).
var quest := {}


func _ready() -> void:
	# Test / geliştirme: --level=N ile doğrudan bölüm açılır, menü atlanır.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			level_index = clampi(int(a.split("=")[1]) - 1, 0, LEVELS.size() - 1)
	var args := OS.get_cmdline_user_args()
	if "--endless" in args:
		endless = true
	if "--autoplay" in args or "--scenario" in args or "--nomenu" in args or "--yetitest" in args:
		show_menu = false


func level() -> Dictionary:
	return ENDLESS if endless else LEVELS[level_index]


func has_next() -> bool:
	return not endless and level_index < LEVELS.size() - 1


func reset_run() -> void:
	carry = {}
	checkpoint = -1
	respawn = false
	checkpoint_time = 0.0
