// One material for a whole car: tools/cars/pack.py writes a material id and baked ambient
// occlusion into each vertex, and finishes are looked up here.
uniform vec3 paint : source_color = vec3(0.8, 0.8, 0.85);
uniform vec3 accent : source_color = vec3(0.05);
uniform vec3 rim : source_color = vec3(0.3);
uniform vec3 caliper : source_color = vec3(0.8, 0.1, 0.05);
uniform vec3 glow_under : source_color = vec3(0.0);
uniform float metal = 0.45;
uniform float head = 1.0;         // headlight brightness
uniform float tail = 0.55;        // running lights
uniform float brake = 0.0;        // 0..1
uniform float blink = 0.0;        // -1 left, 1 right, 2 both
uniform float half_w = 0.9;
uniform float spin = 0.0;         // wheel angle
uniform float studio = 0.0;       // garage: no street lamps
#ifdef GHOST
uniform float ghost = 0.6;       // how much of the car is drawn, 0..1
#endif
uniform vec4 dent[4];             // xyz where the body was hit, w how deep

varying flat float v_mat;
varying vec3 v_alb;
varying vec2 v_mr;                // metallic, roughness
varying float v_ao;
varying vec3 v_local;
varying vec3 v_world;

const float M_PAINT = 0.0;
const float M_LIGHT_F = 10.0;
const float M_DRL = 11.0;
const float M_LIGHT_R = 12.0;
const float M_BAR_R = 13.0;

const vec3 ALB[26] = vec3[26](
	vec3(0.0), vec3(0.0), vec3(0.012, 0.014, 0.018), vec3(0.018, 0.019, 0.021), vec3(0.006, 0.006, 0.007),
	vec3(0.80, 0.81, 0.83), vec3(0.012), vec3(0.004), vec3(0.03, 0.03, 0.032), vec3(0.02, 0.021, 0.024),
	vec3(0.55, 0.58, 0.62), vec3(0.8, 0.83, 0.86), vec3(0.20, 0.006, 0.006), vec3(0.4, 0.01, 0.01), vec3(0.55, 0.55, 0.52),
	vec3(0.018, 0.018, 0.020), vec3(0.0), vec3(0.22, 0.22, 0.23), vec3(0.0), vec3(0.010),
	vec3(0.02), vec3(0.02), vec3(0.75), vec3(0.62, 0.64, 0.66), vec3(0.9, 0.4, 0.02), vec3(0.01));
