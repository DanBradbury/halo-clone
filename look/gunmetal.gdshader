// Weapon finish: phosphated steel and painted alloy with rubbed edges, fine grain and handling marks.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 albedo : source_color = vec4(.29, .31, .29, 1.);
uniform vec3 extents = vec3(.1);
uniform int shape = 0; // 0 block, 1 tube along local Y
uniform float wear = 1.;
uniform float metal = .65;
uniform float rough = .46;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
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
	vec3 a = abs(ln);
	vec2 uv = a.x > a.y && a.x > a.z ? lp.zy : (a.y > a.z ? lp.xz : lp.xy);
	vec4 mid = texture(detail, uv * 1.7);
	vec4 fine = texture(detail, uv * 6.3 + .37);
	vec3 bump = texture(detail_normal, uv * 7.).xyz * 2. - 1.;

	float rub = (1. - smoothstep(.0015, .0065 + mid.r * .007, edge)) * smoothstep(.40, .62, fine.r * .6 + mid.g * .4) * wear;
	float scratch = fine.b * smoothstep(.46, .62, mid.r) * wear;
	float grime = smoothstep(.45, .75, mid.r * .7 + fine.g * .3);

	vec3 col = albedo.rgb * (.80 + .40 * fine.g) * (1. - grime * .28);
	col = mix(col, vec3(.50, .51, .50), clamp(rub * .8 + scratch * .30, 0., 1.));
	ALBEDO = col;
	ROUGHNESS = clamp(rough + (fine.g - .5) * .22 + grime * .16 - rub * .14, .12, 1.);
	METALLIC = mix(metal, .95, rub);
	SPECULAR = .5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(bump.x, bump.y, bump.x * bump.y, 0.)).xyz * .07);
}
