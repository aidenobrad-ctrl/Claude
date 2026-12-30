shader_type spatial;
render_mode unshaded, shadows_disabled;

// Black water far below the bridge: ripples, the city's glow and the moon on the swell.
#include "night.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

const vec3 MOON_DIR = vec3(0.45, 0.30, -0.84);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 to = wpos - CAMERA_POSITION_WORLD;
	float dist = length(to);
	vec3 v = to / dist;
	float t = road_par.w;
	vec2 a = texture(noise, wpos.xz * 0.011 + vec2(t * 0.008, t * 0.005)).rg;
	vec2 b = texture(noise, wpos.zx * 0.037 - vec2(t * 0.013, t * 0.006)).rg;
	vec2 bump = (a + b - 1.0) * mix(0.42, 0.13, smoothstep(60.0, 700.0, dist));
	vec3 n = normalize(vec3(bump.x, 1.0, bump.y));
	vec3 r = reflect(v, n);
	r.y = abs(r.y);
	float fres = 0.03 + 0.97 * pow(1.0 - clamp(-dot(v, n), 0.0, 1.0), 5.0);
	vec3 sky = mix(vec3(0.030, 0.045, 0.100), vec3(0.010, 0.016, 0.040), smoothstep(0.0, 0.5, r.y));
	// The far shore's lights, drawn out into long streaks.
	float az = atan(r.x, -r.z);
	float shore = texture(noise, vec2(az * 1.7, 0.37)).b;
	sky += vec3(0.60, 0.46, 0.36) * exp(-r.y * 16.0) * smoothstep(0.44, 0.72, shore) * 0.75;
	sky += vec3(0.14, 0.34, 0.60) * exp(-r.y * 11.0) * 0.55;
	float m = max(dot(r, normalize(MOON_DIR)), 0.0);
	vec3 col = vec3(0.003, 0.006, 0.012) + sky * fres;
	col += vec3(0.75, 0.86, 1.0) * (pow(m, 900.0) * 1.8 + pow(m, 90.0) * 0.10) * (0.25 + fres);
	ALBEDO = col * road_par.z;
}
