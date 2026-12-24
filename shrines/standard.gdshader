shader_type spatial;
render_mode cull_disabled;

uniform vec4 dye : source_color;
uniform int element;
varying float torn;

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 v = b - a;
	return length(p - a - v * clamp(dot(p - a, v) / dot(v, v), 0.0, 1.0));
}

void vertex() {
	float sway = sin(UV.y * 6.0 + TIME * 1.1) * sin(UV.x * 4.0 + TIME * .55);
	VERTEX.z += sway * UV.y * .09;
	torn = .87 + .12 * (1.0 - abs(UV.x * 2.0 - 1.0)) + .009 * sin(UV.x * 61.0);
}

void fragment() {
	if (UV.y > torn) { discard; }
	vec2 p = vec2((UV.x - .5) * 2.0, (.42 - UV.y) * 4.2);
	float d;
	if (element == 0) {
		d = min(segment(p, vec2(-.43,-.38), vec2(-.15,.24)), segment(p, vec2(-.15,.24), vec2(-.06,-.03)));
		d = min(d, min(segment(p, vec2(-.06,-.03),vec2(.14,.53)), segment(p,vec2(.14,.53),vec2(.43,-.38))));
		d = min(d, segment(p,vec2(-.43,-.38),vec2(.43,-.38)));
	} else if (element == 1) {
		d = min(segment(p,vec2(0,.46),vec2(-.46,-.33)), segment(p,vec2(0,.46),vec2(.46,-.33)));
		d = min(d, min(segment(p,vec2(0,-.02),vec2(-.22,-.36)),segment(p,vec2(0,-.02),vec2(.22,-.36))));
	} else if (element == 2) {
		float wave = p.y - .092 * sin(p.x * 9.0);
		d = max(min(abs(wave-.16),abs(wave+.13)),abs(p.x)-.41);
	} else {
		float angle = atan(p.y,p.x);
		d = min(abs(length(p)-.25),max(abs(sin(angle*4.0))*.23,abs(length(p)-.43)-.045));
	}
	float selvedge = min(abs(abs(p.x)-.85), abs(UV.y - torn + .051) * 4.2);
	float ink = 1.0 - smoothstep(.025, .047, min(d,selvedge+.018));
	float fold = .81 + .19 * cos(UV.x * 14.0 + UV.y * 1.7);
	ALBEDO = mix(dye.rgb * fold * .59, vec3(.95,.81,.53), ink);
	ROUGHNESS = .91;
}
