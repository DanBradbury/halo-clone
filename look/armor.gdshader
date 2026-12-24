// Battle-worn plate armour driven by the soldier's vertex colours.
// Vertex alpha tags special parts: below .75 is the visor, below .95 is the teal trim and emblem.
// Saturated (team-painted) plates get chipped paint, scratches and grime; the dark under-suit stays matte.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 lp;

float hash3(vec3 p) {
	p = fract(p * .31831 + vec3(.21, .47, .83));
	p *= 17.;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float grain(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec3 src = COLOR.rgb;
	vec3 c = mix(pow((src + .055) / 1.055, vec3(2.4)), src / 12.92, step(src, vec3(.04045)));
	float tag = COLOR.a;
	float sat = max(src.r, max(src.g, src.b)) - min(src.r, min(src.g, src.b));
	float lum = dot(src, vec3(.299, .587, .114));
	float plain = step(.95, tag);
	float paint = smoothstep(.09, .2, sat) * plain;

	float grime = grain(lp * 7.) * .6 + grain(lp * 19.) * .4;
	vec3 warp = lp * 58. + vec3(grain(lp * 17.), grain(lp * 17. + 5.), grain(lp * 17. + 9.)) * 2.2;
	float chips_n = grain(warp) * .7 + grain(lp * 140.) * .3;
	float chip = smoothstep(.765, .785, chips_n) * paint;
	float chip_rim = smoothstep(.72, .765, chips_n) * (1. - chip) * paint;
	float sc = abs(fract(lp.x * 37. + lp.y * 11. - lp.z * 23. + grain(lp * 9.) * 2.2) - .5);
	float scratch = (1. - smoothstep(0., .04, sc)) * smoothstep(.58, .72, grain(lp * 12. + 3.)) * plain * smoothstep(.05, .14, lum);

	float patch = smoothstep(.55, .85, grain(lp * 4.5 + 2.));
	vec3 albedo = c * (.86 + .28 * grime) * (1. - patch * .3 * plain);
	albedo = mix(albedo, albedo * .55, chip_rim * .7);
	albedo = mix(albedo, vec3(.30, .30, .28) * (.8 + grime * .4), chip);
	albedo = mix(albedo, albedo * 1.5 + .025, scratch * .55);
	float rough = mix(.66, .38, chip) - scratch * .1;
	float met = mix(.12 + .25 * (1. - paint), .75, chip);

	if (tag < .75) {
		// Polished gold visor with a faint inner glow.
		albedo = c * .8;
		rough = .16;
		met = .6;
		EMISSION = c * .22;
	} else if (tag < .95) {
		albedo = c * (.78 + .3 * grime);
		rough = .5;
		met = .2;
		EMISSION = c * .06;
	}
	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0., 1.);
	METALLIC = met;
}
