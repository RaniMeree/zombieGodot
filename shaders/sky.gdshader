shader_type sky;
// The sky with drifting clouds (the browser game had a cloud layer): a gradient from the
// horizon up, a soft sun, and clouds that thicken and darken with the weather.
uniform vec3 top_color = vec3(0.38, 0.5, 0.66);
uniform vec3 horizon_color = vec3(0.74, 0.77, 0.8);
uniform vec3 ground_color = vec3(0.3, 0.3, 0.3);
uniform float cover = 0.4;      // 0 clear .. 1 overcast
uniform float light = 1.0;      // 0 night .. 1 day
uniform float drift = 0.0;      // the wind moving the clouds

// no sin(): Intel graphics lose precision in sin() of big numbers and the clouds came out in blocks
float hash(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col;
	if (h < 0.0) {
		col = mix(horizon_color * 0.75, ground_color, clamp(-h * 3.0, 0.0, 1.0));
	} else {
		col = mix(horizon_color, top_color * 0.85, pow(clamp(h, 0.0, 1.0), 0.35));
		// the sun: a bright core and a wide glow
		float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
		col += LIGHT0_COLOR * LIGHT0_ENERGY * (pow(s, 900.0) * 6.0 + pow(s, 12.0) * 0.18) * light * (1.0 - cover * 0.8);
		// clouds on a high flat layer (not in the light baked for the world: cheaper)
		if (!AT_CUBEMAP_PASS) {
		vec2 uv = d.xz / max(h, 0.04) * 0.55 + vec2(drift, drift * 0.3);
		float n = fbm(uv);
		float dens = smoothstep(0.68 - cover * 0.4, 0.86 - cover * 0.26, n);
		float shade = fbm(uv * 1.7 + 4.0);
		vec3 cloud_lit = mix(horizon_color, vec3(1.0), 0.55) * (0.65 + 0.4 * light) * (1.0 - cover * 0.5);  // rain clouds are dark
		vec3 cloud_dark = mix(top_color, horizon_color, 0.4) * (0.45 - cover * 0.15);
		vec3 cc = mix(cloud_dark, cloud_lit, clamp(shade * 1.2 - cover * 0.35, 0.0, 1.0));
		cc += LIGHT0_COLOR * pow(s, 8.0) * 0.25 * light * (1.0 - cover);  // edges lit near the sun
		dens *= smoothstep(0.0, 0.12, h);  // thin out at the horizon
		col = mix(col, cc, dens * 0.92);
		}
	}
	COLOR = col;
}
