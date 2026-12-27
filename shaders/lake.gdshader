// Donmuş göl: düzlem yansıma (ayna kamera dokusu) + fresnel + buz çatlakları.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform sampler2D reflection_tex : filter_linear, source_color;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float has_reflection = 1.0;
varying vec2 wuv;

void vertex() {
	wuv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz * 0.08;
}

void fragment() {
	vec3 n = texture(detail_normal, wuv).rgb;
	vec2 ruv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + (n.xy - 0.5) * 0.012;
	float fres = 0.25 + 0.7 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = vec3(0.55, 0.7, 0.82) * 0.35;
	EMISSION = texture(reflection_tex, ruv).rgb * fres * has_reflection;
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 0.15;
	ROUGHNESS = mix(0.06, 0.3, 1.0 - has_reflection);
	SPECULAR = 0.7;
}
