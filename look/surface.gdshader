// Every architectural surface: temple stone, composite panels, floors and aged metal.
// Boxes come from Look.box_mesh(), a unit cube whose vertices are pulled in here by a fixed number
// of metres, so each block has a true chamfer however it is scaled. Relief is a height function
// sampled three times, which gives a proper normal and fades out before it can shimmer at range.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(.43, .45, .37, 1.);
uniform vec4 alt_color : source_color = vec4(.31, .35, .34, 1.);
uniform vec4 moss_color : source_color = vec4(.22, .27, .16, 1.);
uniform float moss_amount = .45;
// 0 plain, 1 temple blocks and slabs, 2 hexagonal trim, 3 riveted plate, 4 composite panels, 5 composite floor
uniform int pattern = 1;
uniform float bevel = .05;
uniform bool boxed = true;
uniform float scale = 1.;
uniform float rough = .8;
uniform float metal = 0.;
uniform float carve_depth = 1.;
uniform float stains = 1.;
uniform float wetness = 0.;
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 wpos;
varying vec3 wnorm;
varying vec3 lpos;
varying vec3 lnorm;
varying flat vec3 lscale;
varying flat vec3 ax;
varying flat vec3 ay;
varying flat vec3 az;

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// 0 at the bottom of a groove of width w, 1 outside it. Fades out once it is thinner than a pixel.
float cut(float d, float w, float aa) {
	return mix(1., smoothstep(w * .3 - aa, w + aa, d), clamp(w * 1.6 / max(aa, 1e-5), 0., 1.));
}

float box_edge(vec2 p, vec2 half_size) {
	vec2 q = half_size - abs(p);
	return min(q.x, q.y);
}

// Distance inside a rectangle whose corners are clipped at 45 degrees.
float clipped(vec2 p, vec2 half_size, float corner) {
	vec2 q = half_size - abs(p);
	return min(min(q.x, q.y), (q.x + q.y - corner) * .7071);
}

