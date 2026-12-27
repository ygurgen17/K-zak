// Kamera hareket bulanıklığı: derinlikten dünya konumunu bulur, önceki
// karenin görünümüne yansıtıp hız yönünde örnekler.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture;
uniform mat4 prev_view;
uniform float strength = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	vec4 world = INV_VIEW_MATRIX * vec4(v.xyz, 1.0);
	vec4 prev = PROJECTION_MATRIX * prev_view * world;
	vec2 vel = (SCREEN_UV - (prev.xy / prev.w * 0.5 + 0.5)) * strength;
	float l = length(vel);
	vel *= min(l, 0.025) / max(l, 1e-5);
	vec3 c = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		c += texture(screen_tex, SCREEN_UV - vel * (float(i) / 5.0)).rgb;
	}
	ALBEDO = c / 6.0;
}
