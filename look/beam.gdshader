// An open cylinder of light, brightest at the foot and soft at the silhouette.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color = vec4(.6, .9, 1., 1.);
uniform float strength = .35;

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rise = 1. - UV.y * 2.;
	float up = clamp(UV.y * 2., 0., 1.);
	float scan = .82 + .18 * sin(up * 46. - TIME * 3.);
	ALBEDO = tint.rgb * strength * pow(up, 2.2) * smoothstep(.0, .55, facing) * scan * step(-1., rise);
}
