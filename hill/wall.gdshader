// The standing edge of a hill: a hot line on the floor and a curtain of light that thins out toward chest height.
// It fades where it is close to the eye, and burns brighter where a wall or a player cuts through it.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://hill/ring.gdshaderinc"

uniform sampler2D depth_map : hint_depth_texture, filter_nearest;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform float height = 2.4;

void fragment() {
	float up = UV.y * height;
	float around = UV.x;
	float metres = around * TURN * radius;
	float v = UV.y;

	float foot = exp(-up * 9.) + line(up - .05, .055) * 1.2;
	float veil = pow(1. - v, 1.7);
	// Fine streaks climb the curtain at two speeds.
	float streak = texture(noise_map, vec2(metres * .22, up * .06 - TIME * .10)).r;
	float fine = texture(noise_map, vec2(metres * .75 + 3., up * .11 - TIME * .24)).g;
	float climb = smoothstep(.42, .80, streak) * .75 + smoothstep(.50, .86, fine) * .45;
	// A thin bright hoop rises off the floor every couple of seconds.
	float lap = fract(TIME * .42);
	float hoop = exp(-abs(up - lap * height * .92) * 22.) * (1. - lap) * (1. - lap);
	float weave = line(fract(metres * 1.6 + up * 1.6) - .5, .05) + line(fract(metres * 1.6 - up * 1.6) - .5, .05);
	// While it is only marked, the edge is broken into dashes that march round it.
	float dash = smoothstep(.0, .06, fract(around * 24. - TIME * .22) - .38);
	float solid = mix(dash, 1., live);

	float alpha = foot * .95 + veil * (.44 + climb * .62 + weave * .20) + hoop * .60;
	alpha *= mix(.62, 1., live) * solid * mix(1., COVER, .5);
	alpha *= mix(1., .34, within * (1. - exp(-up * 5.)));

	// Where something stands in the light.
	float depth = textureLod(depth_map, SCREEN_UV, 0.).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 behind = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, depth) * 2. - 1., 1.);
#else
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2. - 1., depth, 1.);
#endif
	float gap = VERTEX.z - behind.z / behind.w;
	alpha += exp(-max(gap, 0.) * 14.) * veil * .60 * smoothstep(.12, .5, up) * live;

	float reached = smoothstep(v - .12, v + .02, sweep * 1.14);
	vec3 colour = mix(old_tint.rgb, tint.rgb, reached);
	alpha += exp(-abs(v - sweep * 1.14) * 16.) * flash * .8;
	colour = mix(colour, sides(around, up * .22), contest);
	alpha *= 1. + contest * .22 * sin(TIME * 11.);

	float near = smoothstep(.25, 1.6, length(VERTEX));
	float rise = smoothstep(v - .10, v + .10, power * 1.1);
	float heat = clamp(foot * .7 + hoop * .5 + flash * .5, 0., 1.);
	ALBEDO = mix(colour, vec3(1.), heat * .30) * (.95 + heat * .75 + flash * .6);
	ALPHA = clamp(alpha, 0., .92) * near * rise * power;
}
