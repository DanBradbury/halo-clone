// Heavy overcast: grey-green gradient, layered cloud banks and a sun glow diffused behind them.
shader_type sky;

uniform vec4 zenith : source_color = vec4(.20, .24, .23, 1.);
uniform vec4 horizon : source_color = vec4(.46, .52, .48, 1.);
uniform vec4 ground : source_color = vec4(.13, .15, .14, 1.);
uniform vec4 cloud_dark : source_color = vec4(.17, .20, .19, 1.);
uniform vec4 cloud_light : source_color = vec4(.50, .55, .52, 1.);
uniform vec4 sun_tint : source_color = vec4(.95, .93, .80, 1.);
uniform float cover = .55;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.;
	float a = .5;
	for (int i = 0; i < 5; i++) {
		v += noise(p) * a;
		p = p * 2.07 + vec2(1.7, 9.2);
		a *= .5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col = mix(horizon.rgb, zenith.rgb, smoothstep(0., .55, h));
	col = mix(col, ground.rgb, smoothstep(.0, -.12, h));
	if (h > -.02) {
		vec2 uv = d.xz / (max(h, 0.) + .1);
		float c = fbm(uv * .55);
		float density = smoothstep(1. - cover - .15, 1. - cover + .25, c);
		float shade = fbm(uv * 1.3 + 4.);
		vec3 cloud = mix(cloud_dark.rgb, cloud_light.rgb, shade * .8 + .1);
		col = mix(col, cloud, density * smoothstep(-.02, .18, h) * .92);
	}
	float s = max(dot(d, LIGHT0_DIRECTION), 0.);
	col += sun_tint.rgb * (pow(s, 90.) * 1.6 + pow(s, 8.) * .18) * (LIGHT0_ENABLED ? 1. : 0.);
	COLOR = col;
}
