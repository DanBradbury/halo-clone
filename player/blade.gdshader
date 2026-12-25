// Plasma held in a blade shape: a white-hot rim, a clearer core and energy running toward the tips.
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, blend_mix, depth_prepass_alpha;

uniform vec4 tint : source_color = vec4(.35, .85, 1., 1.);
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;

void fragment() {
	// U runs across the blade, V from hilt to tip.
	float across = abs(UV.x * 2. - 1.);
	float flow = texture(detail, vec2(UV.x * .22, UV.y * .55 + TIME * .55)).r;
	float veins = texture(detail, vec2(UV.x * .6 + .4, UV.y * 1.3 + TIME * 1.1)).r;
	float rim = pow(across, 3.5);
	float power = .55 + rim * 2.4 + smoothstep(.52, .78, flow) * 1.3 + smoothstep(.62, .80, veins) * .8;
	power *= .94 + .06 * sin(TIME * 47.);
	ALBEDO = mix(tint.rgb, vec3(.92, .99, 1.), clamp(rim * .8 + power * .12, 0., 1.)) * power;
	ALPHA = clamp(.62 + rim * .5 + flow * .3, 0., 1.);
}
