shader_type spatial;
render_mode cull_disabled;

#include "night.gdshaderinc"
#include "bend.gdshaderinc"

// UV2.x: 0 concrete, 1 steel, 2 lamp lens, 3 reflector, 4 LED strip, 5 oncoming car
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 strip_col : source_color = vec4(0.17, 0.55, 0.98, 1.0);
uniform float strip_on = 1.0;
uniform vec3 flow;             // oncoming traffic: whole chunks travelled, metres into the next, chunk index

varying vec2 us;
varying float y;
varying vec3 n_road;
varying flat float mat_id;

float hash(float x) {
	return fract(sin(x * 91.3458) * 47453.5453);
}

void vertex() {
	mat_id = UV2.x;
	if (mat_id > 4.5) {
		float x = UV2.y - flow.y;
		float q = floor(x / CHUNK);
		float id = flow.z + flow.x - q + UV.x * 37.0;
		VERTEX.x += -13.2 - 4.0 * floor(hash(id) * 3.99);
		VERTEX.z += -(x - q * CHUNK);
		VERTEX *= step(0.35, hash(id + 0.5));
	}
	us = vec2(VERTEX.x, -VERTEX.z);
	y = VERTEX.y;
	n_road = vec3(NORMAL.x * (VERTEX.x < -MEDIAN ? -1.0 : 1.0), NORMAL.y, -NORMAL.z);
	vec2 dir;
	float slope;
	VERTEX = bend_pos(VERTEX, dir, slope);
	NORMAL = bend_dir(NORMAL, dir, slope);
}

void fragment() {
	float c = carriage(us.x);
	vec3 alb = vec3(0.03);
	vec3 emit = vec3(0.0);
	ROUGHNESS = 0.8;
	if (mat_id < 0.5) {
		float g = texture(noise, vec2(us.y * 0.1, y * 0.45)).a;
		float stain = texture(noise, vec2(us.y * 0.025, 0.3)).b;
		float joint = smoothstep(0.035, 0.012, abs(mod(us.y + 5.0, 10.0) - 5.0));
		alb = vec3(0.30, 0.305, 0.31) * (0.62 + 0.55 * g) * (0.72 + 0.5 * stain) * (1.0 - 0.75 * joint);
		alb *= mix(0.45, 1.0, smoothstep(0.0, 0.28, y));   // road grime along the foot
	} else if (mat_id < 1.5) {
		alb = vec3(0.075, 0.08, 0.09);
		ROUGHNESS = 0.45;
	} else if (mat_id < 2.5) {
		emit = LAMP_COL * 2.6;
	} else if (mat_id < 3.5) {
		alb = vec3(0.7, 0.45, 0.12);
		emit = vec3(0.55, 0.30, 0.06) * 0.7;
	} else if (mat_id < 4.5) {
		emit = strip_col.rgb * 1.5 * strip_on;
	} else {
		alb = vec3(0.02, 0.022, 0.028);
		ROUGHNESS = 0.25;
	}
	vec3 n = normalize(n_road) * (FRONT_FACING ? 1.0 : -1.0);
	ALBEDO = alb;
	EMISSION = (emit + alb * LAMP_COL * lamp_light(c, us.y, y, n) * 0.8) * road_par.z;
}
