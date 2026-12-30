shader_type spatial;
render_mode unshaded, cull_disabled;
// Rear view of a bike; the tyre tread scrolls so the wheel looks like it is turning

uniform sampler2D tex : source_color, filter_linear;
uniform vec4 tint : source_color = vec4(1.0);
uniform float phase = 0.0;   // 0..1, one tread step

void fragment() {
	vec4 c = texture(tex, UV);
	vec3 col = c.rgb * tint.rgb;
	vec2 p = UV * vec2(272.0, 481.0);          // picture pixels
	float x = (p.x - 137.0) / 36.0;            // -1..1 across the tyre
	float y = (p.y - 355.0) / 122.0;           // -1..1 down the tyre
	if (abs(x) < 0.97 && y > -0.78 && y < 0.98) {
		float angle = asin(clamp(y, -1.0, 1.0));   // round surface
		float g = fract((angle + abs(x) * 0.35) * 3.5 + phase);
		float groove = smoothstep(0.0, 0.08, g) - smoothstep(0.22, 0.30, g);
		col = mix(col, vec3(0.16), groove * 0.85 * step(0.12, abs(x)));
	}
	ALBEDO = col;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
