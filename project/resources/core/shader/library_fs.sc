$input v_texcoord0

#include <bgfx_shader.sh>

uniform vec4 u_library; // viewport, selected row centre and activity flag
uniform vec4 u_progress; // progress (-1 when indeterminate), time, half width, bar position
uniform vec4 u_color; // shared with the selected text

float box(vec2 p, vec2 extent, float aa) {
	vec2 d = abs(p) - extent;
	return 1.0 - smoothstep(-aa, aa, max(d.x, d.y));
}

void main() {
	vec2 p = v_texcoord0 * u_library.xy;
	float aa = max(fwidth(p.x) * 0.6, 0.35);
	vec3 accent = u_color.rgb;
	float glow = exp(-dot(p + vec2(250.0, 210.0), p + vec2(250.0, 210.0)) / 250000.0);
	vec3 base = mix(vec3(0.027, 0.045, 0.085), vec3(0.075, 0.142, 0.206), glow);
	float w = u_progress.z;
	if (u_library.w < 0.5) {
		vec2 row = p - vec2(0.0, u_library.z);
		base = mix(base, accent, 0.125 * box(row, vec2(w, 27.0), aa));
		base = mix(base, accent, box(row + vec2(w - 1.5, 0.0), vec2(1.5, 27.0), aa));
	} else {
		float track = box(p - vec2(0.0, u_progress.w), vec2(w, 2.5), aa);
		float t = p.x / (w * 2.0) + 0.5;
		float fill = u_progress.x < 0.0
			? 1.0 - smoothstep(0.04, 0.14, abs(t - 0.5 - 0.43 * sin(3.0 * u_progress.y)))
			: step(t, u_progress.x);
		base = mix(base, mix(vec3(0.16, 0.22, 0.34), accent, fill), track);
	}
	float rule = box(vec2(p.x, abs(p.y + 22.0) - 154.0), vec2(w, 0.5), aa);
	gl_FragColor = vec4(mix(base, accent, 0.22 * rule), 1.0);
}
