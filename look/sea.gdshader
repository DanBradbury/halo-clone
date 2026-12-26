// Open water far below the arena.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, shadows_disabled;

uniform vec4 deep : source_color = vec4(.03, .13, .18, 1.);
uniform vec4 shallow : source_color = vec4(.16, .38, .42, 1.);
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 at;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xz; }

void fragment() {
	vec3 a = texture(detail_normal, at * .011 + TIME * vec2(.004, .002)).xyz * 2. - 1.;
	vec3 b = texture(detail_normal, at * .037 - TIME * vec2(.006, .009)).xyz * 2. - 1.;
	vec3 n = normalize(vec3((a.x + b.x) * .28, 1., (a.y + b.y) * .28));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	float glance = pow(1. - max(dot(NORMAL, VIEW), 0.), 4.);
	ALBEDO = mix(shallow.rgb, deep.rgb, .75 - glance * .4);
	ROUGHNESS = .16;
	SPECULAR = .6;
}
