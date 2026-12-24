shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 limestone : source_color = vec4(0.64, 0.65, 0.60, 1.0);
uniform vec4 lichen : source_color = vec4(0.28, 0.33, 0.23, 1.0);
varying vec3 world_pos;
varying vec3 world_norm;
float hash3(vec3 p) {
	p = fract(p * 0.31831 + vec3(.21,.47,.83));
	p *= 17.0;
	return fract(p.x*p.y*p.z*(p.x+p.y+p.z));
}
float grain(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(mix(hash3(i),hash3(i+vec3(1,0,0)),f.x),mix(hash3(i+vec3(0,1,0)),hash3(i+vec3(1,1,0)),f.x),f.y),
	mix(mix(hash3(i+vec3(0,0,1)),hash3(i+vec3(1,0,1)),f.x),mix(hash3(i+vec3(0,1,1)),hash3(i+vec3(1)),f.x),f.y),f.z);
}
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	world_norm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 p = world_pos;
	float weather = grain(p*.67)*.72 + grain(p*2.8)*.28;
	float moss = smoothstep(.63,.77,weather + .095*(grain(p*11.0)-.5) + .035*world_norm.y);
	vec3 n = abs(world_norm);
	vec2 uv = n.y>.65 ? p.xz : (n.x>n.z ? p.zy : p.xy);
	uv /= vec2(2.15,1.13);
	uv.x += .5*mod(floor(uv.y),2.0);
	vec2 edge = .5-abs(fract(uv)-.5);
	float seam = 1.0-smoothstep(.003,.023,min(edge.x,edge.y) + (weather-.5)*.032);
	ALBEDO = mix(limestone.rgb,lichen.rgb,moss*.54) * (.80 + weather*.33 - seam*.28 + (grain(p*21.)-.5)*.08);
	ROUGHNESS = .84;
}
