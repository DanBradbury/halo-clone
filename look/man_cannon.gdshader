// The lifts' worn steel for a housing with upright faces. Its lamps run toward the muzzle.
shader_type spatial;

uniform vec4 tint : source_color;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float boost = 0.0;
varying vec3 spot;
varying vec3 facing;

void vertex() {
	spot = VERTEX;
	facing = NORMAL;
}

void fragment() {
	vec3 side = abs(facing);
	vec2 face = side.y > max(side.x, side.z) ? spot.xz : (side.x > side.z ? spot.zy : spot.xy);
	vec4 grain = texture(wear, face * 1.65);
	float smudge = texture(wear, face * .42).r;
	float lamp = UV.x;
	vec3 metal = COLOR.rgb * (.58 + grain.r * .54 + smudge * .23);
	metal += grain.b * .075 * smoothstep(.43, .66, smudge);
	// Grime gathers where the arms meet the deck.
	metal *= mix(1., .62 + .38 * smoothstep(0., .5, spot.y), 1. - lamp);
	ALBEDO = metal;
	ROUGHNESS = clamp(.42 + (grain.g - .5) * .42 + grain.a * .22, .24, .82);
	METALLIC = (1. - lamp) * .62;
	// A slow pulse travels forward at rest. A launch sends a bright one after the rider.
	float idle = exp(-pow((fract(UV.y - TIME * .45) - .5) * 5., 2.));
	float front = 1. - sqrt(max(0., boost));
	float wake = boost * exp(-pow((UV.y - front * 2.2) * 2.6, 2.));
	EMISSION = tint.rgb * lamp * (.75 + .75 * idle + boost * .9 + wake * 2.4);
}
