// Falling water: streaks that stretch as they drop, breaking into foam at the lip and the foot.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;

void fragment() {
	float drop = pow(UV.y, .75);
	float a = texture(detail, vec2(UV.x * 1.3, drop * .38 - TIME * .33)).r;
	float b = texture(detail, vec2(UV.x * 3.7 + .3, drop * .75 - TIME * .52)).g;
	float foam = smoothstep(.30, .72, a * .6 + b * .6 + smoothstep(.75, 1., UV.y) * .35 + smoothstep(.08, 0., UV.y) * .3);
	ALBEDO = mix(vec3(.10, .25, .25), vec3(.82, .91, .92), foam);
	float side = smoothstep(0., .14 + a * .12, UV.x) * smoothstep(1., .86 - b * .12, UV.x);
	ALPHA = side * mix(.55, .96, foam);
	ROUGHNESS = .3;
	EMISSION = vec3(.10, .15, .15) * foam;
}
