// A layered sky: gradient, two cloud decks lit by the sun, stars, and a ringworld arching overhead.
shader_type sky;

uniform vec4 zenith : source_color = vec4(.10, .24, .46, 1.);
uniform vec4 horizon : source_color = vec4(.72, .74, .72, 1.);
uniform vec4 ground : source_color = vec4(.20, .26, .30, 1.);
uniform vec4 cloud_dark : source_color = vec4(.40, .45, .53, 1.);
uniform vec4 cloud_light : source_color = vec4(1., .95, .87, 1.);
uniform vec4 sun_tint : source_color = vec4(1., .86, .62, 1.);
uniform float cover = .45;
uniform float brightness = 1.;
uniform float ring = 1.;
uniform float ring_yaw = .5;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;

float fbm(vec2 p) {
	return textureLod(detail, p, 0.).r * .56 + textureLod(detail, p * 2.7 + .3, 0.).r * .28 + textureLod(detail, p * 7.1 + .7, 0.).r * .16;
}

void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.);
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0., 1., 0.);
	float toward = max(dot(d, sun), 0.);
	vec3 col = mix(horizon.rgb, zenith.rgb, 1. - exp(-h * 3.6));
	// Warm haze gathers around the sun near the horizon.
	col = mix(col, sun_tint.rgb, pow(toward, 5.) * exp(-h * 2.2) * .55);

	// The ring: a band around a tilted great circle, far brighter where the sun reaches it.
	if (ring > 0. && d.y > -.05) {
		vec3 axis = normalize(vec3(cos(ring_yaw), .42, sin(ring_yaw)));
		float across = dot(d, axis) - .30;
		vec3 along = normalize(cross(axis, vec3(0., 1., 0.)));
		float turn = atan(d.y, dot(d, along));
		float width = mix(.034, .010, smoothstep(0., 1.45, min(turn, PI - turn)));
		float band = smoothstep(width, width * .90, abs(across));
		if (band > 0.) {
			vec2 q = vec2(turn * .55, across / width * .02);
			float land = smoothstep(.49, .53, fbm(q));
			vec3 surface = mix(vec3(.13, .30, .42), vec3(.34, .39, .27), land);
			surface = mix(surface, vec3(.92), smoothstep(.55, .72, fbm(q * 2.1 + .4)) * .8);
			float rimline = smoothstep(.80, .93, abs(across) / width);
			surface = mix(surface, vec3(.80, .84, .88), rimline);
			float lit = .35 + .65 * smoothstep(-.4, .7, dot(normalize(d * vec3(1., -1., 1.)), sun) + .5);
			col = mix(col, mix(surface * lit * 1.1, col, .42), band * ring * smoothstep(-.02, .16, d.y));
		}
	}

	if (d.y > -.01) {
		vec2 uv = d.xz / (h + .16);
		// Never read TIME here: an animated sky makes the engine rebuild its reflection lighting every frame.
		vec2 wind = vec2(0.);
		float low = fbm(uv * .062 + wind);
		float density = smoothstep(.66 - cover * .42, .80 - cover * .34, low);
		// Sampling again toward the sun tells us which side of each bank is lit.
		float beyond = fbm(uv * .062 + wind + sun.xz * .012);
		float lit = clamp(.55 + (low - beyond) * 5.5, 0., 1.);
		vec3 cloud = mix(cloud_dark.rgb, cloud_light.rgb, lit * (1. - density * .35));
		cloud += sun_tint.rgb * pow(toward, 6.) * (1. - density) * 1.1;
		float wisps = smoothstep(.50, .80, fbm(vec2(uv.x * .035, uv.y * .12) - wind * .6)) * .35;
		float fade = smoothstep(.0, .16, d.y);
		col = mix(col, cloud_light.rgb, wisps * fade * (1. - cover * .6));
		col = mix(col, cloud, density * fade * .94);
		col += sun_tint.rgb * (pow(toward, 1400.) * 26. + pow(toward, 60.) * .35) * (1. - density * .92);
	}
	col = mix(col, ground.rgb, smoothstep(0., -.10, d.y));
	COLOR = col * brightness;
}