// x: height (0 groove, 1 surface). y: raised or recessed panel mask. z: a random value per panel.
vec3 relief(vec2 uv, vec2 fl, vec2 fs, bool flat_face, float aa) {
	float h = 1.;
	float panel = 0.;
	float id = .5;
	if (pattern == 1 && flat_face) {
		float t = 2.6 * scale;
		vec2 cell = floor(uv / t);
		vec2 f = (fract(uv / t) - .5) * t;
		float e = box_edge(f, vec2(t * .5));
		id = hash2(cell);
		h = cut(e, .035, aa);
		if (id < .38) {
			h = min(h, mix(1., cut(abs(clipped(f, vec2(t * .5 - .36 * scale), .3)), .026, aa), .8));
			panel = step(.36 * scale, e);
		} else if (id < .58) {
			vec2 g = id < .48 ? f.yx : f;
			float steps = abs(g.y - (g.x < 0. ? -.45 : .45));
			float riser = abs(g.x) + step(.45, abs(g.y)) * 10.;
			h = min(h, mix(1., cut(min(steps, riser), .024, aa), .8));
		}
	} else if (pattern == 1) {
		// Staggered masonry. Some courses carry an engraved stepped chevron.
		vec2 c = vec2(2.7, 1.75) * scale;
		vec2 q = uv / c;
		q.x += .5 * mod(floor(q.y), 2.);
		vec2 f = (fract(q) - .5) * c;
		id = hash2(floor(q) + 7.1);
		float e = clipped(f, c * .5, .06);
		h = cut(e, .04, aa);
		float inset = .22 * scale;
		float recess = smoothstep(inset - .03 - aa, inset + .03 + aa, clipped(f, c * .5, .5));
		h = min(h, 1. - .35 * recess * step(.3, id));
		panel = recess * step(.3, id);
		if (id > .74) {
			float v = f.y + abs(f.x) * .9;
			float lines = max(min(abs(v - .08), abs(v + .14)), abs(f.x) - .42 * scale);
			h = min(h, mix(1., .3 + .7 * cut(lines, .03, aa), recess));
		}
	} else if (pattern == 2) {
		// A hexagonal border chain along the long axis of the strip.
		vec2 L = fs.x >= fs.y ? fl : fl.yx;
		float H = min(fs.x, fs.y);
		if (H > .04 && H < 3.) {
			float period = H * 1.65;
			vec2 g = vec2((fract(L.x / period) - .5) * period, L.y) / H;
			float hexd = max(abs(g.y), abs(g.x) * .866 + abs(g.y) * .5);
			float a = aa / H;
			h = cut(abs(hexd - .3), .07, a) * cut(.5 - abs(g.y), .08, a);
			panel = 1. - smoothstep(.3 - a, .3 + a, hexd);
		}
	} else if (pattern == 3) {
		vec2 c = vec2(1.6, 1.2) * scale;
		vec2 f = (fract(uv / c) - .5) * c;
		id = hash2(floor(uv / c));
		h = cut(clipped(f, c * .5, .05), .022, aa);
		vec2 bolt = abs(f) - c * .5 + .11;
		h = min(h, mix(1., cut(abs(length(bolt) - .028), .012, aa), .7));
	} else if (pattern == 4) {
		// Panels are fitted to each block, so none is ever cut off at a corner.
		vec2 want = vec2(2.4, 1.6) * scale;
		vec2 n = boxed ? max(round(fs / want), vec2(1.)) : vec2(1.);
		vec2 c = boxed ? fs / n : want;
		vec2 q = boxed ? (fl + fs * .5) / c : uv / c;
		vec2 f = (fract(q) - .5) * c;
		id = hash2(floor(q) + floor(fs * 3.7));
		float m = min(c.x, c.y);
		if (m > .3) {
			float corner = min(.22, m * .22);
			float e = clipped(f, c * .5, .02);
			h = cut(e, .026, aa);
			float rim = min(.13, m * .13);
			float inner = clipped(f, c * .5 - rim, corner);
			panel = smoothstep(-aa, .022 + aa, inner);
			h = min(h, 1. - .45 * panel);
			vec2 bolt = abs(f) - c * .5 + rim * .55;
			if (m > .8) { h = min(h, mix(1., cut(abs(length(bolt) - .018), .010, aa), .6)); }
			if (id > .72 && m > .9) {
				// Louvred vent.
				float slot = box_edge(f - vec2(0., -c.y * .1), vec2(c.x * .26, c.y * .17));
				float blade = abs(fract(f.y / .075) - .5) * .075;
				h = min(h, mix(1., .55 * cut(blade, .02, aa), smoothstep(0., .02 + aa, slot)));
			} else if (id > .42 && m > .7) {
				// A shallow stepped inlay line.
				float y = f.y + (f.x > c.x * .12 ? -c.y * .14 : c.y * .1);
				float joint = abs(f.x - c.x * .12) + step(c.y * .14, f.y) * 9. + step(f.y, -c.y * .1) * 9.;
				h = min(h, mix(1., .55 * cut(min(abs(y), joint), .016, aa) + .1, panel));
			}
		}
	} else if (pattern == 5) {
		// Four-metre deck plates split into halves, quarters or a framed anti-slip pad.
		vec2 t = vec2(4.) * scale;
		vec2 cell = floor(uv / t);
		float r = hash2(cell + 3.3);
		if (r > .66) { t.x *= .5; }
		else if (r > .33) { t.y *= .5; }
		vec2 f = (fract(uv / t) - .5) * t;
		id = hash2(floor(uv / t) + 11.7);
		float e = clipped(f, t * .5, .05);
		h = cut(e, .03, aa);
		float inner = clipped(f, t * .5 - .26, .34);
		h = min(h, mix(1., cut(abs(inner), .018, aa), .75));
		panel = smoothstep(-aa, aa + .01, inner);
		if (id > .6) {
			vec2 g = mat2(vec2(.7071, .7071), vec2(-.7071, .7071)) * uv / .13;
			vec2 stud = abs(fract(g) - .5);
			float lug = smoothstep(.34, .2, max(stud.x, stud.y));
			h = min(h, 1. - .22 * panel * (1. - lug) * clamp(1. - aa * 14., 0., 1.));
		}
	}
	return vec3(mix(1., h, carve_depth), panel, id);
}

