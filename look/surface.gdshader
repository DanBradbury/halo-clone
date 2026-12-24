// Weathered temple stone and aged metal for every architectural box.
// Boxes are unit cubes scaled by their instance transform, so the face-local position gives
// distances to each edge in metres. That drives a painted chamfer, crevice grime and panel carving.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(.43, .45, .37, 1.);
uniform vec4 alt_color : source_color = vec4(.31, .35, .34, 1.);
uniform vec4 moss_color : source_color = vec4(.22, .27, .16, 1.);
uniform float moss_amount = .45;
// 0 plain block, 1 carved panels and floor tiles, 2 hexagonal trim, 3 worn metal plate
uniform int pattern = 1;
uniform float bevel = .07;
uniform bool boxed = true;
uniform float scale = 1.;
uniform float rough = .88;
uniform float metal = 0.;
uniform float carve_depth = 1.;
uniform float stains = 1.;

varying vec3 wpos;
varying vec3 wnorm;
varying vec3 lpos;
varying vec3 lnorm;
varying vec3 lscale;
varying vec3 ax;
varying vec3 ay;
varying vec3 az;

float hash3(vec3 p) {
	p = fract(p * .31831 + vec3(.21, .47, .83));
	p *= 17.;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float grain(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3. - 2. * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	return grain(p) * .5 + grain(p * 2.03) * .3 + grain(p * 4.1) * .2;
}
// Height of a groove line of width w at distance d: 0 in the cut, 1 outside, with a short chamfer.
float cut(float d, float w) {
	return smoothstep(w * .45, w, d);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.)).xyz);
	lpos = VERTEX;
	lnorm = NORMAL;
	ax = MODEL_MATRIX[0].xyz;
	ay = MODEL_MATRIX[1].xyz;
	az = MODEL_MATRIX[2].xyz;
	lscale = vec3(length(ax), length(ay), length(az));
	ax /= lscale.x;
	ay /= lscale.y;
	az /= lscale.z;
}

