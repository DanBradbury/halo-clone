// Shallow channels set into the temple floor.
shader_type spatial;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 location;
void vertex() {
	location = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}
void fragment() {
	vec3 a = texture(detail_normal, location * .21 + TIME * vec2(.021, .013)).xyz * 2. - 1.;
	vec3 b = texture(detail_normal, location * .47 - TIME * vec2(.017, .029)).xyz * 2. - 1.;
	vec2 slope = (a.xy + b.xy) * .30;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(slope.x, 1., slope.y)), 0.)).xyz);
	float crest = smoothstep(.35, .75, length(slope));
	ALBEDO = mix(vec3(.010,.045,.050),vec3(.10,.24,.24),crest);
	ROUGHNESS = .06;
	SPECULAR = .7;
}
