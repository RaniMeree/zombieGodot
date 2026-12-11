// City building walls: one shader for every building so they can share a
// material. The vertex colour carries the tint; its alpha carries a code:
//   code = texture index (0-3, 7 = metal shutters) + 8 if the face gets windows.
// Windows are drawn here (no extra geometry): a floor every 3.2 m above a 4 m
// ground floor, a window every 3 m. Each window is glass, curtained, boarded,
// broken or (rarely) lit, chosen by a hash of its position.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex0 : source_color, filter_linear_mipmap, repeat_enable; // cracked concrete
uniform sampler2D tex1 : source_color, filter_linear_mipmap, repeat_enable; // brushed concrete
uniform sampler2D tex2 : source_color, filter_linear_mipmap, repeat_enable; // red brick
uniform sampler2D tex3 : source_color, filter_linear_mipmap, repeat_enable; // painted plaster
uniform sampler2D roof : source_color, filter_linear_mipmap, repeat_enable; // bitumen
uniform float floor_h = 3.2;
uniform float ground_h = 4.0;
uniform float lit_share = 0.035;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float code = floor(COLOR.a * 15.0 + 0.5);
	float ti = mod(code, 8.0);
	bool win = code >= 7.5;
	vec2 uv = UV;
	vec3 t;
	if (wnrm.y > 0.5) {
		t = texture(roof, uv * 1.2).rgb;
	} else if (ti < 0.5) {
		t = texture(tex0, uv * 1.3).rgb;
	} else if (ti < 1.5) {
		t = texture(tex1, uv * 1.3).rgb;
	} else if (ti < 2.5) {
		t = texture(tex2, uv * 2.0).rgb;
	} else if (ti < 3.5) {
		t = texture(tex3, uv * 1.3).rgb;
	} else {
		// metal shutters: horizontal ribs
		t = vec3(0.55 + 0.25 * smoothstep(0.3, 0.7, abs(fract(wpos.y * 3.0) - 0.5) * 2.0));
	}
	float lum = dot(t, vec3(0.3, 0.59, 0.11));
	// Mostly the tint, with the texture's detail (and a little of its colour).
	vec3 base = COLOR.rgb * mix(vec3(lum), t, 0.4) * 2.1;
	// Grime: darker towards the street and in streaks under each window column.
	base *= mix(0.72, 1.0, smoothstep(0.0, 2.5, wpos.y));
	float rough = 0.92;
	float spec = 0.35;
	vec3 emit = vec3(0.0);

	if (win && abs(wnrm.y) < 0.5 && wpos.y > ground_h + 0.3) {
		float along = abs(wnrm.x) > 0.5 ? wpos.z : wpos.x;
		float fy = (wpos.y - ground_h) / floor_h;
		float fl = floor(fy);
		float iy = fract(fy) * floor_h;
		float cell = 3.0;
		float cx = along / cell;
		float ci = floor(cx);
		float ix = fract(cx) * cell;
		// streak of dirt under each window
		if (ix > 0.85 && ix < 2.15) {
			base *= 1.0 - 0.12 * (1.0 - smoothstep(0.0, 1.0, iy));
		}
		if (ix > 0.8 && ix < 2.2 && iy > 0.9 && iy < 2.55) {
			vec2 id = vec2(ci, fl) + wnrm.xz * 17.0;
			float h = hash(id);
			bool frame = ix < 0.88 || ix > 2.12 || iy < 0.98 || iy > 2.47;
			if (frame) {
				base = vec3(0.12, 0.12, 0.13);
			} else if (h < 0.10) {
				// boarded up: planks
				float plank = step(0.5, fract(iy * 3.2));
				base = mix(vec3(0.22, 0.16, 0.10), vec3(0.17, 0.12, 0.08), plank);
				rough = 0.95;
			} else if (h < 0.18) {
				// broken: a black hole
				base = vec3(0.01);
				rough = 1.0;
			} else if (h > 1.0 - lit_share) {
				// someone left a lamp on
				base = vec3(0.05);
				emit = vec3(1.0, 0.62, 0.3) * (0.7 + 0.6 * hash(id + 3.1));
			} else {
				// dark glass, sometimes with a drawn curtain behind it
				float cur = step(0.55, h) * step(h, 0.75);
				base = mix(vec3(0.025, 0.03, 0.035), vec3(0.16, 0.13, 0.11) * (0.6 + 0.6 * hash(id + 7.0)), cur);
				rough = mix(0.08, 0.9, cur);
				spec = mix(0.6, 0.2, cur);
			}
		}
	}
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = emit;
}
