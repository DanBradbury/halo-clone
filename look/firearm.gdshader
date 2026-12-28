// UV.x carries bevel wear. Vertex alpha selects the finish on each machined part.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool first_person = false;

varying vec3 local_pos;
varying vec3 local_normal;

void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	vec3 a = abs(local_normal);
	bool side = a.x > a.y && a.x > a.z;
	vec2 uv = side ? local_pos.zy : (a.y > a.z ? local_pos.xz : local_pos.xy);
	vec4 mottling = texture(detail, uv * 2.4 + .18);
	vec4 grit = texture(detail, uv * 8.0 + .71);
	vec2 grain = texture(detail_normal, uv * 8.0).xy * 2.0 - 1.0;
	vec3 tint = pow((COLOR.rgb + .055) / 1.055, vec3(2.4));
	float tag = COLOR.a;
	if (tag < .15) {
		// Convex, blue-coated ocular. The inner reflection shifts behind the rim.
		vec2 xy = UV * 2.0 - 1.0;
		vec3 eye = normalize(transpose(mat3(VIEW_MATRIX * MODEL_MATRIX)) * VIEW);
		vec2 inner = xy - eye.xy * .55;
		float window = 1.0 - smoothstep(.45, 1.02, length(inner));
		float crescent = smoothstep(.68, .94, length(inner)) * (1.0 - smoothstep(.94, 1.0, length(inner)));
		vec3 coat = mix(vec3(.006,.009,.026), vec3(.014,.070,.103), window);
		coat += vec3(.055,.13,.19) * crescent * max(0.0, -xy.y);
		float glint = 1.0 - smoothstep(.045, .36, length((xy + eye.xy * .37 - vec2(-.31,.48)) * vec2(1.,2.)));
		coat += vec3(.12,.16,.21) * glint;
		ALBEDO = coat;
		EMISSION = coat * .32;
		ROUGHNESS = .11;
		METALLIC = .64;
		SPECULAR = .66;
	} else if (tag < .23) {
		// Light trapped in each shard brightens its edges and travels toward the tip.
		float tip = smoothstep(.0,.128,-local_pos.z);
		float flare = pow(1.0 - clamp(dot(NORMAL, VIEW),0.,1.),2.0);
		float vein = smoothstep(.57,.79,mottling.r * .6 + grit.r * .4);
		float pulse = .5 + .5 * sin(39.0 * local_pos.z + TIME * 3.0);
		vec3 core = mix(vec3(.095,.012,.25),tint,tip*.69 + flare*.31);
		ALBEDO = core;
		EMISSION = core * (.34 + .47 * tip + .30 * vein + .13 * pulse) + vec3(.46,.29,.44) * flare;
		ROUGHNESS = .18;
		METALLIC = .3;
	} else if (tag < .35) {
		ALBEDO = tint;
		EMISSION = tint * 1.18;
		ROUGHNESS = .36;
	} else {
		float rubber = 1.0 - smoothstep(.50, .65, tag);
		float steel = smoothstep(.80, .97, tag);
		float dirt = smoothstep(.32,.77, mottling.r * .68 + grit.r * .32);
		float wear = smoothstep(.44,.79, grit.r * .45 + mottling.r * .42 + grit.a * .13 + .13);
		float scuff = UV.x * wear * .52 + (.25 * mottling.b + .30 * grit.b) * dirt;
		scuff *= 1.0 - rubber * .92;
		vec3 base = tint * (.88 + .30 * grit.g) * (1.0 - dirt * .37);
		ALBEDO = mix(base, vec3(.34,.35,.36), scuff);
		ROUGHNESS = clamp(.49 + .19 * rubber - .14 * steel + .17 * dirt + .16 * (grit.g - .5) - .19 * scuff, .19, .85);
		METALLIC = mix(.38 + .38 * steel, .04, rubber);
		vec3 bump = side ? vec3(0.,grain.y,grain.x) : (a.y > a.z ? vec3(grain.x,0.,grain.y) : vec3(grain,0.));
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX * MODEL_MATRIX) * bump / length(MODEL_MATRIX[0].xyz) * (.037 + .07 * rubber));
		// Soft reflected light along the upper planes keeps dark finishes readable
		// when the first-person mesh is inside the camera's near shadow range.
		if (first_person) {
			float fill = max(dot(NORMAL,normalize(vec3(-.48,.76,.45))), 0.);
			float rim = pow(1. - max(0.,dot(NORMAL,VIEW)), 3.);
			EMISSION = ALBEDO * (.095 + .24 * fill) + vec3(.044,.054,.068) * rim * (.32 + fill);
		}
	}
	// Compatibility lights materials in sRGB. Convert the linear finishes
	// once at the output so the dark slide and ocular keep their midtones.
	if (OUTPUT_IS_SRGB) {
		ALBEDO = pow(ALBEDO, vec3(1.0 / 2.2));
		EMISSION = pow(max(EMISSION, vec3(0.0)), vec3(1.0 / 2.2)) * .68;
	}
}