void fragment() {
	vec3 p = wpos;
	vec3 n = normalize(wnorm);
	vec3 an = abs(n);
	bool flat_face = an.y > .65;
	vec2 wuv = flat_face ? p.xz : (an.x > an.z ? vec2(p.z, p.y) : vec2(p.x, p.y));

	// Face-local coordinates in metres, centred on the face.
	vec2 fl = wuv;
	vec2 fs = vec2(1e4);
	float edge = 1e4;
	float bottom = 1e4;
	if (boxed) {
		vec3 aln = abs(lnorm);
		vec2 l;
		vec3 ta;
		vec3 tb;
		if (aln.x > aln.y && aln.x > aln.z) { l = lpos.zy; fs = lscale.zy; ta = az; tb = ay; }
		else if (aln.y > aln.z) { l = lpos.xz; fs = lscale.xz; ta = ax; tb = az; }
		else { l = lpos.xy; fs = lscale.xy; ta = ax; tb = ay; }
		fl = l * fs;
		vec2 d = (.5 - abs(l)) * fs;
		edge = min(d.x, d.y);
		float bv = min(bevel, .3 * min(fs.x, fs.y));
		vec2 w = 1. - smoothstep(0., bv, d);
		// Tilting the normal near each edge reads as a lit chamfer without extra geometry.
		n = normalize(n + (ta * sign(l.x) * w.x + tb * sign(l.y) * w.y) * 1.1);
		if (!flat_face && ay.y > .9) {
			bottom = (lpos.y + .5) * lscale.y;
		}
	}

	float h = 1.;      // carved height field, 1 = surface, 0 = bottom of a groove
	float groove = 0.; // crevices collect dirt and moss
	float panel = 0.;
	if (pattern == 1) {
		if (flat_face) {
			// Heavy floor slabs with geometric inlays.
			float t = 2.6 * scale;
			vec2 cell = floor(wuv / t);
			vec2 f = fract(wuv / t);
			vec2 e2 = min(f, 1. - f) * t;
			float e = min(e2.x, e2.y);
			h = cut(e, .04);
			float r = hash2(cell);
			if (r < .38) {
				float inset = abs(e - .4 * scale);
				h = min(h, cut(inset, .024));
				panel = step(.4 * scale, e);
			} else if (r < .58) {
				vec2 g = f - .5;
				if (r < .48) g = g.yx;
				float step_line = abs(g.y - (g.x < 0. ? -.18 : .18)) * t;
				float riser = abs(g.x) * t + step(.18, abs(g.y)) * 10.;
				h = min(h, cut(min(step_line, riser), .022));
			}
		} else {
			// Staggered recessed wall panels; some carry an engraved stepped chevron.
			vec2 c = vec2(2.7, 1.75) * scale;
			vec2 q = wuv / c;
			float row = floor(q.y);
			q.x += .5 * mod(row, 2.);
			vec2 cell = floor(q);
			vec2 f = fract(q);
			vec2 e2 = min(f, 1. - f) * c;
			float e = min(e2.x, e2.y);
			h = cut(e, .04);
			float inset = .24 * scale;
			float recess = smoothstep(inset - .04, inset + .04, e);
			h = min(h, 1. - .3 * recess);
			panel = recess;
			float r = hash2(cell + 7.1);
			if (r > .74) {
				vec2 g = (f - .5) * c;
				float v = g.y + abs(g.x) * .9;
				float lines = min(abs(v - .08), abs(v + .14));
				lines = max(lines, abs(g.x) - .42 * scale);
				h = min(h, mix(1., .45 + .55 * cut(lines, .028), recess));
			}
		}
	} else if (pattern == 2) {
		// Hexagonal border chain running along the long axis of the strip.
		vec2 L = fs.x >= fs.y ? fl : fl.yx;
		float H = min(fs.x, fs.y);
		if (H > .04 && H < 3.) {
			float period = H * 1.65;
			vec2 g = vec2((fract(L.x / period) - .5) * period, L.y) / H;
			float hexd = max(abs(g.y), abs(g.x) * .866 + abs(g.y) * .5);
			h = cut(abs(hexd - .3), .06) * cut(.5 - abs(g.y), .08);
			panel = 1. - step(.3, hexd);
		}
	} else if (pattern == 3) {
		float plate = 1.2 * scale;
		vec2 f = fract(wuv / plate);
		float e = min(min(f.x, 1. - f.x), min(f.y, 1. - f.y)) * plate;
		h = cut(e, .02);
	}
	h = mix(1., h, carve_depth);
	groove = 1. - h;

	// Painted colour: low-frequency drift between olive and slate, then grime on top.
	float drift = fbm(p * .19);
	float weather = fbm(p * .7);
	float speck = grain(p * 23.);
	vec3 col = mix(base_color.rgb, alt_color.rgb, smoothstep(.3, .75, drift));
	col *= .78 + weather * .38 + (speck - .5) * .1;
	col *= mix(.92, 1.1, panel * .5);
	// Floors lean toward the cooler slate; walls keep the olive.
	if (flat_face && n.y > 0.) {
		col = mix(col, alt_color.rgb * (.8 + weather * .4), .45);
	}

	// Moss grows on upward faces and inside carving.
	float moss = smoothstep(.6, .8, weather + .12 * (grain(p * 9.) - .5) + .06 * n.y + groove * .3);
	col = mix(col, moss_color.rgb * (.8 + speck * .35), moss * moss_amount);

	// Water streaks run down walls; dark blotches stain floors.
	if (!flat_face) {
		float streak = fbm(vec3(wuv.x * 3.1, wuv.y * .22, p.x * .1 + p.z * .1));
		col *= 1. - smoothstep(.5, .85, streak) * .35 * stains;
	} else if (n.y > 0.) {
		float blot = fbm(p * .45 + 3.7);
		float stain = smoothstep(.62, .74, blot) * stains;
		col = mix(col, col * vec3(.42, .36, .32), stain * .7);
	}

	// Crevice and chamfer read: dark grooves, a lighter worn rim along each bevel.
	float rim = boxed ? 1. - smoothstep(0., min(bevel, .3 * min(fs.x, fs.y)), edge) : 0.;
	float wear = smoothstep(.35, .7, grain(p * 6.5));
	col = mix(col, col * 1.32 + .015, rim * wear * .55);
	col *= 1. - groove * .45;
	// Contact shadow at the foot of upright blocks.
	col *= mix(.5, 1., smoothstep(0., .75, bottom));

	// Bump the carving from screen-space height derivatives.
	vec3 nv = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	float hb = h * .03;
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, nv);
	vec3 r2 = cross(nv, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(hb) * r1 + dFdy(hb) * r2);
	NORMAL = normalize(abs(det) * nv - grad);

	ALBEDO = col;
	ROUGHNESS = clamp(rough + groove * .1 - rim * wear * .15 * metal, 0., 1.);
	METALLIC = metal * (1. - groove * .5);
	SPECULAR = mix(.28, .5, metal);
}
