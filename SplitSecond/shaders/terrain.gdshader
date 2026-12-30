shader_type spatial;
render_mode cull_disabled;

#include "night.gdshaderinc"
#include "bend.gdshaderinc"
#include "terrain.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float from_s = 0.0;

const vec3 MOON_DIR = vec3(0.45, 0.62, -0.64);
const vec3 MOON = vec3(0.32, 0.44, 0.72);

varying vec3 us;                  // u, s, height above the road
varying vec3 n_world;
varying vec3 n_road;
varying float steep;

void vertex() {
	float d = UV2.x;
	float side = sign(d);
	float s = -VERTEX.z + from_s;
	float h = land(d, s);
	float hu = (land(d + side * 1.5, s) - h) / 1.5 * side;
	float hs = (land(d, s + 1.5) - h) / 1.5;
	vec3 n = normalize(vec3(-hu, 1.0, hs));   // right, up, back (-s)
	steep = n.y;
	n_road = vec3(n.x, n.y, -n.z);
	VERTEX.y = h;
	us = vec3(VERTEX.x, -VERTEX.z, h);
	vec2 dir;
	float slope;
	VERTEX = bend_pos(VERTEX, dir, slope);
	NORMAL = bend_dir(n, dir, slope);
	n_world = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float g = texture(noise, us.xy * 0.035).a;
	float g2 = texture(noise, vec2(us.x * 0.11 + us.z * 0.13, us.y * 0.11)).a;
	vec3 rock = vec3(0.150, 0.140, 0.135) * (0.45 + 0.9 * g2);
	vec3 scrub = vec3(0.050, 0.058, 0.050) * (0.5 + 0.9 * g);
	float bare = smoothstep(0.86, 0.66, steep + (g - 0.5) * 0.22);
	vec3 alb = mix(scrub, rock, bare);
	vec3 n = normalize(n_world);
	float moon = max(dot(n, normalize(MOON_DIR)), 0.0);
	float c = carriage(us.x);
	float lamp = us.z < 9.0 ? lamp_light(c, us.y, us.z, normalize(n_road)) : 0.0;
	ALBEDO = alb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	EMISSION = alb * (MOON * moon * 0.62 + LAMP_COL * lamp * 0.9) * road_par.z;
}
