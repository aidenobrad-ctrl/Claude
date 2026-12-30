shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float power = 0.0;
uniform float seed = 0.0;
varying vec2 q;

void vertex() {
	q = UV;
	vec4 v = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec3 back = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	vec3 side = normalize(cross(back, vec3(0.0, 0.0, 1.0)) + vec3(0.0001, 0.0, 0.0));
	v.xyz += side * UV.x * 0.16 * (0.6 + power) + back * UV.y * (0.25 + 0.75 * power);
	v.xy += UV2 * 0.22 * power;
	VERTEX = v.xyz;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float t = q.y;
	float wob = sin(t * 14.0 - TIME * 60.0 + seed) * 0.12 * t;
	float body = exp(-pow((q.x + wob) / max(0.55 * (1.0 - t * 0.75), 0.05), 2.0) * 2.5);
	float len = smoothstep(0.0, 0.08, t) * smoothstep(1.0, 0.15, t);
	vec3 col = mix(vec3(0.35, 0.62, 1.0) * 1.6, vec3(1.0, 0.48, 0.10) * 2.0, smoothstep(0.08, 0.45, t));
	ALBEDO = col * body * len * power;
}
