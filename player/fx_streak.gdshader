// Tracers and sparks: a soft ribbon, hottest at its leading end (V = 1).
// COLOR.a is brightness. Adding 2 to it marks an even trail with no bright head.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

void fragment() {
	float even = step(1.5, COLOR.a);
	float power = COLOR.a - 2. * even;
	float across = 1. - abs(UV.x - .5) * 2.;
	float core = smoothstep(.55, 1., across);
	float comet = smoothstep(0., .9, UV.y) * smoothstep(1., .97, UV.y);
	float level = smoothstep(0., .04, UV.y) * smoothstep(1., .96, UV.y);
	vec3 tint = mix(COLOR.rgb, vec3(1., .98, .93), core * .75 * (1. - even));
	ALBEDO = tint * (pow(across, 2.) + core) * mix(comet, level, even) * power;
}
