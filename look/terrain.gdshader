// Distant mountains: grass on the shelves, bare strata on the cliffs, snow where it is high and flat.
shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform vec4 rock : source_color = vec4(.40, .36, .33, 1.);
uniform vec4 grass : source_color = vec4(.24, .30, .17, 1.);
uniform vec4 snow : source_color = vec4(.90, .92, .95, 1.);
uniform float snow_line = 74.;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 at;
varying vec3 up;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	up = NORMAL;
}

void fragment() {
	vec3 n = normalize(up);
	float n1 = texture(detail, at.xz * .006).r;
	float n2 = texture(detail, vec2(at.x + at.z, at.y * 2.4) * .021).r;
	float n3 = texture(detail, at.xz * .037 + at.y * .02).g;
	vec3 cliff = rock.rgb * (.55 + n2 * .9) * (.8 + n3 * .4);
	float flatness = smoothstep(.62, .84, n.y + (n1 - .5) * .35);
	vec3 col = mix(cliff, grass.rgb * (.6 + n3 * .8), flatness);
	float cap = smoothstep(snow_line - 8., snow_line + 12., at.y + (n1 - .5) * 46.) * smoothstep(.42, .70, n.y + (n2 - .5) * .3);
	ALBEDO = mix(col, snow.rgb, cap);
	ROUGHNESS = .95;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + vec3(n2 - .5, 0., n3 - .5) * 1.1), 0.)).xyz);
}
