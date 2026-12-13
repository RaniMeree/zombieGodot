shader_type spatial;
render_mode world_vertex_coords;
uniform sampler2D strip : source_color, filter_linear_mipmap;
uniform float strength = 0.09;
void vertex() {
	float phase = dot(VERTEX.xz,vec2(0.87,0.39));
	float bend = 0.6 + 0.3*sin(phase - TIME*2.7) + 0.1*sin(phase*2.6 - TIME*4.2);
	VERTEX.xz += vec2(0.89,0.45)*max(0.0,VERTEX.y)*bend*strength;
}
void fragment() {
	vec4 blade = texture(strip,UV);
	ALBEDO = blade.rgb*COLOR.rgb*vec3(0.34,0.39,0.21);
	ALPHA = blade.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	BACKLIGHT = vec3(0.2,0.25,0.1);
}
