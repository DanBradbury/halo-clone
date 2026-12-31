// A shaft of light over a hill, from above head height to the sky or the ceiling.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
#include "res://hill/ring.gdshaderinc"

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float v = UV.y;
	float body = pow(facing, 2.5) * smoothstep(0., .06, v) * pow(1. - v, 1.4);
	float pulse = .80 + .20 * sin(v * 60. - TIME * 4.);
	vec3 colour = mix(mix(old_tint.rgb, tint.rgb, sweep), mix(red.rgb, blue.rgb, .5 + .5 * sin(TIME * 5. - v * 20.)), contest);
	ALBEDO = mix(colour, vec3(1.), pow(facing, 8.) * .35) * 1.5;
	ALPHA = clamp(body * pulse * mix(.40, .72, live) + flash * body * .3, 0., .8) * power;
}
