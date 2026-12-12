shader_type spatial;
// The browser game's look.js recolor(): "paint" keeps the texture's light and
// shade in a new colour (cloth, hair); "skin" shifts only skin-coloured pixels
// towards the new skin tone (eyes, teeth and clothes painted on stay).
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float avg = 0.25;
uniform bool skin_mode = false;
uniform vec3 base_skin = vec3(0.79, 0.52, 0.38);  // linear

void fragment() {
	vec4 c = texture(tex, UV);
	vec3 col = c.rgb;
	if (skin_mode) {
		float sk = smoothstep(0.015, 0.06, c.r - c.b) * smoothstep(0.04, 0.12, c.r);
		float hu = (c.g - c.b) / max(0.001, c.r - c.b);
		sk *= smoothstep(0.1, 0.3, hu) * (1.0 - smoothstep(0.85, 1.0, hu));
		col = mix(c.rgb, c.rgb * tint / base_skin, sk);
	} else {
		float lum = dot(c.rgb, vec3(0.299, 0.587, 0.114));
		col = tint * min(lum / avg, 2.5);
	}
	ALBEDO = col;
	ROUGHNESS = 0.8;
	if (c.a < 0.4) discard;
}
