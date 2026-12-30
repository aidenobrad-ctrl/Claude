shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never;

// A spark: a thin quad stretched along its flight, turned to face the camera.
void vertex() {
	vec3 axis = MODEL_MATRIX[1].xyz;
	float size = max(length(axis), 0.0001);
	axis /= size;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 side = normalize(cross(axis, INV_VIEW_MATRIX[3].xyz - at) + vec3(0.0001));
	vec3 w = at + (side * VERTEX.x + axis * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	float x = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = COLOR.rgb * 3.0 * x * smoothstep(0.0, 0.8, 1.0 - UV.y);
	ALPHA = COLOR.a;
}
