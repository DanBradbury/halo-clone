// Powered armour driven by the soldier's vertex colours.
// Vertex alpha tags special parts: below .75 is the visor, below .95 is the lit trim and emblem.
// Saturated (team-painted) plates are lacquered ceramic that chips to bare metal; the dark under-suit stays matte.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 lp;
varying vec3 ln;
varying float rim;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	rim = UV.x;
}

void fragment() {
	vec3 src = COLOR.rgb;
	vec3 c = mix(pow((src + .055) / 1.055, vec3(2.4)), src / 12.92, step(src, vec3(.04045)));
	float tag = COLOR.a;
	float sat = max(src.r, max(src.g, src.b)) - min(src.r, min(src.g, src.b));
	float plain = step(.95, tag);
	float paint = smoothstep(.09, .2, sat) * plain;

	vec3 a = abs(normalize(ln));
	vec2 uv = a.x > a.y && a.x > a.z ? lp.zy : (a.y > a.z ? lp.xz : lp.xy);
	vec4 mid = texture(detail, uv * 1.7 + .13);
	vec4 fine = texture(detail, uv * 5.3 + .57);
	vec3 bump = texture(detail_normal, uv * mix(9., 3.4, paint)).xyz * 2. - 1.;

	// Broad stains break up the lacquer. Pits and scratches reveal primer
	// and bare metal mostly at the exposed edges of plates.
	float wear = mid.r * .46 + fine.r * .26 + mid.a * .17 + fine.g * .11 + rim * .115;
	float chip = smoothstep(.744, .776, wear) * paint;
	float primer = smoothstep(.690, .746, wear) * (1. - chip) * paint;
	float scratch = (fine.b * .65 + mid.b * .24) * smoothstep(.37, .60, mid.r) * paint;
	float grime = smoothstep(.40, .75, mid.g * .4 + mid.r * .6);

	vec3 albedo = c * (.76 + .36 * fine.g) * (1. - grime * .48);
	albedo += vec3(.032,.024,.016) * grime * paint;
	albedo = mix(albedo, albedo * .35, primer * .8);
	albedo = mix(albedo, vec3(.32, .33, .33), clamp(chip + scratch * .55, 0., 1.));
	// Rims and chamfers lose their paint first, unevenly.
	float worn = smoothstep(.62, 1., rim) * smoothstep(.54, .74, wear + fine.g * .14) * plain;
	albedo = mix(albedo, vec3(.38, .39, .39) * (.7 + .5 * fine.g), worn * mix(.17, .52, paint));
	float rough = mix(.72, .58 + grime * .23 + (fine.g - .5) * .20, paint);
	float met = mix(.05, .23, paint);
	rough = mix(rough, .32, chip);
	met = mix(met, .9, max(chip, worn * .8));
	// The under-suit is a ribbed weave. Fade it before it can shimmer at range.
	float cloth = (1. - paint) * plain * step(max(src.r, max(src.g, src.b)), .20);
	float rib = sin(lp.y * 520. + lp.x * 290.) * sin(lp.y * 520. - lp.x * 290.);
	float close = 1. - smoothstep(.25, .9, fwidth(lp.y * 520.));
	albedo *= 1. + rib * .22 * close * cloth;

	if (tag < .75) {
		// Amber mirror coating darkens under the brow and near the seal.
		float glancing = pow(1. - clamp(dot(NORMAL, VIEW), 0., 1.), 3.);
		float amber = .42 + .58 * smoothstep(.108, .166, lp.y);
		albedo = c * amber * (1. - glancing * .58);
		rough = .115 + .13 * mid.b;
		met = .95;
		bump *= .025;
		EMISSION = c * .060;
	} else if (tag < .95) {
		albedo = c;
		rough = .35;
		met = 0.;
		EMISSION = c * .50;
	} else {
		// Cloth and rubber get a little edge sheen so the under-suit doesn't drop out to black.
		RIM = .22 * (1. - paint);
		RIM_TINT = .2;
	}
	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, .05, 1.);
	METALLIC = met;
	SPECULAR = mix(.5, .36, paint);
	vec3 relief = a.x > a.y && a.x > a.z ? vec3(0., bump.y, bump.x) : (a.y > a.z ? vec3(bump.x, 0., bump.y) : vec3(bump.xy, 0.));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(relief, 0.)).xyz * mix(.16, .095, paint));
}
