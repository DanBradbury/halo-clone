// Additive light spill on the floor beneath glowing objects; stands in for real lights,
// which the Compatibility renderer limits per mesh.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(.6, .95, 1., 1.);
uniform float strength = .35;
uniform float pulse = 0.;

void fragment() {
	float r = length(UV - .5) * 2.;
	float falloff = pow(clamp(1. - r, 0., 1.), 2.2);
	float beat = 1. + pulse * .25 * sin(TIME * 2.4);
	ALBEDO = tint.rgb * falloff * strength * beat;
}
