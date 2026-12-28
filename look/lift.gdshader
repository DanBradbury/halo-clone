shader_type spatial;

uniform vec4 tint : source_color;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float boost = 0.0;
varying vec2 deck;

void vertex() {
	deck = VERTEX.xz;
}

void fragment() {
	vec4 grain = texture(wear, deck * 1.65);
	float smudge = texture(wear, deck * .42).r;
	float lamp = UV.x;
	float r = length(deck);
	vec3 metal = COLOR.rgb * (.58 + grain.r * .54 + smudge * .23);
	metal += grain.b * .075 * smoothstep(.43,.66,smudge);
	ALBEDO = metal;
	ROUGHNESS = clamp(.42 + (grain.g - .5) * .42 + grain.a * .22, .24, .82);
	METALLIC = (1. - lamp) * .62;
	float vane = smoothstep(.265, .28, r) * (1. - smoothstep(.47, .48, r));
	float spill = exp(-abs(r - .59)*47.) * .28 + vane * .11;
	float power = 1. + boost * 1.05;
	EMISSION = tint.rgb * power * (spill + lamp * mix(1.32, .62, vane));
}
