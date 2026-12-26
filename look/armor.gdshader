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

	float wear = mid.r * .55 + fine.r * .45;
	float chip = smoothstep(.752, .766, wear) * paint;
	float primer = smoothstep(.738, .752, wear) * (1. - chip) * paint;
	float scratch = fine.b * smoothstep(.47, .60, mid.r) * paint;
	float grime = smoothstep(.40, .75, mid.g * .4 + mid.r * .6);

	vec3 albedo = c * (.88 + .24 * fine.g) * (1. - grime * .30);
	albedo = mix(albedo, albedo * .35, primer * .8);
	albedo = mix(albedo, vec3(.42, .43, .43), clamp(chip + scratch * .35, 0., 1.));
	// Rims and chamfers lose their paint first, unevenly.
	float worn = smoothstep(.62, 1., rim) * smoothstep(.54, .74, wear + fine.g * .14) * plain;
	albedo = mix(albedo, vec3(.50, .51, .51) * (.7 + .5 * fine.g), worn * mix(.22, .60, paint));
	float rough = mix(.72, .54 + grime * .20 + (fine.g - .5) * .14, paint);
	float met = mix(.05, .30, paint);
	rough = mix(rough, .32, chip);
	met = mix(met, .9, max(chip, worn * .8));
	// The under-suit is a ribbed weave. Fade it before it can shimmer at range.
	float cloth = (1. - paint) * plain * step(max(src.r, max(src.g, src.b)), .20);
	float rib = sin(lp.y * 520.);
	float close = 1. - smoothstep(.25, .9, fwidth(lp.y * 520.));
	albedo *= 1. + rib * .22 * close * cloth;

	if (tag < .75) {
		// Mirrored gold visor.
		albedo = c;
		rough = .07;
		met = .95;
		bump = vec3(0.);
		EMISSION = c * .10;
	} else if (tag < .95) {
		albedo = c;
		rough = .35;
		met = 0.;
		EMISSION = c * .95;
	} else {
		// Cloth and rubber get a little edge sheen so the under-suit doesn't drop out to black.
		RIM = .35 * (1. - paint);
		RIM_TINT = .2;
	}
	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, .05, 1.);
	METALLIC = met;
	SPECULAR = mix(.5, .36, paint);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(bump.x, bump.y, bump.x * bump.y, 0.)).xyz * mix(.16, .05, paint));
}
