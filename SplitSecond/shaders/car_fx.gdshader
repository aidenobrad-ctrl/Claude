shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

// Everything a car throws around itself, in one draw call: the shadow under it, the pool of
// its headlights, its lights mirrored in the wet road, underglow, and halos around the lamps.
// UV: corner (-1..1). UV2.x: kind, UV2.y: side (-1, 1). COLOR.rg: size / 10.
// 0 shadow, 1 headlight pool, 2 tail light streak, 3 head halo, 4 tail halo, 5 turn signal halo,
// 6 underglow, 7 turn signal streak
uniform float head = 1.0;
uniform float tail = 0.55;
uniform float brake = 0.0;
uniform float blink = 0.0;
uniform vec3 under : source_color = vec3(0.0);
uniform float ground = 1.0;       // 0 once the car has left the road
uniform float reveal = 1.0;       // fades far spawns in
uniform float wet = 1.0;

varying vec2 q;
varying flat float kind;
varying vec3 light;

void vertex() {
	kind = UV2.x;
	q = UV;
	vec2 size = COLOR.rg * 10.0;
	vec4 v = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	float d = -v.z;
	float fade = exp(-d * 0.0032) * reveal;
	float sig = (blink > 1.5 || blink * UV2.y > 0.5) ? 1.0 : 0.0;
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	light = vec3(0.0);
	if (kind < 1.5 || (kind > 5.5 && kind < 6.5)) {
		vec3 p = VERTEX + vec3(UV.x * size.x, 0.0, UV.y * size.y);
		v = VIEW_MATRIX * MODEL_MATRIX * vec4(p, 1.0);
		v.z += 0.02 + d * 0.0012;
		if (kind > 0.5 && kind < 1.5) {
			light = vec3(0.88, 0.94, 1.0) * head * 0.17 * ground * fade;
		} else if (kind > 5.5) {
			light = under * ground * fade * 0.26;
		} else {
			light = vec3(ground * reveal);
		}
	} else if (kind < 2.5 || kind > 6.5) {
		vec3 toward = (VIEW_MATRIX * vec4(normalize((INV_VIEW_MATRIX[3].xyz - (INV_VIEW_MATRIX * v).xyz) * vec3(1.0, 0.0, 1.0)), 0.0)).xyz;
		v.xyz += normalize(cross(up, toward)) * UV.x * size.x + toward * (UV.y * 0.5 + 0.5) * min(size.y, 1.0 + d * 0.35);
		v.z += 0.03 + d * 0.0016;
		vec3 c = kind < 2.5 ? vec3(1.0, 0.035, 0.02) * (tail * 0.45 + brake * 1.1) : vec3(1.0, 0.38, 0.02) * sig * 1.1;
		light = c * ground * fade * wet;
	} else {
		float grow = 1.0;
		if (kind < 3.5) {
			light = vec3(0.86, 0.93, 1.0) * head * 0.8;
		} else if (kind < 4.5) {
			light = vec3(1.0, 0.05, 0.025) * (tail * 0.55 + brake * 1.5);
			grow = 0.8 + 0.5 * brake;
		} else {
			light = vec3(1.0, 0.42, 0.03) * sig * 1.8;
		}
		light *= fade;
		// Lamps face one way: no headlight halo from behind.
		vec3 axis = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
		float facing = dot(axis, normalize(-v.xyz));
		if (kind < 3.5) {
			light *= smoothstep(-0.05, -0.5, facing);
		} else if (kind < 4.5) {
			light *= smoothstep(-0.05, 0.35, facing);
		}
		v.xy += UV * max(size.x * grow, d * 0.0042);
		v.z += 0.35;
	}
	VERTEX = v.xyz;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float r2 = dot(q, q);
	float a = 0.0;
	vec3 col = vec3(0.0);
	if (kind < 0.5) {
		vec2 e = smoothstep(vec2(1.0), vec2(0.62, 0.72), abs(q));
		a = 0.82 * e.x * e.y * light.x;
	} else if (kind < 1.5) {
		// Beam: narrow at the bumper, widening ahead (q.y = 1 at the car).
		float t = 0.5 - q.y * 0.5;
		float w = mix(0.28, 0.95, sqrt(t));
		float x = q.x / w;
		col = light * exp(-x * x * 2.6) * smoothstep(0.0, 0.10, t) * (1.0 - t) * (1.0 - t) * 2.0;
	} else if (kind < 2.5 || kind > 6.5) {
		float t = q.y * 0.5 + 0.5;
		col = light * exp(-q.x * q.x * 4.5) * (1.0 - t) * (1.0 - t) * smoothstep(0.0, 0.05, t) * step(abs(q.x), 1.0);
	} else if (kind < 5.5) {
		float g = max(0.0, 1.0 - r2);
		col = light * (pow(g, 4.0) * 0.45 + exp(-r2 * 34.0));
	} else {
		vec2 b = max(abs(q) - vec2(0.42, 0.62), 0.0) / vec2(0.58, 0.38);
		float g = max(0.0, 1.0 - length(b));
		col = light * g * g;
	}
	ALBEDO = col;
	ALPHA = a;
	PREMUL_ALPHA_FACTOR = 1.0;
}
