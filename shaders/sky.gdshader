// HDR gökyüzü: gün-gece renkleri, güneş diski/parlaması, yıldızlar,
// panorama katmanlarından bulutlar ve uzak dağ siluetleri.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.32, 0.52, 0.82);
uniform vec3 horizon_color : source_color = vec3(0.78, 0.86, 0.95);
uniform vec3 ground_color : source_color = vec3(0.6, 0.65, 0.75);
uniform vec3 mountain_color : source_color = vec3(0.62, 0.68, 0.8);
uniform float night = 0.0;
uniform float cloud_cover = 1.0;
uniform sampler2D layers : filter_linear_mipmap, repeat_enable;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float el = d.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(el, 0.0, 1.0), 0.45));
	if (el < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-el * 4.0, 0.0, 1.0));
	}
	float sd = 0.0;
	vec3 sunc = vec3(0.0);
	if (LIGHT0_ENABLED) {
		sd = max(dot(d, LIGHT0_DIRECTION), 0.0);
		sunc = LIGHT0_COLOR * LIGHT0_ENERGY;
		col += sunc * (smoothstep(0.9994, 0.9997, sd) * 25.0 + pow(sd, 220.0) * 1.6 + pow(sd, 8.0) * 0.22);
	}
	if (night > 0.01 && el > 0.0) {
		float h = hash(floor(d * 320.0));
		col += vec3(step(0.9975, h) * night * 1.6 * smoothstep(0.0, 0.25, el));
	}
	if (AT_CUBEMAP_PASS) {
		COLOR = col;
	} else {
		vec4 L = texture(layers, SKY_COORDS);
		float day = 1.0 - night * 0.75;
		vec3 far_col = mix(horizon_color, mountain_color * day, 0.4);
		vec3 near_col = mix(horizon_color, mountain_color * 0.78 * day, 0.72);
		col = mix(col, far_col, smoothstep(0.25, 0.5, L.b));
		col = mix(col, near_col, smoothstep(0.75, 1.0, L.b));
		float c = L.r * cloud_cover * (1.0 - smoothstep(0.2, 0.4, L.b));
		vec3 lit = sunc * 1.1 + horizon_color * 0.45;
		vec3 shade = mix(horizon_color, top_color, 0.5) * 0.7;
		vec3 cc = mix(shade, lit, L.g) + sunc * pow(sd, 6.0) * 1.4 * c;
		COLOR = mix(col, cc, c * 0.85);
	}
}
