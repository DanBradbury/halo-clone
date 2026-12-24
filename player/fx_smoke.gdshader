// Soft smoke and dust. INSTANCE_CUSTOM: seed, progress.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

varying flat float pattern;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float grain(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}

void vertex() { pattern = INSTANCE_CUSTOM.x; }

void fragment() {
	vec2 p = (UV - .5) * 2.;
	float r = length(p);
	float n = grain(p * 1.9 + pattern * 37.) * .6 + grain(p * 4.7 + pattern * 11.) * .4;
	ALBEDO = COLOR.rgb * (.72 + .55 * n);
	ALPHA = smoothstep(1., .1, r + (n - .4) * .9) * smoothstep(1., .75, r) * COLOR.a;
}
