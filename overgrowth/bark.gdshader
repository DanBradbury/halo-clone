// Trunks and roots: ridged bark that follows the limb, with moss on the upper faces.
shader_type spatial;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 bark : source_color = vec3(.30, .24, .17);
uniform vec3 moss : source_color = vec3(.20, .27, .10);
varying vec3 world_normal;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float ridge = texture(detail, vec2(UV.x * 2.0, UV.y * .10)).r;
	float fine = texture(detail, vec2(UV.x * 5.0, UV.y * .55)).g;
	vec3 bump = texture(detail_normal, vec2(UV.x * 3.0, UV.y * .22)).xyz * 2. - 1.;
	float cover = smoothstep(.42, .70, texture(detail, at.xz * .19 + at.y * .11).g * .7 + max(world_normal.y, 0.) * .55);
	ALBEDO = mix(bark * (.35 + ridge * .95 + fine * .35), moss * (.55 + fine * .9), cover);
	NORMAL = normalize(NORMAL + TANGENT * bump.x * .7 + BINORMAL * bump.y * .35);
	ROUGHNESS = .92;
	SPECULAR = .2;
}
