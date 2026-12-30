shader_type spatial;
render_mode cull_disabled;

#include "night.gdshaderinc"
#include "bend.gdshaderinc"
#include "terrain.gdshaderinc"

// INSTANCE_CUSTOM: metres out from the road (signed by side), metres along, height, seed.
uniform float from_s = 0.0;

varying float up;
varying float tint;
varying vec3 at;

void vertex() {
	vec4 i = INSTANCE_CUSTOM;
	float side = sign(i.x);
	float u = side > 0.0 ? HALF + 2.75 + i.x : -3.0 * HALF - 5.95 + i.x;
	float h = land(i.x, i.y + from_s);
	float cs = cos(i.w * 6.28);
	float sn = sin(i.w * 6.28);
	vec3 p = VERTEX * vec3(1.15, 1.0, 1.15) * i.z;
	p.xz = vec2(p.x * cs - p.z * sn, p.x * sn + p.z * cs);
	NORMAL.xz = vec2(NORMAL.x * cs - NORMAL.z * sn, NORMAL.x * sn + NORMAL.z * cs);
	up = VERTEX.y;
	tint = i.w;
	vec2 dir;
	float slope;
	VERTEX = bend_pos(vec3(u, h - 0.4, -i.y), dir, slope) + p;
	at = vec3(carriage(u), i.y, h + VERTEX.y * 0.0 + p.y);
}

void fragment() {
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 alb = vec3(0.022, 0.034, 0.030) * (0.55 + 0.9 * up) * (0.75 + 0.5 * tint);
	float moon = max(dot(nw, normalize(vec3(0.45, 0.62, -0.64))), 0.0);
	float lamp = at.z < 9.0 ? lamp_light(at.x, at.y, at.z, vec3(-sign(at.x), 0.0, 0.0)) : 0.0;
	ALBEDO = alb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	EMISSION = alb * (vec3(0.32, 0.44, 0.72) * moon * 0.75 + LAMP_COL * lamp) * road_par.z;
}
