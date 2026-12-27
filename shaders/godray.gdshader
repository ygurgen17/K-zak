// Sahte hacimsel ışık: güneş yönünde uzanan yumuşak, toplamalı ışık şeritleri.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 ray_color : source_color = vec3(1.0, 0.9, 0.7);
uniform float intensity = 0.0;
uniform sampler2D detail_rough : hint_default_white, filter_linear_mipmap, repeat_enable;

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.55, UV.y);
	float n = texture(detail_rough, vec2(UV.x * 0.6, UV.y * 0.15 + TIME * 0.01)).r;
	float fade = clamp(length(VERTEX) / 8.0 - 0.3, 0.0, 1.0);
	ALBEDO = ray_color * intensity * across * across * along * (0.5 + n) * fade;
}
