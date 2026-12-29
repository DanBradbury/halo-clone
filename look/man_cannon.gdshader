// Chevrons that run along a man cannon's arc and fade out as it leaves the pad.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 tint : source_color;
uniform float boost = 0.0;

void fragment() {
	float side = abs(UV.x - .5) * 2.;
	float along = UV.y * 7. + side * .55 - TIME * 2.2;
	float chevron = smoothstep(.0, .06, fract(along) - .62) * (1. - smoothstep(.94, 1., fract(along)));
	float rail = smoothstep(.86, .9, side) * (1. - smoothstep(.96, 1., side));
	float fade = smoothstep(.0, .06, UV.y) * pow(1. - UV.y, 1.4);
	float near_fade = smoothstep(.5, 2., length(VERTEX));
	ALBEDO = tint.rgb * (1.1 + 1.6 * boost);
	ALPHA = fade * near_fade * (chevron * (1. - smoothstep(.8, .86, side)) * .75 + rail * .6 + .07 + .35 * boost);
}
