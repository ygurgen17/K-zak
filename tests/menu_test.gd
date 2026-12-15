extends Node
## Ana menü testi: godot --path . --fixed-fps 60 -- --menutest
## Menüden başlayınca arayüz ve kontroller görünmeli.

var main: Node
var _fails := 0


func _ready() -> void:
	main = get_parent()
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	print(("  ✓ " if cond else "  ✗ ") + msg)
	if not cond:
		_fails += 1


func _run() -> void:
	await get_tree().create_timer(0.5).timeout
	var hud: Hud = main.hud
	check(main.state == main.State.MENU and hud._menu.visible, "menü açık")
	check(not hud._game_root.visible, "menüde oyun arayüzü gizli")
	hud._start(0)
	await get_tree().create_timer(0.5).timeout
	check(main.state == main.State.PLAYING, "oyun başladı")
	check(hud._game_root.is_visible_in_tree(), "oyun arayüzü görünüyor")
	check(hud.touch.is_visible_in_tree() and hud.touch.size.x > 100.0, "kontrol butonları görünüyor")
	check(main.player.controls_enabled, "kontroller aktif")
	# Duraklat / devam sonrası da görünmeli
	hud._set_paused(true)
	hud._set_paused(false)
	check(hud.touch.is_visible_in_tree(), "duraklat-devam sonrası kontroller görünüyor")
	# Market (menüden) aç-kapa
	print("MENÜ: %d hata" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
