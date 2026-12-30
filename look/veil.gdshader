// The dark wash between the live 3D scene and the menu text: heavy on the left, or even across the screen.
shader_type canvas_item;

uniform vec4 shade : source_color = vec4(.012, .030, .042, 1.);
uniform float left = .94;
uniform float right = .05;
// Where across the screen the wash has reached its right-hand strength.
uniform float reach = .66;

void fragment() {
	float across = mix(left, right, smoothstep(.10, reach, UV.x));
	float ends = smoothstep(.72, 1., abs(UV.y * 2. - 1.)) * .35;
	COLOR = vec4(shade.rgb, clamp(max(across, ends), 0., 1.));
}
