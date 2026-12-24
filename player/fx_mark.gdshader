// Bullet holes and burns. INSTANCE_CUSTOM: kind (0 bullet, 1 scorch, 2 energy burn), heat, seed, opacity.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;

varying flat vec4 info;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float grain(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}

void vertex() { info = INSTANCE_CUSTOM; }

void fragment() {
	vec2 p = (UV - .5) * 2.;
	float r = length(p);
	float n = grain(p * 3.5 + info.z * 53.) * .6 + grain(p * 9. + info.z * 19.) * .4;
	float ragged = r + (n - .5) * .55;
	float hole, dirt, rim = 0.;
	if (info.x < .5) {
		// A dark pit inside a ring of freshly chipped stone.
		hole = smoothstep(.34, .26, ragged);
		rim = smoothstep(.56, .42, ragged) - hole;
		dirt = smoothstep(1., .35, ragged) * .45;
	} else {
		hole = smoothstep(.75, .1, ragged) * .8;
		dirt = smoothstep(1., .2, ragged) * .75;
	}
	vec3 col = mix(vec3(.018, .019, .02), vec3(.34, .35, .32), clamp(rim, 0., 1.) * .7);
	float cover = clamp(max(max(hole * .96, rim * .8), dirt), 0., 1.) * info.w;
	float glow = info.y * smoothstep(.62, .05, ragged);
	ALBEDO = col + COLOR.rgb * glow * 2.2;
	ALPHA = max(cover, min(glow, 1.)) * smoothstep(1., .85, r);
}
