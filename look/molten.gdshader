// Molten metal: a dark crust that breaks along drifting seams. `flow` is in metres per second along the surface.
shader_type spatial;
render_mode unshaded;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 hot : source_color = vec4(1., .74, .30, 1.);
uniform vec4 cool : source_color = vec4(.75, .13, .02, 1.);
uniform vec2 flow = vec2(.12, .05);
uniform float crust = .55;
varying vec2 at;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	at = abs(NORMAL.y) > .5 ? w.xz : vec2(w.x + w.z, w.y);
}

void fragment() {
	vec2 bend = texture(detail, at * .11 + TIME * flow * .05).rg - .5;
	float broad = texture(detail, at * .09 + bend * .22 - TIME * flow * .09).r;
	float fine = texture(detail, at * .31 + bend * .35 - TIME * flow * .31).g;
	float heat = smoothstep(crust - .22, crust + .30, broad * .6 + fine * .55);
	ALBEDO = mix(cool.rgb * .35, mix(cool.rgb * 1.4, hot.rgb * 2.6, heat), smoothstep(.02, .45, heat));
}
