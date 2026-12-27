class_name GraphicsFX
extends Node
## Grafik efektleri tek yerde: prosedürel dokular (normal/pürüz),
## malzemeler, HDR gökyüzü, yumuşak gölge, renk düzenleme (LUT), sahte
## hacimsel ışık ve hareket bulanıklığı. Hepsi Profile.graphics'e göre
## (0 düşük, 1 orta, 2 yüksek) açılıp kapanır.

const SKY_SHADER := preload("res://shaders/sky.gdshader")
const SNOW_SHADER := preload("res://shaders/snow.gdshader")
const GODRAY_SHADER := preload("res://shaders/godray.gdshader")
const BLUR_SHADER := preload("res://shaders/motion_blur.gdshader")
const SKY_LAYERS := preload("res://world/sky_layers.png")
const RAY_COUNT := 7

static var _normal_tex: NoiseTexture2D
static var _rough_tex: NoiseTexture2D

var env: Environment
var sun: DirectionalLight3D
var camera: Camera3D
var player: Player
var day_night: DayNight

var _rays: Array[MeshInstance3D] = []
var _ray_mat: ShaderMaterial
var _blur: MeshInstance3D
var _blur_mat: ShaderMaterial
var _prev_view := Transform3D()
## Son uygulanan ayar (-1: henüz yok)
var applied := -1


# ---------------------------------------------------------------- Dokular ve malzemeler

static func _noise(seed: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


## Dikişsiz prosedürel normal haritası (kar dalgaları, kaya, kabuk).
static func normal_tex() -> NoiseTexture2D:
	if _normal_tex == null:
		_normal_tex = NoiseTexture2D.new()
		_normal_tex.width = 512
		_normal_tex.height = 512
		_normal_tex.seamless = true
		_normal_tex.as_normal_map = true
		_normal_tex.bump_strength = 6.0
		_normal_tex.generate_mipmaps = true
		_normal_tex.noise = _noise(11, 0.02, 5)
	return _normal_tex


## Dikişsiz pürüz (roughness) haritası.
static func rough_tex() -> NoiseTexture2D:
	if _rough_tex == null:
		_rough_tex = NoiseTexture2D.new()
		_rough_tex.width = 256
		_rough_tex.height = 256
		_rough_tex.seamless = true
		_rough_tex.generate_mipmaps = true
		_rough_tex.noise = _noise(23, 0.05, 3)
	return _rough_tex


## Ortak parçacık kurucu: yumuşak yuvarlak billboard, renk geçişi.
static func particles(amount: int, lifetime: float, colors: PackedColorArray, size: float, additive := false) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(1, amount if Profile.graphics > 0 else amount / 3)
	p.lifetime = lifetime
	p.local_coords = false
	var ramp := Gradient.new()
	ramp.colors = colors
	p.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.vertex_color_use_as_albedo = true
	var dot := Gradient.new()
	dot.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = dot
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 32
	tex.height = 32
	m.albedo_texture = tex
	q.material = m
	p.mesh = q
	return p


static func sky_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SKY_SHADER
	m.set_shader_parameter("layers", SKY_LAYERS)
	return m


## Zemin: düşük ayarda düz köşe rengi, diğerlerinde kar shader'ı.
static func terrain_material(g: int) -> Material:
	if g == 0:
		var s := StandardMaterial3D.new()
		s.vertex_color_use_as_albedo = true
		s.roughness = 0.8
		s.metallic_specular = 0.35
		return s
	var m := ShaderMaterial.new()
	m.shader = SNOW_SHADER
	m.set_shader_parameter("detail_normal", normal_tex())
	m.set_shader_parameter("detail_rough", rough_tex())
	m.set_shader_parameter("sparkle", 1.0 if g == 2 else 0.0)
	m.set_shader_parameter("normal_strength", 0.6 if g == 2 else 0.45)
	return m


## Ağaç/kaya malzemeleri: kind = "rock", "bark", "leaf", "snow".
static func prop_material(kind: String, c: Color, g: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	if g == 0:
		return m
	match kind:
		"rock", "bark":
			m.normal_enabled = true
			m.normal_texture = normal_tex()
			m.normal_scale = 1.4 if kind == "rock" else 0.9
			m.roughness_texture = rough_tex()
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE * (0.6 if kind == "rock" else 1.5)
		"leaf":
			# Sahte yüzey altı saçılımı: ışık yaprak/kardan geçer
			m.backlight_enabled = true
			m.backlight = Color(0.12, 0.3, 0.12)
		"snow":
			m.backlight_enabled = true
			m.backlight = Color(0.35, 0.5, 0.7)
			m.roughness = 0.7
	return m


# ---------------------------------------------------------------- Sahne efektleri

func setup(p_env: Environment, p_sun: DirectionalLight3D, p_camera: Camera3D, p_player: Player, p_day_night: DayNight) -> void:
	env = p_env
	sun = p_sun
	camera = p_camera
	player = p_player
	day_night = p_day_night
	env.adjustment_color_correction = _grading_lut()
	_build_rays()
	_build_blur()


func apply(g: int) -> void:
	applied = g
	# Yumuşak gölgeler: filtre kalitesi, bulanıklık, açısal güneş (PCSS)
	RenderingServer.directional_soft_shadow_filter_set_quality([
		RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][g])
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096][g], true)
	sun.shadow_enabled = g > 0
	sun.shadow_blur = [1.0, 1.5, 2.0][g]
	sun.light_angular_distance = 0.6 if g == 2 else 0.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if g == 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = [40.0, 70.0, 110.0][g]
	# Renk düzenleme ve parlama
	env.adjustment_enabled = g > 0
	env.adjustment_brightness = 0.96
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.1
	env.glow_enabled = g > 0
	env.glow_intensity = 0.35
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.5
	for r in _rays:
		r.visible = g > 0
	_blur.visible = g == 2 and RenderingServer.get_rendering_device() != null


