// The soldiers' armour: the artist's painted texture with its plates recoloured for the team.
// The mask says what is what. Red: painted plates. Green: ceramic trim. Blue: the faceplate.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 team : source_color = vec3(.5);
uniform vec3 trim : source_color = vec3(.56, .57, .56);
uniform vec3 glass : source_color = vec3(.95, .58, .14);
uniform sampler2D suit : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D mask : filter_linear_mipmap_anisotropic;

void fragment() {
	vec3 src = texture(suit, UV).rgb;
	vec3 part = texture(mask, UV).rgb;
	float light = dot(src, vec3(.2126, .7152, .0722));
	// Everything unmasked is under-suit, or bare metal where the paint has worn off an edge.
	vec3 bare = vec3(light) * mix(vec3(.94, 1., 1.06), vec3(1.), smoothstep(.1, .4, light));
	float metal = smoothstep(.10, .34, light);
	vec3 albedo = bare * .7 + .006;
	// Team colours have to read at a distance and in any light, so they are a little stronger here than on the HUD.
	vec3 paint = max(mix(vec3(dot(team, vec3(.2126, .7152, .0722))), team, 1.4), 0.);
	// Stains and scratches in the painting carry over as shading around each area's usual brightness.
	albedo = mix(albedo, paint * clamp(.50 + light / .16, .50, 1.15), part.r);
	albedo = mix(albedo, trim * clamp(light / .26, .25, 1.1), part.g);
	float rough = mix(mix(.74, .36, metal), .46, part.r);
	rough = mix(rough, .52, part.g);
	float shine = mix(metal * .85, .16, part.r) * (1. - part.g);
	float facing = clamp(dot(NORMAL, VIEW), 0., 1.);
	albedo = mix(albedo, glass * (.48 + .45 * facing), part.b);
	rough = mix(rough, .12, part.b);
	shine = mix(shine, .92, part.b);
	EMISSION = glass * part.b * .03;
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = shine;
	SPECULAR = mix(.35, .5, part.b);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.1;
	RIM = .08 * (1. - part.b);
	RIM_TINT = .4;
}