void vertex() {
	mat4 m = MODEL_MATRIX;
	lscale = vec3(length(m[0].xyz), length(m[1].xyz), length(m[2].xyz));
	ax = m[0].xyz / lscale.x;
	ay = m[1].xyz / lscale.y;
	az = m[2].xyz / lscale.z;
	lnorm = NORMAL;
	if (boxed) {
		float b = min(bevel, .28 * min(lscale.x, min(lscale.y, lscale.z)));
		VERTEX = sign(VERTEX) * (.5 - (1. - abs(NORMAL)) * b / lscale);
		wnorm = ax * NORMAL.x + ay * NORMAL.y + az * NORMAL.z;
	} else {
		wnorm = normalize(ax * NORMAL.x / lscale.x + ay * NORMAL.y / lscale.y + az * NORMAL.z / lscale.z);
	}
	lpos = VERTEX;
	wpos = (m * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
	vec3 p = wpos;
	vec3 n = normalize(wnorm);
	vec3 an = abs(n);
	bool flat_face = an.y > .65;

	// World-aligned face coordinates, with the tangent frame that goes with them.
	vec2 uv;
	vec3 tu;
	vec3 tv;
	if (flat_face) { uv = p.xz; tu = vec3(1, 0, 0); tv = vec3(0, 0, 1); }
	else if (an.x > an.z) { uv = p.zy; tu = vec3(0, 0, 1); tv = vec3(0, 1, 0); }
	else { uv = p.xy; tu = vec3(1, 0, 0); tv = vec3(0, 1, 0); }

	vec2 fl = uv;
	vec2 fs = vec2(1e4);
	float edge = 1e4;
	float bottom = 1e4;
	if (boxed) {
		vec3 aln = abs(lnorm);
		vec2 l;
		if (aln.x > aln.y && aln.x > aln.z) { l = lpos.zy; fs = lscale.zy; tu = az; tv = ay; }
		else if (aln.y > aln.z) { l = lpos.xz; fs = lscale.xz; tu = ax; tv = az; }
		else { l = lpos.xy; fs = lscale.xy; tu = ax; tv = ay; }
		fl = l * fs;
		vec2 d = (.5 - abs(l)) * fs;
		edge = min(d.x, d.y);
		if (!flat_face && ay.y > .9) { bottom = (lpos.y + .5) * lscale.y; }
		// Measured along the block's own axes, so turned blocks and ramps keep their pattern square.
		uv = vec2(dot(p, tu), dot(p, tv));
	}

	vec2 px = fwidth(uv);
	float aa = max(px.x, px.y) * .5;
	vec3 r = relief(uv, fl, fs, flat_face, aa);
	float e = max(.004, aa * 1.2);
	vec2 dh = vec2(relief(uv + vec2(e, 0.), fl + vec2(e, 0.), fs, flat_face, aa).x,
		relief(uv + vec2(0., e), fl + vec2(0., e), fs, flat_face, aa).x) - r.x;
	float groove = 1. - r.x;
	float panel = r.y;

	vec4 broad = texture(detail, uv * .031);
	vec4 mid = texture(detail, uv * .137 + .31);
	vec4 fine = texture(detail, uv * .71);
	vec3 bump = texture(detail_normal, uv * .62).xyz * 2. - 1.;
	vec3 bump2 = texture(detail_normal, uv * .17 + .4).xyz * 2. - 1.;

	n = normalize(n - (tu * dh.x + tv * dh.y) / e * .020 + (tu * bump.x - tv * bump.y) * .16 + (tu * bump2.x - tv * bump2.y) * .20);

	// Paint: broad drift between the two tones, a slight shift per panel, then dirt.
	vec3 col = mix(base_color.rgb, alt_color.rgb, smoothstep(.34, .70, broad.r));
	col *= .90 + .20 * r.z;
	col *= .80 + mid.r * .26 + fine.g * .18;
	col *= mix(1., .90, panel);
	if (flat_face && n.y > 0.) { col = mix(col, alt_color.rgb * (.7 + mid.r * .6), .3); }

	float up = max(n.y, 0.);
	float moss = smoothstep(.60, .74, broad.g * .25 + mid.r * .75 + groove * .22 + up * .05) * moss_amount;
	col = mix(col, moss_color.rgb * (.65 + fine.g * .7), moss);

	// Rain streaks on walls, dull patches on floors.
	if (!flat_face) {
		float streak = texture(detail, vec2(uv.x * .33, uv.y * .022)).r * .7 + texture(detail, vec2(uv.x * 1.3, uv.y * .05)).g * .3;
		col *= 1. - smoothstep(.50, .74, streak) * .38 * stains;
	} else {
		col = mix(col, col * vec3(.58, .55, .52), smoothstep(.56, .70, mid.r * .5 + broad.r * .5) * stains * .6);
	}

	// Edges lose their paint first. Chips and scratches show brighter material beneath.
	float rim = boxed ? 1. - smoothstep(bevel * .7, bevel * 2.2 + .02, edge) : 0.;
	float worn = rim * smoothstep(.36, .62, fine.r * .5 + mid.g * .5);
	float scratch = fine.b * smoothstep(.45, .65, mid.r) * (1. - groove);
	col = mix(col, col * 1.45 + .03, clamp(worn * .75 + scratch * .35, 0., 1.));
	col *= 1. - groove * .55;
	col *= 1. - fine.a * .18;
	col *= mix(.55, 1., smoothstep(0., .5, bottom + mid.r * .25));

	float gloss = rough + (fine.g - .5) * .18 + groove * .12 - worn * .22 * (metal + .25) - scratch * .15;
	float puddle = wetness * up * smoothstep(.50, .62, broad.r * .55 + mid.r * .45 + groove * .12);
	col *= 1. - puddle * .45;
	gloss = mix(gloss, .06, puddle);
	n = normalize(mix(n, normalize(wnorm), puddle * .85));

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
	ALBEDO = col;
	ROUGHNESS = clamp(gloss, .04, 1.);
	METALLIC = clamp(metal * (1. - groove * .6) * (1. - moss) + worn * .12, 0., 1.);
	SPECULAR = mix(.42, .55, metal);
	AO = 1. - groove * .6;
	AO_LIGHT_AFFECT = .35;
}
