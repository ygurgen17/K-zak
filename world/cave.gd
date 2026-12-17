class_name Cave
extends Node3D
## Mağara: vadi duvarında sığınak. İçinde rüzgâr ve fırtına yok, hayvanlar
## girmez; orta-iyi dinlenme ve ısınma. Ağzında bir kez açılan hazine sandığı.

const RANGE := 6.0
const HEAL_PER_SEC := 1.5
const ENERGY_PER_SEC := 4.5
const WARM_PER_SEC := 3.0

var side := 1.0
var looted := false
var _chest: Node3D


static func nearest_in_range(tree: SceneTree, at: Vector3, r := RANGE) -> Cave:
	for n in tree.get_nodes_in_group("cave"):
		var c := n as Cave
		if c and Vector2(c.global_position.x - at.x, c.global_position.z - at.z).length() <= r:
			return c
	return null


func _ready() -> void:
	add_to_group("cave")
	rotation.y = -side * PI * 0.5  # Ağzı piste baksın
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.38, 0.38, 0.42)
	rock.roughness = 1.0
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.03, 0.05)
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mouth := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 3.0
	sm.height = 6.0
	mouth.mesh = sm
	mouth.material_override = dark
	mouth.scale = Vector3(1.2, 0.8, 0.5)
	mouth.position = Vector3(0, 1.6, -1.5)
	add_child(mouth)
	for i in 7:
		var r := MeshInstance3D.new()
		var rm := SphereMesh.new()
		rm.radius = 1.0
		rm.height = 2.0
		rm.radial_segments = 6
		rm.rings = 4
		r.mesh = rm
		r.material_override = rock
		var a := PI * (0.1 + 0.8 * i / 6.0)
		r.position = Vector3(cos(a) * 4.0, sin(a) * 3.2, -0.6)
		r.scale = Vector3(1.4, 1.1, 1.2)
		add_child(r)
	_chest = Node3D.new()
	_chest.position = Vector3(0, 0.3, 0.5)
	add_child(_chest)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.28, 0.14)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.8, 0.2)
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.7, 0.1)
	for part: Array in [[Vector3(1.0, 0.6, 0.6), Vector3.ZERO, wood], [Vector3(1.05, 0.12, 0.65), Vector3(0, 0.3, 0), gold]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[0]
		mi.mesh = bm
		mi.material_override = part[2]
		mi.position = part[1]
		_chest.add_child(mi)
	var sign := Label3D.new()
	sign.text = "MAĞARA"
	sign.font_size = 64
	sign.outline_size = 12
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0, 5.0, 0)
	add_child(sign)


## Hazine: bir kez altın ve eşya verir.
func loot(player: Player) -> void:
	if looted:
		return
	looted = true
	_chest.visible = false
	Profile.add_gold(75)
	var items := [ItemDB.MEDKIT, ItemDB.TEA, ItemDB.TRAP, ItemDB.BANDAGE]
	var it: String = items[randi() % items.size()]
	if Profile.can_carry(it):
		player.inventory.add(it)
	EventBus.message.emit("Hazine: +75 altın, +1 %s" % ItemDB.display_name(it))
	EventBus.gold_picked.emit(0)
	Sfx.play("buy", 0.0)