## Bölünmüş tonlama: gölgeler mavi-camgöbeği, parlaklar sıcak; hafif S eğrisi.
static func _grading_lut() -> ImageTexture3D:
	const N := 17
	var imgs: Array[Image] = []
	for b in N:
		var img := Image.create(N, N, false, Image.FORMAT_RGB8)
		for gi in N:
			for r in N:
				var c := Color(r / float(N - 1), gi / float(N - 1), b / float(N - 1))
				var l := c.get_luminance()
				var s := smoothstep(0.0, 1.0, l)
				c = c.lerp(Color(c.r * 0.92, c.g * 0.98, c.b * 1.08), 1.0 - s)
				c = c.lerp(Color(c.r * 1.03, c.g * 1.0, c.b * 0.97), s)
				c = c.lerp(Color(smoothstep(0.0, 1.0, c.r), smoothstep(0.0, 1.0, c.g), smoothstep(0.0, 1.0, c.b)), 0.15)
				img.set_pixel(r, gi, c.clamp())
		imgs.append(img)
	var t := ImageTexture3D.new()
	t.create(Image.FORMAT_RGB8, N, N, N, false, imgs)
	return t


func _build_rays() -> void:
	_ray_mat = ShaderMaterial.new()
	_ray_mat.shader = GODRAY_SHADER
	_ray_mat.set_shader_parameter("detail_rough", rough_tex())
	var q := QuadMesh.new()
	q.size = Vector2(4.0, 45.0)
	for i in RAY_COUNT:
		var m := MeshInstance3D.new()
		m.mesh = q
		m.material_override = _ray_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_rays.append(m)


func _build_blur() -> void:
	_blur_mat = ShaderMaterial.new()
	_blur_mat.shader = BLUR_SHADER
	_blur = MeshInstance3D.new()
	_blur.mesh = QuadMesh.new()
	_blur.material_override = _blur_mat
	_blur.extra_cull_margin = 16384.0
	_blur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(_blur)
	_prev_view = camera.global_transform.affine_inverse()


func _process(delta: float) -> void:
	if _rays[0].visible:
		_update_rays()
	if _blur.visible:
		var speed := player.physics.speed()
		_blur_mat.set_shader_parameter("strength", clampf((speed - 8.0) / 20.0, 0.0, 1.0) * 0.5 * (1.0 / 60.0) / maxf(delta, 0.001))
		_blur_mat.set_shader_parameter("prev_view", Projection(_prev_view))
		_prev_view = camera.global_transform.affine_inverse()


## Işık şeritleri güneş yönünde uzanır, oyuncunun önünde dağılır;
## sabah/akşam ve siste güçlenir, gece söner.
func _update_rays() -> void:
	var to_sun := sun.global_transform.basis.z.normalized()
	var elev := to_sun.y
	var strength := clampf(elev * 4.0, 0.0, 1.0) * (1.0 - smoothstep(0.35, 0.8, elev) * 0.6)
	strength *= 0.06 + env.fog_density * 8.0
	_ray_mat.set_shader_parameter("intensity", strength * (1.5 if Profile.graphics == 2 else 1.0))
	_ray_mat.set_shader_parameter("ray_color", sun.light_color)
	var p := player.physics.pos
	var cam := camera.global_position
	for i in _rays.size():
		var a := float(i) / _rays.size() * TAU + 0.6
		var base := p + Vector3(sin(a) * (10.0 + i * 3.0), 0.0, 18.0 + cos(a) * 14.0)
		var r := _rays[i]
		r.global_position = base + to_sun * 20.0
		var to_cam := (cam - r.global_position).normalized()
		var right := to_sun.cross(to_cam).normalized()
		if right.length_squared() < 0.01:
			continue
		r.global_basis = Basis(right, to_sun, right.cross(to_sun).normalized())
