// Every leaf in the jungle. Cards sample a 2x2 atlas; COLOR.r is how freely a vertex swings in the wind
// and COLOR.g darkens the inside of a crown. Normals point away from the crown's middle for soft shading.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D atlas : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.);
uniform float wind = 1.;
varying vec3 shade;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	float gust = .6 + .4 * sin(TIME * .43 + root.x * .07 + root.z * .05);
	vec3 sway = vec3(sin(TIME * 1.1 + at.x * .5 + at.y * .3), .35 * sin(TIME * 1.7 + at.z * .9), cos(TIME * .9 + at.z * .5));
	float scale = max(length(MODEL_MATRIX[0].xyz), .01);
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * sway) * COLOR.r * .13 * gust * wind;
	float pick = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 43758.5);
	shade = mix(vec3(.72, .86, .62), vec3(1.14, 1.05, .78), pick) * mix(.30, .86, COLOR.g) * tint;
}

void fragment() {
	vec4 leaf = texture(atlas, UV);
	ALBEDO = leaf.rgb * shade;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = .38;
	ROUGHNESS = .62;
	SPECULAR = .28;
	BACKLIGHT = leaf.rgb * shade * vec3(.95, 1.05, .40);
	// Both sides of a card keep the crown's own normal.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
