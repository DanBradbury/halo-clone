// What the floor and the wall of a hill share.
uniform vec4 tint : source_color = vec4(1.);
// The colour it had before, until `sweep` has carried the new one all the way across.
uniform vec4 old_tint : source_color = vec4(1.);
uniform float sweep = 1.;
uniform vec4 red : source_color = vec4(1., .24, .12, 1.);
uniform vec4 blue : source_color = vec4(.12, .52, 1., 1.);
// How contested, open, awake and how recently changed it is, each from 0 to 1.
uniform float contest = 0.;
uniform float live = 0.;
uniform float power = 0.;
uniform float flash = 0.;
// The time left, or the countdown while it is only marked.
uniform float share = 1.;
uniform float radius = 5.;
// Whether the eye is inside the ring. The light steps back then, so the view stays clear.
uniform float within = 0.;

// Forward+ blends in linear light, where the same share of a dark colour covers a bright floor much less.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
const float COVER = 1.;
#else
const float COVER = 1.55;
#endif

const float TURN = 6.28318530718;

// A line `width` wide at 0, as sharp as the pixels allow.
float line(float d, float width) {
	float w = max(fwidth(d), .0005);
	return 1. - smoothstep(width * .5 - w * .5, width * .5 + w, abs(d));
}

// Both sides' colours chase each other round the ring. `around` runs from 0 to 1.
vec3 sides(float around, float slant) {
	float wave = fract(around * 8. + slant - TIME * .35);
	float edge = fwidth(around * 8. + slant) + .02;
	edge = min(edge, .2);
	return mix(red.rgb, blue.rgb, smoothstep(.5 - edge, .5 + edge, wave) * (1. - smoothstep(1. - edge, 1., wave)));
}
