// The floor of a hill, seen from above: the edge, a dial of the time left, a crown in the middle and the wave
// that carries a new colour across. It lies on a square a good deal wider than the ring, for the light outside it.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://hill/ring.gdshaderinc"

// Which way up the crown is, in radians, so that it can face whoever is looking.
uniform float facing = 0.;
// Half the width of the square, in metres.
uniform float reach = 8.;
// Runs from 0 to 1 once when the hill opens.
uniform float burst = 1.;

float crown(vec2 p) {
	// Three points over a band. `p` is in crown widths, with up along -y.
	p.y = -p.y;
	float x = abs(p.x);
	float peaks = max(.86 - x * 1.65, .52 - abs(x - 1.) * 1.13);
	float soft = fwidth(p.y) * 1.2 + .004;
	float body = smoothstep(-soft, soft, peaks - p.y) * smoothstep(-soft, soft, p.y + .36) * smoothstep(-soft, soft, .86 + (p.y + .36) * .16 - x);
	float band = smoothstep(-soft, soft, p.y + .78) * smoothstep(-soft, soft, -.50 - p.y) * smoothstep(-soft, soft, .86 - x);
	return max(body, band);
}

void fragment() {
	vec2 p = (UV - .5) * 2. * reach;
	float r = length(p);
	float around = atan(p.x, p.y) / TURN + .5;
	float in_ring = 1. - smoothstep(radius - .02, radius + .02, r);
	float metres = around * TURN * radius;

	// The edge, with light falling away on both sides of it.
	float edge = line(r - radius, .11);
	float inner = exp(-max(radius - r, 0.) * 1.5) * in_ring;
	float outer = exp(-max(r - radius, 0.) * 2.6) * (1. - in_ring);
	float dash = smoothstep(.0, .04, fract(around * 24. - TIME * .22) - .38);
	edge *= mix(dash, 1., live);

	// The dial: a broad arc of what is left over a faint full circle, cut into sixty.
	float at_dial = r - (radius - .42);
	float dial = line(at_dial, .20) * (1. - smoothstep(.80, .90, abs(fract(around * 60.) - .5) * 2.));
	float left = 1. - smoothstep(share - .002, share + .002, fract(around + .5));
	// Short ticks turn slowly inside it, the other way from the dashes.
	float tick = line(r - (radius - .80), .10) * step(.62, fract(around * 36. + TIME * .10));
	float arc = line(r - (radius - 1.02), .035) * step(.30, fract(around * 4. - TIME * .05));

	// A faint honeycomb across the floor, brighter where a slow ring passes over it.
	vec2 g = p * 1.15;
	vec2 cell = vec2(1., 1.7320508);
	vec2 a = mod(g, cell) - cell * .5;
	vec2 b = mod(g - cell * .5, cell) - cell * .5;
	vec2 h = dot(a, a) < dot(b, b) ? a : b;
	h = abs(h);
	float comb = line(max(dot(h, vec2(.5, .8660254)), h.x) - .5, .035);
	float flow = mix(1. - fract(r / radius + TIME * .55), fract(r / radius - TIME * .28), live);
	float ripple = pow(flow, 5.) * in_ring;

	// Arrows point the way in until it opens.
	float quarter = (fract(around * 6.) - .5) / 6. * TURN * r;
	float depth = r - (radius - 1.75) + abs(quarter) * -.9;
	float march = fract(depth * .9 + TIME * .9);
	float arrow = line(march - .5, .30) * step(abs(quarter), .42) * step(abs(r - (radius - 1.75)), .75) * (1. - live);

	float s = sin(facing);
	float c = cos(facing);
	float badge = crown(vec2(p.x * c - p.y * s, p.x * s + p.y * c) / 1.25);

	float alpha = edge * .98 + (inner * .50 + outer * .34) * mix(.7, 1., live);
	alpha += dial * mix(.16, .92, left) + (tick * .55 + arc * .5) * in_ring;
	alpha += in_ring * (.055 * live + comb * (.05 + ripple * .38) + ripple * .07);
	alpha += arrow * .85 * in_ring + badge * mix(.78, .26, within);

	// The new colour runs out from the middle behind a bright front.
	float front = sweep * 1.15 * radius;
	float reached = 1. - smoothstep(front - .5, front, r);
	vec3 colour = mix(old_tint.rgb, tint.rgb, reached);
	float crest = exp(-abs(r - front) * 3.2) * flash * in_ring;
	alpha += crest * .75;
	vec3 both = sides(around, r * .10);
	colour = mix(colour, both, contest * smoothstep(radius * .25, radius * .5, r));
	alpha += contest * in_ring * (.10 + .06 * sin(TIME * 11.));

	// Two strong colours underfoot would hide the fight from whoever is standing in it.
	alpha *= 1. - .55 * contest * within;

	// One hard ring runs outward as it opens.
	float shock = exp(-abs(r - mix(radius, reach, burst)) * 7.) * (1. - burst) * (1. - burst) * step(burst, .999);
	alpha += shock;

	float heat = clamp(edge * .75 + dial * left * .45 + badge * .25 + crest * .6 + shock * .7, 0., 1.);
	float woken = smoothstep(around - .02, around + .02, power * 1.04);
	ALBEDO = mix(colour, vec3(1.), heat * .28) * (.92 + heat * .75 + flash * .35);
	alpha = clamp(alpha, 0., .97);
	// A deep tint under the light, so that it reads on pale floors in full sun as well as in the dark.
	float shade = in_ring * mix(.40, .50, live) * COVER * (1. - .6 * within) * (1. - alpha);
	ALBEDO = mix(ALBEDO, colour * .10 + vec3(.004, .008, .014), shade / max(shade + alpha, .001));
	ALPHA = (alpha + shade) * woken * smoothstep(0., .25, power) * (1. - smoothstep(reach * .9, reach, r));
}
