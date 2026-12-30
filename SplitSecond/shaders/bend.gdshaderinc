// Every stretch of road is the same straight 80 m mesh, bent in the vertex shader along the
// polynomial that Road (road.gd) uses for physics and traffic. x = u, y = height, z = -s.

uniform vec4 bend;              // curvature at the start and end, slope at the start and end
const float CHUNK = 80.0;

// A bridge's main cable: how high it hangs x metres past a tower. Towers stand 480 m apart.
float cable_height(float x) {
	float t = mod(x, 480.0) / 240.0 - 1.0;
	return 4.0 + 50.0 * t * t;
}

vec3 bend_pos(vec3 p, out vec2 dir, out float slope) {
	float s = -p.z;
	float dk = (bend.y - bend.x) / CHUNK;
	float x = s * s * (0.5 * bend.x + dk * s / 6.0);
	float xp = s * (bend.x + 0.5 * dk * s);
	float dg = (bend.w - bend.z) / CHUNK;
	float y = s * (bend.z + 0.5 * dg * s);
	slope = bend.z + dg * s;
	dir = vec2(1.0, xp) * inversesqrt(1.0 + xp * xp);   // cos, sin of the local heading
	return vec3(x + p.x * dir.x, y + p.y, -s + p.x * dir.y);
}

vec3 bend_dir(vec3 n, vec2 dir, float slope) {
	vec3 fwd = vec3(dir.y, slope, -dir.x);
	return normalize(n.x * vec3(dir.x, 0.0, dir.y) + n.y * vec3(-slope * dir.y, 1.0, slope * dir.x) - n.z * fwd);
}
