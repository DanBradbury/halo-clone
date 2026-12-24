// Procedural muzzle flash. `jet` draws the flame leaving the barrel, otherwise the star seen end-on.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform bool jet = false;
uniform vec3 tint : source_color = vec3(1., .6, .25);
uniform float spikes = 4.;
uniform float sharp = 3.;
uniform float seed = 0.;
uniform float age = 1.; // 0 at the shot, 1 when burnt out

float hash(float n) { return fract(sin(n * 91.345 + seed * 17.13) * 47453.5453); }
float wobble(float x) {
	float i = floor(x), f = fract(x);
	return mix(hash(i), hash(i + 1.), f * f * (3. - 2. * f));
}

void fragment() {
	float fade = (1. - age) * (1. - age * .6);
	float heat;
	if (jet) {
		float along = UV.y;
		float across = abs(UV.x - .5) * 2.;
		float ragged = .72 + .5 * wobble(along * 7. + age * 9.);
		float width = mix(.16, .62, smoothstep(0., .4, along)) * (1. - smoothstep(.45, 1., along)) * ragged + .001;
		heat = smoothstep(width, width * .15, across) * smoothstep(0., .05, along);
		heat += .8 * smoothstep(width * .45, 0., across) * (1. - along);
	} else {
		vec2 p = (UV - .5) * 2.;
		float r = length(p);
		float turn = atan(p.y, p.x) / TAU * spikes;
		float arm = pow(abs(cos(turn * PI)), sharp);
		float reach = (.28 + .72 * arm) * (.6 + .4 * hash(mod(floor(turn + .5), spikes) + 3.));
		heat = smoothstep(reach, reach * .1, r) * (.35 + .65 * arm);
		heat += exp(-r * r * 22.) * 1.5;
		heat *= smoothstep(1., .85, r);
	}
	heat *= fade;
	ALBEDO = mix(tint, vec3(1., .97, .9), smoothstep(.55, 1.25, heat)) * heat * 1.8;
}
