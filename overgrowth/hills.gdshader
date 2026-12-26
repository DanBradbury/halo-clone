// Forested ground outside the walls. Close in it is leaf litter; further off the lumps in the mesh read as treetops.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float edge = 36.; // how far the ruin reaches from the middle of the map
varying vec3 at;
varying float crown;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	crown = COLOR.r;
}

void fragment() {
	float broad = texture(detail, at.xz * .011).r;
	float mid = texture(detail, at.xz * .09 + at.y * .03).r;
	float fine = texture(detail, at.xz * .41 + at.y * .2).g;
	vec3 litter = mix(vec3(.050, .044, .020), vec3(.040, .070, .018), smoothstep(.4, .65, mid)) * (.6 + fine);
	vec3 leaves = mix(vec3(.020, .050, .014), vec3(.085, .130, .030), clamp(crown * .65 + (fine - .4) * .9, 0., 1.));
	leaves *= .75 + broad * .55;
	float far = smoothstep(edge - 3., edge + 11., length(at.xz));
	ALBEDO = mix(litter, leaves, far);
	ROUGHNESS = .95;
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.)).xyz);
	n = normalize(n + vec3(fine - .45, 0., mid - .45) * mix(.5, 1.5, far));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
}
