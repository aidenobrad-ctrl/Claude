shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "night.gdshaderinc"
#include "bend.gdshaderinc"

// UV: corner (-1..1). UV2.x: 0 lamp halo, 1 light shaft under a lamp, 2 oncoming headlights,
// 3 their glow on the wet road, 4 the lights strung along a bridge's cables. UV2.y: metres
// along (oncoming).
uniform vec3 flow;
uniform float span = 0.0;      // bridge: which of the six stretches between two towers this is

varying vec2 q;
varying flat float kind;
varying float fade;

float hash(float x) {
	return fract(sin(x * 91.3458) * 47453.5453);
}

void vertex() {
	kind = UV2.x;
	q = UV;
	vec3 p = VERTEX;
	float on = 1.0;
	if (kind > 3.5) {
		p.y += cable_height(-p.z + span * CHUNK);
	} else if (kind > 1.5) {
		float x = UV2.y - flow.y;
		float k = floor(x / CHUNK);
		float id = flow.z + flow.x - k + COLOR.r * 37.0;
		p.x += -HALF - 5.2 - 4.0 * floor(hash(id) * (HALF * 0.5 - 0.01));
		p.z += -(x - k * CHUNK);
		on = step(0.35, hash(id + 0.5));
	}
	vec2 dir;
	float slope;
	vec4 v = VIEW_MATRIX * MODEL_MATRIX * vec4(bend_pos(p, dir, slope), 1.0);
	float d = -v.z;
	if (kind < 0.5) {
		v.xy += UV * max(1.5, d * 0.006);
		v.z += 0.6;
	} else if (kind < 1.5) {
		vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		vec3 across = normalize(cross(up, v.xyz));
		float t = UV.y * 0.5 + 0.5;
		v.xyz += across * UV.x * mix(4.2, 0.5, t) - up * (1.0 - t) * (LAMP_H - 0.5);
	} else if (kind > 3.5) {
		v.xy += UV * max(0.22, d * 0.0030);
	} else if (kind < 2.5) {
		v.xy += UV * max(0.9, d * 0.007);
		v.z += 0.8;
	} else {
		vec3 toward = (VIEW_MATRIX * vec4(normalize((INV_VIEW_MATRIX[3].xyz - (INV_VIEW_MATRIX * v).xyz) * vec3(1.0, 0.0, 1.0)), 0.0)).xyz;
		vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		v.xyz += normalize(cross(up, toward)) * UV.x * 0.8 + toward * (UV.y * 0.5 + 0.5) * min(14.0, d * 0.25);
		v.z += 0.05 + d * 0.002;
	}
	fade = on * exp(-d * (kind > 3.5 ? 0.0016 : (kind > 1.5 ? 0.0035 : 0.0028))) * road_par.z;
	if (kind < 1.5) {
		fade *= min(lamp_col.w * 1.4, 1.0);
	}
	if (kind > 0.5 && kind < 1.5) {
		fade *= smoothstep(6.0, 30.0, d) * 0.5;
	}
	VERTEX = v.xyz;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float r2 = dot(q, q);
	vec3 col;
	if (kind < 0.5) {
		float g = max(0.0, 1.0 - r2);
		col = LAMP_COL * (pow(g, 5.0) * 0.55 + 0.9 * exp(-r2 * 60.0));
	} else if (kind < 1.5) {
		float t = q.y * 0.5 + 0.5;
		col = LAMP_COL * (1.0 - q.x * q.x) * (1.0 - q.x * q.x) * t * t * 0.055;
	} else if (kind > 3.5) {
		col = vec3(0.55, 0.80, 1.0) * 0.9 * pow(max(0.0, 1.0 - r2), 3.0);
	} else if (kind < 2.5) {
		float g = max(0.0, 1.0 - r2);
		col = vec3(0.86, 0.93, 1.0) * (pow(g, 4.0) * 0.5 + 1.6 * exp(-r2 * 40.0));
	} else {
		float t = q.y * 0.5 + 0.5;
		col = vec3(0.86, 0.93, 1.0) * exp(-q.x * q.x * 5.0) * (1.0 - t) * smoothstep(0.0, 0.08, t) * 0.30;
	}
	ALBEDO = col * fade;
}
