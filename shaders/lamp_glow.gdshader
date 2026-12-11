// Soft glow sprite round a lit street lamp bulb (additive, no lighting).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 tint : source_color = vec4(1.0, 0.65, 0.3, 1.0);
uniform float strength = 0.8;

void vertex() {
	// Face the camera.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float a = pow(max(0.0, 1.0 - d), 2.5);
	ALBEDO = tint.rgb * a * strength;
}
