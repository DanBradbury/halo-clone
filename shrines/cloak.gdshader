shader_type spatial;
render_mode blend_mix, depth_prepass_alpha;
void fragment() {
	float rim = pow(1.0-max(dot(normalize(NORMAL),normalize(VIEW)),0.0),3.0);
	ALBEDO = vec3(.26,.56,.54);
	ALPHA = .035 + rim*.19;
}
