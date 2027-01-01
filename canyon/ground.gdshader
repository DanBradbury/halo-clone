// The floor and walls of the canyon: banded sandstone where it is steep, sand and dry grass where it is flat,
// and bare wheel tracks where COLOR.r says so.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 rock : source_color = vec4(.50, .27, .17, 1.);
uniform vec4 pale_rock : source_color = vec4(.62, .40, .26, 1.);
uniform vec4 dark_rock : source_color = vec4(.33, .17, .12, 1.);
uniform vec4 sand : source_color = vec4(.52, .36, .24, 1.);
uniform vec4 grass : source_color = vec4(.34, .32, .16, 1.);
uniform vec4 dirt : source_color = vec4(.40, .25, .16, 1.);
varying vec3 at;
varying vec3 up;
varying float worn;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	worn = COLOR.r;
}

void fragment() {
	vec3 n = normalize(up);
	float far = smoothstep(25., 130., length(VERTEX));
	float broad = texture(detail, at.xz * .0061).r;
	float patchy = texture(detail, at.xz * .023 + .4).r;
	float fine = texture(detail, at.xz * .31).r;
	// Strata run level across the cliffs, with a slow sag so that they never look ruled.
	float side = at.x * .7 + at.z * .7;
	float sag = (texture(detail, vec2(side, at.y) * .0043).r - .5) * 7.;
	float layer = at.y + sag;
	float bands = texture(detail, vec2(layer * .047, .37)).r;
	float seams = texture(detail, vec2(layer * .19, .71)).r;
	float streaks = texture(detail, vec2(side * .11, at.y * .018)).r;
	float chips = texture(detail, vec2(side, at.y * 1.7) * .17).r;
	vec3 cliff = mix(rock.rgb, pale_rock.rgb, smoothstep(.46, .70, bands) * .8);
	cliff = mix(cliff, dark_rock.rgb, smoothstep(.54, .68, seams) * .55);
	cliff *= .62 + .44 * streaks + .34 * mix(chips, .5, far);
	float green = smoothstep(.46, .62, patchy * .55 + broad * .45) * (1. - worn);
	vec3 floor_tint = mix(sand.rgb, grass.rgb, green * .8);
	floor_tint = mix(floor_tint, dirt.rgb, worn * (.55 + .45 * fine));
	floor_tint *= .70 + .22 * broad + .34 * mix(fine, .5, far);
	float flatness = smoothstep(.70, .87, n.y + (chips - .5) * .22);
	ALBEDO = mix(cliff, floor_tint, flatness);
	ROUGHNESS = .94;
	SPECULAR = .25;
	vec3 grain = texture(detail_normal, at.xz * .27).xyz * 2. - 1.;
	vec3 face = texture(detail_normal, vec2(side, at.y) * .13).xyz * 2. - 1.;
	vec3 along = normalize(vec3(-n.z, 0., n.x) + vec3(.0001, 0., 0.));
	vec3 rough = mix(along * face.x + vec3(0., 1., 0.) * (face.y + (seams - .5) * 1.4), vec3(grain.x, 0., grain.y) * .6, flatness);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + rough * .5 * (1. - far * .6)), 0.)).xyz);
}
