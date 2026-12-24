shader_type spatial;
// Drawn as a material overlay on every armor piece, so the flare follows the body instead of a bubble.
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform float phase : hint_range(0.0, 1.0);
// 0: shield absorbed the hit, 1: shield collapsed, 2: armor took health damage.
uniform int kind = 0;
uniform float base_height = 0.0;
varying vec3 world_surface;

void vertex() {
	// Sit just proud of the plating so the overlay never fights the armor for depth.
	VERTEX += NORMAL * 0.012;
	world_surface = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	float height = world_surface.y - base_height;
	// A band of light sweeps up and down from the chest as the shield takes the energy.
	float wave = 1.0 - smoothstep(0.0, 0.14, abs(abs(height - 1.15) - phase * 1.3));
	vec2 facets = vec2(world_surface.x * 22.0 + height * 9.0, world_surface.z * 22.0 - height * 9.0);
	float crackle = step(0.82, fract(sin(dot(floor(facets), vec2(27.3, 39.1))) * 546.3));
	float fade = 1.0 - phase;
	vec3 color;
	float glow;
	if (kind == 1) {
		color = vec3(1.0, 0.3, 0.02);
		float flicker = 0.6 + 0.4 * sin(TIME * 70.0 + height * 30.0);
		glow = (0.35 + rim * 1.4 + wave * 0.9 + crackle * flicker) * fade;
	} else if (kind == 2) {
		// No shield left: only a hot, brief rim flash so it reads as the body taking damage.
		color = vec3(1.0, 0.16, 0.05);
		glow = (rim * 1.3 + 0.12) * fade * fade;
	} else {
		color = vec3(0.12, 0.6, 1.0);
		glow = (0.10 + rim * 1.2 + wave * 0.65) * fade;
	}
	ALBEDO = mix(color, vec3(1.0), clamp(rim * 0.4 + wave * 0.3, 0.0, 0.6)) * glow;
}
