shader_type spatial;
varying vec2 location;
void vertex() {
	location = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}
void fragment() {
	float ripple = sin(location.x*9.0 + location.y*6.0 + TIME*2.1 + sin(location.y*4.0)) *
		sin(location.x*4.7 - location.y*8.9 + TIME*1.45);
	float crest = smoothstep(.68,.98,ripple);
	ALBEDO = mix(vec3(.018,.042,.036),vec3(.07,.13,.10),crest);
	ROUGHNESS = .12;
	METALLIC = .2;
	SPECULAR = .7;
}
