shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D detail : repeat_enable, filter_linear_mipmap;

float bank(vec2 p) {
	return texture(detail, p).r * .6 + texture(detail, p * 2.72).r * .27
		+ texture(detail, p * 7.2).r * .13;
}

void fragment() {
	vec2 p = UV * 8.0 + vec2(TIME * .0015, 0.);
	float density = bank(p);
	float sun = smoothstep(-.11, .12, density - bank(p + vec2(-.022, .018)));
	vec3 shade = mix(vec3(.16, .24, .42), vec3(.69, .60, .62), sun);
	vec3 clouds = mix(shade, vec3(1.3, 1.02, .81), smoothstep(.38, .66, density) * sun);
	ALBEDO = mix(clouds, vec3(.87, .67, .5), smoothstep(.0, .24, length(UV - .5)));
}
