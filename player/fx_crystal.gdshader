// Faceted crystal needle. COLOR.a is brightness, so a stuck shard can flare before it shatters.
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled;

uniform vec4 tint = vec4(1.);

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	vec4 glass = COLOR * tint;
	ALBEDO = mix(glass.rgb * 1.15 + vec3(.25), glass.rgb * .42, pow(facing, 1.4)) * glass.a;
}
