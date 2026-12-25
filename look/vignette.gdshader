// Edge-of-screen state: red while hurt, amber as the shield breaks, cyan as it recharges.
// The middle of the screen is always left clear, so it never hides a target.
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(1., .15, .08, 1.);
uniform float level = 0.;

void fragment() {
	vec2 p = (UV - .5) * 2.;
	float r = pow(pow(abs(p.x), 3.2) + pow(abs(p.y), 3.2), 1. / 3.2);
	COLOR = vec4(tint.rgb, smoothstep(.90, 1.26, r) * level);
}