const vec2 MR[26] = vec2[26](
	vec2(0.45, 0.20), vec2(0.2, 0.22), vec2(0.0, 0.04), vec2(0.0, 0.55), vec2(0.0, 0.10),
	vec2(1.0, 0.10), vec2(0.0, 0.6), vec2(0.0, 0.8), vec2(0.0, 0.8), vec2(0.2, 0.25),
	vec2(0.6, 0.14), vec2(0.0, 0.2), vec2(0.0, 0.10), vec2(0.0, 0.12), vec2(0.0, 0.4),
	vec2(0.0, 0.88), vec2(0.9, 0.26), vec2(1.0, 0.42), vec2(0.1, 0.35), vec2(0.0, 0.7),
	vec2(0.0, 0.7), vec2(0.0, 0.95), vec2(1.0, 0.05), vec2(0.0, 0.42), vec2(0.0, 0.2), vec2(0.0, 0.6));

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void vertex() {
	int id = int(UV.x * 32.0);
	v_mat = float(id);
	v_ao = UV.y;
	v_mr = MR[id];
	v_alb = ALB[id];
	if (id == 0) {
		v_alb = paint;
		v_mr.x = metal;
	} else if (id == 1) {
		v_alb = accent;
	} else if (id == 16) {
		v_alb = rim;
	} else if (id == 18) {
		v_alb = caliper;
	} else if (id == 23) {
		v_ao = max(v_ao, 0.72);    // the bake shades a truck's plain box far too dark
	}
	if (dot(UV2, UV2) > 0.0) {
		float cs = cos(spin);
		float sn = sin(spin);
		vec2 o = UV2;
		vec2 t = vec2(o.x * cs - o.y * sn, o.x * sn + o.y * cs);
		VERTEX.yz += t - o;
		NORMAL.yz = vec2(NORMAL.y * cs - NORMAL.z * sn, NORMAL.y * sn + NORMAL.z * cs);
	}
	v_local = VERTEX;
	for (int i = 0; i < 4; i++) {
		float depth = dent[i].w;
		if (depth > 0.0) {
			vec3 d = VERTEX - dent[i].xyz;
			float k = smoothstep(0.75 + depth, 0.0, length(d * vec3(1.0, 1.3, 0.8)));
			vec3 inward = normalize(vec3(0.0, 0.55, clamp(dent[i].z, -0.8, 0.8)) - dent[i].xyz);
			float crumple = 0.65 + 0.7 * hash3(floor(VERTEX * 5.0));
			VERTEX += inward * depth * k * crumple;
			NORMAL = normalize(NORMAL + (hash3(floor(VERTEX * 7.0)) - 0.5) * k * vec3(1.2, 0.8, 1.2));
		}
	}
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 vw = normalize(v_world - CAMERA_POSITION_WORLD);
	float fres = pow(1.0 - clamp(-dot(vw, nw), 0.0, 1.0), 5.0);
	float ao = v_ao;
	vec3 alb = v_alb;
	float rough = v_mr.y;
	vec3 emit = vec3(0.0);
	if (studio > 0.5 && v_mat < 0.5) {
		rough = 0.13;
	}

	if (road_par.z > 0.0 && studio < 0.5) {
		vec2 us = world_to_road(v_world);
		vec3 right = vec3(-road_f.z, 0.0, road_f.x);
		vec3 nr = vec3(dot(nw, right), nw.y, dot(nw, road_f));
		vec3 r = reflect(vw, nw);
		vec3 rr = vec3(dot(r, right), r.y, dot(r, road_f));
		float y = v_world.y - road_o.y;
		float f0 = mix(0.045, 0.75, v_mr.x * 0.6 + 0.2 * step(v_mat, 0.5));
		float gloss = smoothstep(0.65, 0.05, rough);
		emit += alb * (1.0 - v_mr.x * 0.55) * lamp_light(us.x, us.y, y, nr) * LAMP_COL * 0.85 * ao;
		emit += LAMP_COL * mix(vec3(1.0), alb * 1.6 + 0.1, v_mr.x * 0.6) * lamp_mirror(us.x, us.y, y, rr, rough * 0.22)
				* (f0 + (1.0 - f0) * fres) * gloss * 1.9 * ao;
		emit *= road_par.z;
	}
	if (v_mat < 0.5) {
		// Metallic flake, only close up.
		float d = length(VERTEX);
		float flake = hash3(floor(v_local * 900.0)) - 0.5;
		alb *= 1.0 + flake * 0.35 * metal * clamp(1.0 - d * 0.12, 0.0, 1.0);
	}

	float ax = abs(v_local.x);
	float sig = 0.0;
	if (blink > 1.5 || blink * v_local.x > 0.0) {
		sig = step(half_w * 0.62, ax) * step(0.5, abs(blink));
	}
	if (v_mat == M_LIGHT_F) {
		emit += mix(vec3(0.85, 0.92, 1.0) * head * 2.2, vec3(1.0, 0.42, 0.02) * 3.0, sig);
	} else if (v_mat == M_DRL) {
		emit += vec3(0.85, 0.93, 1.0) * (0.6 + head * 2.0);
	} else if (v_mat == M_LIGHT_R || v_mat == M_BAR_R) {
		vec3 red = vec3(1.0, 0.030, 0.018) * (tail * 0.9 + brake * 3.2);
		emit += mix(red, vec3(1.0, 0.36, 0.01) * 3.2, sig);
	}
	// Underglow spill on the sills and wheels.
	emit += glow_under * exp(-max(v_local.y - 0.05, 0.0) * 6.0) * (0.25 + 0.75 * clamp(-nw.y + 0.35, 0.0, 1.0)) * (0.10 + alb) * 0.75;

#ifdef GHOST
	// Seen through a fine screen, with a lit edge. Dropping pixels costs phones dearly, which is
	// why it is a shader of its own and not a switch in the one every car uses.
	vec2 px = mod(floor(FRAGCOORD.xy), 2.0);
	float door = (abs(px.x - px.y) * 2.0 + px.y + 0.5) * 0.25;
	if (door > ghost) {
		discard;
	}
	emit += vec3(0.05, 0.50, 1.0) * (0.05 + 0.9 * sqrt(fres));
#endif

	ALBEDO = alb;
	METALLIC = v_mr.x;
	ROUGHNESS = rough;
	SPECULAR = v_mat == 2.0 ? 0.75 : 0.5;
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;
	EMISSION = emit;
}
