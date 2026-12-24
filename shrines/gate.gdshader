shader_type spatial;
render_mode unshaded, cull_disabled;

void fragment() {
	vec2 p = (UV - .5) * vec2(1.0, 1.5);
	float r = length(p);
	float ripple = .5 + .5 * cos(35.0 * r + TIME * 2.3 + sin(p.y * 9.0 - TIME) * .45);
	float ring = pow(ripple, 9.0);
	float edge = smoothstep(.31, .52, abs(p.x)) + smoothstep(.53,.75,abs(p.y));
	ALBEDO = mix(vec3(.02,.07,.09), vec3(.62,1.15,1.25), .31 * ring + .49 * clamp(edge,0.,1.));
	ALPHA = .84;
}
