// Broken streams of cool vapour rise from the annular exhaust.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color;
uniform float boost = 0.0;
varying float height;

void vertex() {
	height = VERTEX.y + 1.6;
	float curl = sin(5. * height - TIME * 4. + UV.x * 18.8496);
	VERTEX.xz *= 1. + smoothstep(0., 1.8, height) * (.09 + .19 * boost) * curl;
}

void fragment() {
	float u = UV.x;
	float t = TIME * .39;
	float y = height;
	float wisp = texture(noise_map, vec2(u * 2., y * .2 - t)).r;
	float jet = texture(noise_map, vec2(u * 5. + .08 * wisp, y * .26 - t * 2.)).g;
	float edge = smoothstep(.04, .48, abs(dot(normalize(NORMAL), normalize(VIEW))));
	float haze = smoothstep(.28,.78, wisp) * (.16 + .84 * smoothstep(.36,.72,jet));
	// The burst climbs with the rider, leaving clear air at deck level.
	float age = .72 * (1. - sqrt(max(0., boost)));
	float front = age * (15. - 8. * age);
	float wake = 1. - smoothstep(.0, 1.6, abs(y - front));
	float falloff = exp(-y * 1.64) + boost * (.22 + .80 * wake);
	float soft = smoothstep(.0,.12,y) * (1. - smoothstep(2.0,3.2,y));
	float near_fade = smoothstep(.32,1.25,length(VERTEX));
	ALBEDO = tint.rgb * (.42 + .21 * boost);
	ALPHA = edge * soft * near_fade * haze * falloff;
}
