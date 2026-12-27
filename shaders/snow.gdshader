// Kar zemini: köşe rengi, prosedürel normal/pürüz haritaları (dünya
// koordinatı), köşe AO, sahte yüzey altı saçılımı (arka ışık + sarmal
// diffüz) ve güneşte kar parıltısı. UV.x = buz, UV.y = toz kar.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale = 0.16;
uniform float normal_strength = 0.7;
uniform float sparkle = 1.0;
uniform vec3 sss_color : source_color = vec3(0.5, 0.68, 0.9);
uniform float sss = 0.2;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float ice = UV.x;
	ALBEDO = COLOR.rgb * 0.93;
	vec2 top = wpos.xz * detail_scale;
	vec2 side = vec2(wpos.x + wpos.z, wpos.y) * detail_scale;
	float wall = smoothstep(0.45, 0.8, 1.0 - abs(wnorm.y));
	vec3 nm = mix(texture(detail_normal, top).rgb, texture(detail_normal, side).rgb, wall);
	nm = mix(nm, texture(detail_normal, top * 4.3).rgb, 0.35);
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = normal_strength * (1.0 - ice * 0.8);
	float r = texture(detail_rough, top * 1.7).r;
	ROUGHNESS = mix(mix(0.6, 0.95, r), 0.1, ice);
	SPECULAR = mix(0.45, 0.8, ice);
	float g = texture(detail_rough, top * 9.0 + VIEW.xy * 0.04).r;
	float glint = step(0.93, g) * sparkle * (1.0 - wall);
	ROUGHNESS = mix(ROUGHNESS, 0.04, glint);
	SPECULAR = mix(SPECULAR, 1.0, glint);
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.4;
	BACKLIGHT = sss_color * sss * (1.0 - ice);
}
