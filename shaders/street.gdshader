shader_type spatial;
// Roads and pavements as the browser game painted them (world.js OUT_LOOK), in world
// space: on the road long cracks, crazing, patched squares, oil, and puddles that are
// dark and shiny so they mirror the sky and the houses (screen-space reflections); on
// the pavement slab joints with moss, cracked slabs and dirt. Rain wets it all.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D nrm : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_nrm = false;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform bool use_vc = false;
uniform int look = 0;          // 0 road, 1 pavement
uniform float wet = 0.0;       // 0 dry .. 1 pouring

varying vec3 wpos;

float oh(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float on(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(oh(i), oh(i + vec2(1.0, 0.0)), f.x), mix(oh(i + vec2(0.0, 1.0)), oh(i + vec2(1.0, 1.0)), f.x), f.y); }
float ofbm(vec2 p) { return 0.5 * on(p) + 0.3 * on(p * 2.1 + 3.7) + 0.2 * on(p * 4.3 + 9.1); }
float crack(vec2 p, float s, float seed) { float k = ofbm(p * s + seed) + 0.04 * on(p * s * 9.0); float w = fwidth(k) * 1.1; return 1.0 - smoothstep(0.0, w, abs(k - 0.5)); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * uv_scale + uv_offset;
	vec3 c = texture(tex, uv).rgb * tint;
	if (use_vc) c *= COLOR.rgb;
	vec2 p = wpos.xz;
	float puddle = 0.0;
	float damp = 0.0;
	if (look == 0) {
		vec2 cell = floor(p / 3.0); float pt = step(oh(cell + 3.1), 0.1);
		vec2 fc = fract(p / 3.0); float seam = pt * (1.0 - smoothstep(0.0, 0.03, min(min(fc.x, fc.y), min(1.0 - fc.x, 1.0 - fc.y))));
		c *= 1.0 - 0.22 * pt; c *= 1.0 - 0.4 * seam;
		c *= 1.0 - 0.55 * crack(p, 0.3, 5.0) * smoothstep(0.45, 0.6, on(p * 0.15));
		c *= 1.0 - 0.35 * crack(p, 1.6, 17.0) * smoothstep(0.62, 0.7, on(p * 0.25 + 4.0));
		c *= 1.0 - 0.3 * smoothstep(0.7, 0.8, on(p * 0.9 + 21.0)) * on(p * 3.0);
		float pd = ofbm(p * 0.16 + 11.0);
		float edge = 0.655 - wet * 0.09;  // rain: the puddles spread
		puddle = smoothstep(edge, edge + 0.015, pd);
		damp = smoothstep(edge - 0.055, edge, pd);
		c *= 1.0 - 0.25 * damp;
		c = mix(c, c * 0.3, puddle);
	} else {
		vec2 f = fract(p / 1.5), cell = floor(p / 1.5);
		float j = 1.0 - smoothstep(0.0, 0.025, min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y)));
		c *= 0.9 + 0.14 * oh(cell);
		c = mix(c, c * vec3(0.55, 0.66, 0.42), j * smoothstep(0.35, 0.6, on(p * 0.7)));
		c *= 1.0 - 0.45 * j;
		c *= 1.0 - 0.5 * crack(p, 1.1, 31.0) * step(oh(cell + 7.7), 0.25);
		c *= 1.0 - 0.18 * smoothstep(0.55, 0.8, ofbm(p * 0.6 + 2.0));
		puddle = wet * smoothstep(0.7, 0.74, ofbm(p * 0.3 + 5.0));
	}
	// rain darkens and glosses the whole surface
	c *= 1.0 - 0.35 * wet;
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.92, 0.45, wet), 0.03, puddle);
	SPECULAR = mix(0.5, 0.9, max(puddle, wet * 0.5));
	if (has_nrm && puddle < 0.5) {
		NORMAL_MAP = texture(nrm, uv).rgb;
		NORMAL_MAP_DEPTH = 1.0 - puddle;
	}
}
