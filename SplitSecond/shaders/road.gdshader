shader_type spatial;
render_mode cull_back;

#include "night.gdshaderinc"
#include "bend.gdshaderinc"

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform float wet = 1.0;

varying vec2 us;
varying vec3 wpos;
varying vec3 w_right;
varying vec3 w_fwd;

void vertex() {
	us = vec2(VERTEX.x, -VERTEX.z);
	vec2 dir;
	float slope;
	VERTEX = bend_pos(VERTEX, dir, slope);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_right = normalize(mat3(MODEL_MATRIX) * vec3(dir.x, 0.0, dir.y));
	w_fwd = normalize(mat3(MODEL_MATRIX) * vec3(dir.y, slope, -dir.x));
	NORMAL = bend_dir(NORMAL, dir, slope);
}

float stripe(float x, float half_w, float px) {
	return clamp((half_w - abs(x)) / max(px, 0.001) + 0.5, 0.0, 1.0) * min(1.0, 2.0 * half_w / max(px, 0.001));
}

void fragment() {
	float c = carriage(us.x);
	float s = us.y;
	float side = us.x < -MEDIAN ? -1.0 : 1.0;
	float dist = length(VERTEX);

	vec4 fine = texture(noise, us * 0.4);
	vec4 mid = texture(noise, us * 0.1);
	float puddle = texture(noise, us * 0.0125 * vec2(3.0, 1.0)).b;
	// Water gathers in the wheel tracks and along the edges.
	float lane = fract((c + HALF) * 0.25);
	float track = smoothstep(0.16, 0.0, abs(abs(lane - 0.5) - 0.21));
	float water = smoothstep(0.38, 0.62, puddle + 0.05 * track + 0.10 * smoothstep(HALF - 0.4, HALF + 1.6, abs(c))) * wet;

	// Lane paint.
	float px = fwidth(us.x) * 0.9;
	float py = fwidth(s);
	float on_road = step(abs(c), HALF + 0.4);
	float cell = (c + HALF) * 0.25;
	cell -= round(cell);
	float dash = clamp((1.75 - abs(mod(s, 10.0) - 5.0)) / max(py, 0.01) + 0.5, 0.0, 1.0);
	dash = mix(dash, 0.35, smoothstep(4.0, 12.0, py));
	float paint = stripe(cell * 4.0, 0.075, px) * dash * step(abs(c), HALF - 2.0);
	paint += stripe(abs(c) - HALF, 0.08, px) * on_road;
	paint *= 0.72 + 0.35 * mid.a;
	vec3 paint_col = c < 1.0 - HALF ? vec3(0.80, 0.58, 0.16) : vec3(0.74, 0.76, 0.78);

	float shade = 0.6 + 0.8 * fine.a * mid.a;
	vec3 alb = vec3(0.040, 0.042, 0.047) * shade * (1.0 - 0.16 * track);
	// Joints and patches keep the surface from reading as one flat sheet.
	float patch_id = floor(s / 26.6667) + floor((c + HALF) * 0.25) * 7.0;
	alb *= 0.88 + 0.24 * fract(sin(patch_id * 12.9898) * 43758.5);
	alb = mix(alb, alb * 0.5, water * 0.8);
	alb = mix(alb, paint_col, clamp(paint, 0.0, 1.0) * (1.0 - 0.45 * water));

	vec2 bump = (fine.rg + mid.rg - 1.0) * mix(0.85, 0.10, water) * clamp(1.0 - dist * 0.006, 0.25, 1.0);
	vec3 n_road = normalize(vec3(bump.x, 1.0, bump.y));
	vec3 n_w = normalize(n_road.x * w_right + n_road.y * cross(w_right, w_fwd) + n_road.z * w_fwd);
	vec3 v = normalize(wpos - CAMERA_POSITION_WORLD);
	vec3 r = reflect(v, n_w);
	vec3 rr = vec3(dot(r, w_right) * side, max(r.y, 0.004), dot(r, w_fwd));
	float cosv = clamp(-dot(v, n_w), 0.0, 1.0);
	float fres = 0.03 + 0.97 * pow(1.0 - cosv, 4.0);

	float rough = mix(0.075, 0.020, water);
	float mirror = lamp_mirror(c, s, 0.0, rr, rough) * (0.05 + fres) * mix(2.6, 6.0, water);
	float pool = lamp_light(c, s, 0.0, vec3(0.0, 1.0, 0.0));

	ALBEDO = alb;
	ROUGHNESS = mix(0.36, 0.07, water);
	SPECULAR = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);
	EMISSION = (alb * pool * 1.7 * mix(vec3(1.0), LAMP_COL, 0.75) + mirror * LAMP_COL) * road_par.z;
}
