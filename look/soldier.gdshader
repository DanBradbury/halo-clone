// The soldier's armour. tools/sculpt_soldier.py makes the mesh and both textures.
// Vertex red says which material a solid is made of, in the order of the list in tools/sculpt.py.
// `relief` holds normals in the space of each rigid part, so limbs mirror and no tangents are needed.
// `mask` holds contact shading, exposed edges, and where a painted plate has its darker second coat.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// As it is written, in sRGB. Converted below, the same way as the vertex colours of armor.gdshader.
uniform vec3 paint = vec3(.5);
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 lp;

// The paint colours are chosen bright for the HUD; armour wears a deeper shade of them.
const float paint_depth = .74;
const vec3 GUNMETAL = vec3(.105, .113, .123);

void vertex() {
	lp = VERTEX;
}

void fragment() {
	int kind = int(COLOR.r * 255. / 32.);
	vec3 local = normalize(texture(relief, UV).xyz * 2. - 1.);
	vec3 baked = texture(mask, UV).rgb;
	float shade = baked.r;
	float edge = baked.g;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * local);

	vec3 a = abs(local);
	vec2 uv = a.x > a.y && a.x > a.z ? lp.zy : (a.y > a.z ? lp.xz : lp.xy);
	vec4 mid = texture(detail, uv * 1.7 + .13);
	vec4 fine = texture(detail, uv * 5.3 + .57);
	float worn = mid.r * .45 + fine.r * .30 + fine.g * .25;
	// Dust settles in the seams and low on the plates.
	float dirt = clamp((1. - shade) * .9 + smoothstep(.45, .8, mid.r) * .35, 0., 1.);
	float facing = clamp(dot(NORMAL, VIEW), 0., 1.);
	float glance = pow(1. - facing, 3.5);

	vec3 color = GUNMETAL;
	float rough = .5;
	float metal = .30;
	vec3 lit = vec3(0.);
	vec3 sheen = vec3(.035, .040, .046);
	if (kind == 0) {
		// Satin paint over metal. It goes at the edges first, and unevenly.
		float bare = baked.b;
		vec3 base = mix(pow((paint + .055) / 1.055, vec3(2.4)), paint / 12.92, step(paint, vec3(.04045))) * paint_depth;
		base = max(mix(vec3(dot(base, vec3(.2126, .7152, .0722))), base, 1.2), vec3(0.));
		color = mix(base, mix(base * .30, GUNMETAL, .45), bare) * (.86 + .26 * fine.g);
		float chip = smoothstep(.56, .70, worn * .62 + edge * .34);
		color = mix(color, vec3(.30, .31, .32), chip * .75);
		rough = mix(.44 + .14 * mid.r + .10 * (fine.g - .5), .34, chip);
		metal = mix(mix(.12, .35, bare), .85, chip);
		sheen = mix(base * 1.25 + .008, sheen, bare);
	} else if (kind == 1) {
		color *= .85 + .3 * fine.g;
		float chip = smoothstep(.50, .78, worn * .5 + edge * .5);
		color = mix(color, vec3(.24, .25, .26), chip * .6);
		rough = .46 + .16 * mid.r;
	} else if (kind == 2) {
		color = vec3(.029, .032, .037) * (.8 + .4 * fine.g);
		rough = .82;
		metal = 0.;
	} else if (kind == 3) {
		color = vec3(.034, .037, .042) * (.8 + .4 * fine.g) + vec3(.02) * edge;
		rough = .62;
		metal = 0.;
	} else if (kind == 4) {
		// Gold mirror: deep and warm face on, pale where it curves away.
		color = mix(vec3(.86, .46, .10), vec3(1., .74, .38), glance);
		rough = .10 + .06 * mid.b;
		metal = 1.;
		lit = vec3(.090, .040, .006) * (.35 + .65 * facing);
		sheen = vec3(0.);
	} else if (kind == 5) {
		color = vec3(.10, .30, .36);
		rough = .4;
		metal = 0.;
		lit = vec3(.36, 1.05, 1.30);
		sheen = vec3(0.);
	} else {
		color = vec3(.27, .28, .29) * (.8 + .4 * fine.g);
		rough = .38;
		metal = .8;
	}
	if (kind != 4 && kind != 5) {
		color = mix(color, color * .45 + vec3(.010, .010, .009), dirt * .55);
		rough = mix(rough, .8, dirt * .5);
		color *= mix(.55, 1., shade);
		// A faint fill, stronger along the outline, keeps a soldier in deep shade from turning into a cut-out.
		lit += sheen * (glance * .85 + .26) * shade;
	}
	ALBEDO = color;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = .5;
	EMISSION = lit;
	AO = shade;
	AO_LIGHT_AFFECT = .25;
}
