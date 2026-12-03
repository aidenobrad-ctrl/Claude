// Stylised water for pools and the ocean.
// Depth-based colour (reads the opaque depth buffer), refraction of what is
// behind the surface, two scrolling normal maps, fresnel, and shoreline foam.
// Phase 9 adds vertex waves; keep wave_height at 0 until then so gameplay
// water height (WaterSystem) matches what is drawn.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.16, 0.78, 0.76);
uniform vec3 deep_color : source_color = vec3(0.02, 0.18, 0.32);
uniform float depth_fade = 5.0;
uniform float clarity_depth = 1.6;
uniform float refraction_strength = 0.025;
uniform sampler2D normal_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_tiling = 0.08;
uniform float normal_strength = 0.55;
uniform vec2 flow_a = vec2(0.018, 0.011);
uniform vec2 flow_b = vec2(-0.012, 0.016);
uniform vec3 foam_color : source_color = vec3(0.95, 0.98, 1.0);
uniform float foam_distance = 0.35;
uniform float roughness_value = 0.04;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float linear_depth_at(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	// Forward+/Mobile: NDC z is already in the depth buffer's range (reverse-Z
	// is handled by the inverse projection).
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec2 uv_a = world_pos.xz * normal_tiling + TIME * flow_a;
	vec2 uv_b = world_pos.xz * normal_tiling * 1.9 + TIME * flow_b;
	vec3 n = normalize(texture(normal_a, uv_a).rgb * 2.0 - 1.0 + texture(normal_b, uv_b).rgb * 2.0 - 1.0);
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength;

	float surface_depth = -VERTEX.z;
	vec2 offset = n.xy * refraction_strength;
	vec2 ref_uv = SCREEN_UV + offset;
	// Don't refract things that are in front of the water.
	if (linear_depth_at(ref_uv, INV_PROJECTION_MATRIX) < surface_depth) {
		ref_uv = SCREEN_UV;
	}
	float water_depth = max(linear_depth_at(ref_uv, INV_PROJECTION_MATRIX) - surface_depth, 0.0);
	float raw_depth = max(linear_depth_at(SCREEN_UV, INV_PROJECTION_MATRIX) - surface_depth, 0.0);

	float t = clamp(water_depth / depth_fade, 0.0, 1.0);
	vec3 water_col = mix(shallow_color, deep_color, t);
	vec3 behind = texture(screen_tex, ref_uv).rgb;
	float see_through = exp(-water_depth / clarity_depth);
	vec3 col = mix(water_col, behind * mix(vec3(1.0), shallow_color, 0.6), see_through * (FRONT_FACING ? 1.0 : 0.3));

	float foam = 1.0 - smoothstep(0.0, foam_distance, raw_depth);
	foam *= 0.6 + 0.4 * sin(TIME * 1.7 + world_pos.x * 1.3 + world_pos.z * 0.7);
	col = mix(col, foam_color, clamp(foam, 0.0, 1.0) * 0.75);

	ALBEDO = col;
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;
	SPECULAR = 0.55;
	ALPHA = 1.0;
}
