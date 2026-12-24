// Utilitarian, worn weapon metal: matte paint, grime in the middle of each plate,
// bare steel rubbed through along the edges and fine handling scratches.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(.29, .31, .29, 1.);
uniform vec3 extents = vec3(.1);
uniform int shape = 0; // 0 block, 1 tube along local Y
uniform float wear = 1.;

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
	vec3 d = max(extents - abs(lp), vec3(0.));
	float edge;
	if (shape == 1) {
		edge = max(extents.x - length(lp.xz), d.y);
	} else {
		// Distance to the nearest edge is the second-smallest face distance.
		edge = min(min(max(d.x, d.y), max(d.y, d.z)), max(d.x, d.z));
	}
	float n = grain(lp * 160.) * .6 + grain(lp * 420.) * .4;
	float rub = (1. - smoothstep(.002, .011 + n * .006, edge)) * smoothstep(.35, .6, n) * wear;
	float grime = grain(lp * 38.) * .6 + grain(lp * 95.) * .4;
	float sc = abs(fract(lp.x * 210. + lp.z * 90. + lp.y * 40. + grain(lp * 60.) * 3.) - .5);
	float scratch = (1. - smoothstep(0., .05, sc)) * smoothstep(.62, .78, grain(lp * 55. + 4.)) * wear;

	vec3 col = albedo.rgb * (.78 + .38 * grime);
	col = mix(col, col * 1.6 + .03, scratch * .5);
	col = mix(col, vec3(.42, .43, .41), rub * .85);
	ALBEDO = col;
	ROUGHNESS = mix(.78, .36, max(rub, scratch * .5));
	METALLIC = mix(.18, .85, rub);
	SPECULAR = .45;
}
