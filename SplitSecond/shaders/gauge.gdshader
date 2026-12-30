shader_type canvas_item;
render_mode unshaded;

// An arc gauge: a track, a filled part, a redline zone and ticks.
uniform float value = 0.0;
uniform float red_from = 1.1;
uniform float start = 0.0;        // degrees, clockwise from straight down
uniform float sweep = 270.0;
uniform float radius = 0.92;
uniform float width = 0.10;
uniform float ticks = 0.0;
uniform float glow = 0.0;
uniform vec4 fill_a : source_color = vec4(0.17, 0.55, 0.98, 1.0);
uniform vec4 fill_b : source_color = vec4(0.16, 0.90, 1.0, 1.0);
uniform vec4 red : source_color = vec4(1.0, 0.18, 0.20, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float px = fwidth(r) * 1.2;
	float ang = degrees(atan(-p.x, p.y));
	ang = mod(ang - start + 720.0, 360.0);
	float t = ang / sweep;
	float band = smoothstep(radius + px, radius, r) * smoothstep(radius - width - px, radius - width, r);
	float inside = step(t, 1.0);
	float apx = px / max(r, 0.05) * 57.3 / sweep;
	float on = smoothstep(value + apx, value - apx, t) * step(0.0005, value);
	vec4 base = vec4(1.0, 1.0, 1.0, 0.10);
	base = mix(base, vec4(red.rgb, 0.35), step(red_from, t));
	vec4 fill = mix(fill_a, fill_b, clamp(t / max(value, 0.01), 0.0, 1.0));
	fill = mix(fill, red, step(red_from, t));
	fill.rgb *= 1.0 + glow * 0.35;
	vec4 col = mix(base, fill, on);
	col.a *= band * inside;
	if (ticks > 0.5) {
		float k = abs(fract(t * ticks + 0.5) - 0.5) / ticks * sweep / 57.3 * r;
		col.a *= mix(1.0, smoothstep(0.004, 0.004 + px, k), step(0.001, t) * step(t, 0.999));
	}
	float halo = exp(-pow((r - radius + width * 0.5) / (width * 1.6), 2.0)) * on * inside * (0.10 + 0.30 * glow);
	col = mix(vec4(fill.rgb, halo), col, col.a);
	COLOR = col;
}
