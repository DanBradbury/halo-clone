// Dry grass: pale at the tips, dark at the root, stirring in the wind. COLOR.r is the height up a blade.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

varying float tall;
varying vec3 tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	tall = COLOR.r;
	float gust = sin(TIME * 1.3 + root.x * .21 + root.z * .17) * .6 + sin(TIME * 2.9 + root.x * .7) * .25;
	VERTEX.x += gust * .10 * tall * tall;
	float pick = fract(sin(dot(root.xz, vec2(12.99, 78.23))) * 43758.5);
	tint = mix(vec3(.34, .24, .11), vec3(.20, .21, .08), smoothstep(.45, .9, pick));
}

void fragment() {
	ALBEDO = tint * mix(.35, 1.15, tall);
	ROUGHNESS = .95;
	BACKLIGHT = tint * .25;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
