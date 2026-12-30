shader_type spatial;
render_mode cull_back;

// Debris that tumbles about its own axis for as long as it flies.
void vertex() {
	float r = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	vec3 axis = normalize(vec3(r - 0.5, fract(r * 7.13) - 0.5, fract(r * 3.77) - 0.5) + 0.01);
	float a = r * TAU + INSTANCE_CUSTOM.y * (14.0 + 26.0 * r);
	float c = cos(a);
	float s = sin(a);
	vec3 k = vec3(0.5 + r, 1.0, 1.6 - r);
	VERTEX *= k;
	VERTEX = VERTEX * c + cross(axis, VERTEX) * s + axis * dot(axis, VERTEX) * (1.0 - c);
	NORMAL = NORMAL * c + cross(axis, NORMAL) * s + axis * dot(axis, NORMAL) * (1.0 - c);
}

void fragment() {
	ALBEDO = vec3(0.10, 0.11, 0.13);
	ROUGHNESS = 0.35;
	METALLIC = 0.4;
}
