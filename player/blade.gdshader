// Plasma held in a blade shape: a white-hot rim, a clearer core and energy running toward the tips.
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, blend_mix, depth_prepass_alpha;

uniform vec4 tint : source_color = vec4(.35, .85, 1., 1.);
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;

void fragment() {
	// U runs across the blade, V from hilt to tip.
	float across = abs(UV.x * 2. - 1.);
	vec2 drift = vec2(UV.x * .38, UV.y * .68 - TIME * .36);
	float flow = texture(detail, drift).r;
	float vein = texture(detail, drift * vec2(1.9,1.3) + vec2(.31,TIME*.11)).r;
	float edge = smoothstep(.76,.99,across);
	float filament = 1. - smoothstep(.0,.09,abs(across-.51-.11*(flow-.5)));
	float pulse = .5+.5*sin(UV.y*31.-TIME*9.+flow*4.);
	vec3 core = mix(vec3(.014,.10,.38),tint.rgb,flow*.65+vein*.26);
	ALBEDO = core * (.6+.35*pulse) + vec3(.38,.93,1.) * filament * (.23+.44*vein)
		+ vec3(.82,1.,1.) * edge * (1.3+.64*pulse);
	ALPHA = clamp(.42+.25*flow+.23*filament+.54*edge,.0,1.);
}
