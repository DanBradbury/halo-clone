// Camera-facing explosion and impact light. INSTANCE_CUSTOM: mode (0 glow, 1 fireball, 2 ring), seed, progress.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

varying flat vec3 info;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float grain(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}

void vertex() { info = INSTANCE_CUSTOM.xyz; }

void fragment() {
	vec2 p = (UV - .5) * 2.;
	float r = length(p);
	float shape;
	if (info.x < .5) {
		shape = exp(-r * r * 7.) + .8 * exp(-r * r * 40.);
	} else if (info.x < 1.5) {
		// The noise threshold rises with age, so the fireball tears into rags as it cools.
		float n = grain(p * 2.6 + info.y * 31.) * .6 + grain(p * 6.5 - info.y * 17.) * .4;
		shape = smoothstep(1., .25, r + (n - .35) * 1.1 + info.z * .55) * (1.35 - info.z);
	} else {
		shape = smoothstep(.16, 0., abs(r - .82)) * .9;
	}
	shape *= smoothstep(1., .8, r) * COLOR.a;
	ALBEDO = mix(COLOR.rgb, vec3(1., .97, .9), smoothstep(.75, 1.5, shape) * .8) * shape;
}
